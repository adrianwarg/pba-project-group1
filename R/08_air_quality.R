# Air quality at the Ministry of Environment monitors (question 4 in analysis_plan.md, spec v3).
#
# Sources (Ministry of Environment open data API; the key is the public one on the dataset pages):
#   Hourly air quality index with pollutant concentrations for every monitor (data.gov.tw #151824,
#     API aqx_p_488). Rows before 2019 have no monitor ID or coordinates, so monitors are matched
#     by name.
# Needs data/air/monitors.csv and data/controls/weather_daily_era5.csv (02_download_controls.R).
# Output:
#   data-raw/air/aqi_hourly_<year>.csv.gz   every hourly row, as downloaded (not in git)
#   data/air/monitor_day.csv.gz             daily mean NO2 and PM2.5 per monitor, May-September
#   data/air/monitor_sample.csv             general monitors and which pollutant samples they enter
#   output/tables/air_monitor_sample.csv, air_leverage.csv, air_gate.csv   sample, leverage and gate
# 2023 was to be downloaded only for a pollutant that passed the gate in section 7, which uses
# 2017-2019 alone (spec v3). Neither NO2 nor PM2.5 passed (December 7, 2026), so 2023 is not used.

source("R/00_setup.R")
source("R/wild_boot.R")
raw_dir <- file.path(paths$raw, "air")
out_dir <- file.path(paths$data, "air")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

air_years <- c(2017, 2018, 2019)
key <- "api_key=af57253c-e838-46da-a1f5-12b43afd75f3"

# 1. Monitor list (downloaded by 02_download_controls.R, which also gets the weather at each monitor)
monitors <- read_csv(file.path(out_dir, "monitors.csv"), col_types = cols(siteid = "c"))

# 2. Hourly data -------------------------------------------------------------------------------
# The API returns at most 1,000 rows per request and filters on the hour stamp with GR (after)
# and LE (at or before). An 8-hour window has at most 8 rows per monitor (85 monitors in 2023).
hourly_api <- paste0("https://data.moenv.gov.tw/api/v2/aqx_p_488?", key, "&limit=1000&format=JSON")

get_air <- function(from) {
  stamp <- \(t) format(t, "%Y-%m-%d%%20%H:%M:00")
  url <- paste0(hourly_api, "&filters=datacreationdate,GR,", stamp(from),
                "|datacreationdate,LE,", stamp(from + 8 * 3600))
  for (attempt in 1:5) {
    res <- tryCatch(fromJSON(url), error = \(e) e)
    ok <- is.data.frame(res) || (is.list(res) && length(res) == 0)
    if (ok) break
    message("  retry ", attempt, " for the window after ", format(from))
    Sys.sleep(30 * attempt)
  }
  if (!ok) stop("Air quality download failed: ", url)
  if (length(res) == 0) return(tibble())
  if (nrow(res) >= 1000) stop("1,000 rows in one window, so some are missing: ", url)
  as_tibble(res) |> mutate(across(everything(), as.character))
}

# The hourly files are downloaded, and the daily means built, only when data/air/monitor_day.csv.gz
# is missing (it is in git, so a new run reuses it)
day_file <- file.path(out_dir, "monitor_day.csv.gz")
if (!file.exists(day_file)) {
  # Windows of 8 hours, so that each day's hours 00:00 to 23:00 come in three requests
  for (y in air_years) {
    f <- file.path(raw_dir, paste0("aqi_hourly_", y, ".csv.gz"))
    if (!file.exists(f)) {
      days <- seq(as.Date(paste0(y, "-05-01")), as.Date(paste0(y, "-09-30")), by = "day")
      starts <- rep(as.POSIXct(paste(days - 1, "23:30"), tz = "UTC"), each = 3) + c(0, 8, 16) * 3600
      rows <- map(seq_along(starts), \(i) {
        if (i %% 50 == 0) message("air ", y, ": window ", i, " of ", length(starts))
        Sys.sleep(0.5)
        get_air(starts[i])
      })
      write_csv(bind_rows(rows), f)
    }
    download_logged(hourly_api, f, paste("data.gov.tw #151824: MOENV hourly air quality,",
                                         "May 1 to September 30", y, "(8-hour windows)"))
  }

  # 3. Daily means -------------------------------------------------------------------------------
  # A daily mean needs at least 18 valid hours (US EPA, 40 CFR Part 50, Appendix N). Hours coded "ND"
  # (below the detection limit; the smallest reported PM2.5 value is 2) count as valid at 1, half the
  # detection limit (EPA QA/G-9S); pm25_nd_hours lets the checks with ND = 0 or 2 be computed from the
  # daily mean. Negative values are kept, as EPA asks; "nan" is missing.
  hourly <- map_dfr(air_years, \(y) read_csv(file.path(raw_dir, paste0("aqi_hourly_", y, ".csv.gz")),
                                             col_types = cols(.default = "c")))
  cat("Hourly rows:", nrow(hourly), "| ND values for NO2:", sum(hourly$no2 == "ND", na.rm = TRUE),
      "and PM2.5:", sum(hourly$`pm2.5` == "ND", na.rm = TRUE), "\n")

  nd_value <- 1
  as_value <- \(x) if_else(x == "ND", nd_value, suppressWarnings(as.numeric(x)), missing = NA_real_)
  monitor_day <- hourly |>
    distinct(sitename, datacreationdate, .keep_all = TRUE) |>
    select(sitename, datacreationdate, no2, `pm2.5`) |>
    inner_join(monitors |> select(sitename, siteid), by = "sitename") |>
    transmute(siteid, date = as.Date(str_sub(datacreationdate, 1, 10)),
              no2 = as_value(no2), pm25 = as_value(`pm2.5`), pm25_nd = `pm2.5` %in% "ND") |>
    group_by(siteid, date) |>
    summarise(no2_hours = sum(!is.na(no2)), pm25_hours = sum(!is.na(pm25)), pm25_nd_hours = sum(pm25_nd),
              no2 = if_else(no2_hours >= 18, mean(no2, na.rm = TRUE), NA_real_),
              pm25 = if_else(pm25_hours >= 18, mean(pm25, na.rm = TRUE), NA_real_),
              .groups = "drop")
  write_csv(monitor_day, file.path(out_dir, "monitor_day.csv.gz"))

  unmatched <- setdiff(unique(hourly$sitename), monitors$sitename)
  cat("Monitors in the list:", nrow(monitors), "| names in the hourly data but not in the list:",
      paste(sort(unmatched), collapse = ", "), "\n")
  cat("Monitor-days:", nrow(monitor_day), "| with a valid NO2 mean:", sum(!is.na(monitor_day$no2)),
      "| PM2.5:", sum(!is.na(monitor_day$pm25)), "\n")
}
monitor_day <- read_csv(day_file, col_types = cols(siteid = "c", date = "D", .default = "d"))

# 4. Monitor sample (spec v3 section 6) -----------------------------------------------------------------
# General monitors (一般站) in the counties with TRA stations, without Kaohsiung (city pass from
# April 27, 2023) and Yilan (bus-only pass from August 28, 2023). A monitor enters a pollutant's sample
# if it has a valid daily mean on at least 90% of the 153 days in each year's window. PM2.5 also
# leaves the sample if more than 15% of its valid hours in 2017-2019 are ND. For the gate this uses
# 2017-2019; the same rule is applied to 2023 when it is downloaded.
general <- monitors |>
  filter(sitetype == "一般站", !is.na(cohort), !county %in% c("Kaohsiung City", "Yilan County")) |>
  mutate(july = cohort == "Wave 1", cell_lat = round(lat, 1), cell_lon = round(lon, 1))
md <- monitor_day |>
  mutate(siteid = as.character(siteid), year = year(date)) |>
  filter(siteid %in% general$siteid, year %in% air_years)
coverage <- md |>
  group_by(siteid, year) |>
  summarise(no2 = sum(!is.na(no2)), pm25 = sum(!is.na(pm25)), .groups = "drop") |>
  complete(siteid = general$siteid, year = air_years, fill = list(no2 = 0, pm25 = 0)) |>
  group_by(siteid) |>
  summarise(no2_ok = all(no2 >= 0.9 * 153), pm25_ok = all(pm25 >= 0.9 * 153))
nd_share <- md |> group_by(siteid) |> summarise(pm25_nd_share = sum(pm25_nd_hours) / sum(pm25_hours))
general <- general |>
  left_join(coverage, by = "siteid") |>
  left_join(nd_share, by = "siteid") |>
  mutate(in_no2 = coalesce(no2_ok, FALSE), in_pm25 = coalesce(pm25_ok, FALSE) & coalesce(pm25_nd_share <= 0.15, FALSE))
write_excel_csv(general |> select(siteid, sitename, county, cohort, lat, lon, no2_ok, pm25_ok, pm25_nd_share, in_no2, in_pm25),
                file.path(out_dir, "monitor_sample.csv"))
sample_counts <- general |>
  pivot_longer(c(in_no2, in_pm25), names_to = "pollutant", values_to = "inside") |>
  mutate(pollutant = if_else(pollutant == "in_no2", "NO2", "PM2.5"), group = if_else(july, "July counties", "Later counties")) |>
  group_by(pollutant, group) |>
  summarise(general_monitors = n(), in_sample = sum(inside), counties = n_distinct(county[inside]), .groups = "drop")
write_csv(sample_counts, file.path(paths$tab, "air_monitor_sample.csv"))
print(sample_counts)
cat("PM2.5 ND share of valid hours, 2017-2019: max", round(max(general$pm25_nd_share, na.rm = TRUE), 3),
    "| monitors above 15%:", sum(general$pm25_nd_share > 0.15, na.rm = TRUE), "\n")

# 5. Data for the air model ------------------------------------------------------------------------------
era5 <- read_csv(file.path(paths$data, "controls", "weather_daily_era5.csv"), show_col_types = FALSE) |>
  mutate(cell_lat = round(cell_lat, 1), cell_lon = round(cell_lon, 1))
air_panel <- function(pollutant, years) {
  keep <- general$siteid[general[[paste0("in_", pollutant)]]]
  expand_grid(siteid = keep, date = seq(as.Date("2017-05-01"), as.Date("2023-09-30"), by = "day")) |>
    filter(year(date) %in% years, month(date) %in% 5:9) |>
    left_join(monitor_day |> mutate(siteid = as.character(siteid)) |> select(siteid, date, value = all_of(pollutant)),
              by = c("siteid", "date")) |>
    left_join(general |> select(siteid, county, july, cell_lat, cell_lon), by = "siteid") |>
    left_join(era5, by = c("cell_lat", "cell_lon", "date")) |>
    mutate(year = year(date), y = log(if_else(value > 0, value, NA_real_)), after = as.integer(month(date) >= 7), D = as.integer(july) * after,
           rain_bin = rain_bins(rain_mm), gust_bin = gust_bins(gust_kmh), tmax_bin = tmax_bins(tmax_c),
           site_yr = paste(siteid, year), date_f = as.character(date))
}
air_rhs <- \(target) c("D", target, "rain_bin", "gust_bin", "tmax_bin")

# 6. Leverage by county, before any 2023 air data -------------------------------------------------------
# The share of the 2023 estimate's precision that comes from each county: the D2023 term residualized
# on the other regressors and the fixed effects (Frisch-Waugh-Lovell), squared and summed by county.
# 2017-2019 use the days with a valid mean; 2023 assumes every day is valid.
leverage <- map_dfr(c("no2", "pm25"), \(pol) {
  d <- air_panel(pol, c(air_years, 2023)) |>
    filter(year == 2023 | !is.na(value)) |>
    mutate(D23 = D * (year == 2023)) |>
    filter(!is.na(rain_bin), !is.na(gust_bin), !is.na(tmax_bin))
  X <- model.matrix(~ D23 + D + rain_bin + gust_bin + tmax_bin, d)[, -1]
  Xd <- demean(X, f = d[c("site_yr", "date_f")], as.matrix = TRUE)
  Xd <- Xd[, colSums(abs(Xd)) > 1e-8, drop = FALSE]
  r <- lm.fit(Xd[, colnames(Xd) != "D23", drop = FALSE], Xd[, "D23"])$residuals
  tibble(county = d$county, july = d$july, siteid = d$siteid, r2 = r^2) |>
    group_by(county, july) |>
    summarise(monitors = n_distinct(siteid), share = sum(r2), .groups = "drop") |>
    mutate(pollutant = if_else(pol == "no2", "NO2", "PM2.5"), share = share / sum(share))
}) |> arrange(pollutant, desc(share))
write_csv(leverage, file.path(paths$tab, "air_leverage.csv"))
print(leverage |> mutate(share = round(100 * share, 1)), n = Inf)

# 7. Gate, before any 2023 air data (spec v3 section 6) ---------------------------------------------------
# Each of 2017, 2018 and 2019 in turn as the TPASS year, against the other two. Statistic: the largest,
# over the three years, of the larger of the smallest detectable effect and the absolute placebo
# estimate. A pollutant passes if it is 5% or less; only then are its 2023 data downloaded.
set.seed(20230701)
air_gate <- map_dfr(c("no2", "pm25"), \(pol) {
  d0 <- air_panel(pol, air_years) |> filter(!is.na(value))
  cat(toupper(pol), ": monitor-days", nrow(d0), "| daily means of 0 or less (left out of the log model):",
      sum(d0$value <= 0), "\n")
  map_dfr(air_years, \(ty) {
    d <- d0 |> filter(value > 0) |> mutate(D_ty = D * (year == ty))
    wb <- wild_boot_any(d, "y", air_rhs("D_ty"), "D_ty", c("site_yr", "date_f"), "county", B = 9999)
    tibble(pollutant = if_else(pol == "no2", "NO2", "PM2.5"), placebo_year = ty, estimate_pct = pct(wb$b),
           lo_pct = pct(wb$lo), hi_pct = pct(wb$hi), p = wb$p, mde_pct = pct(wb$mde), se = wb$se,
           n_obs = wb$n, counties = wb$G, monitors = n_distinct(d$siteid))
  })
}) |>
  group_by(pollutant) |>
  mutate(gate_stat_pct = max(pmax(mde_pct, abs(estimate_pct))), passes = gate_stat_pct <= 5) |>
  ungroup()
write_csv(air_gate, file.path(paths$tab, "air_gate.csv"))
print(air_gate, width = Inf)
