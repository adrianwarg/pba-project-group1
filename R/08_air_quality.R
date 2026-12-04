# Air quality at the Ministry of Environment monitors (question 4 in analysis_plan.md, spec v3).
#
# Sources (Ministry of Environment open data API; the key is the public one on the dataset pages):
#   Hourly air quality index with pollutant concentrations for every monitor (data.gov.tw #151824,
#     API aqx_p_488). Rows before 2019 have no monitor ID or coordinates, so monitors are matched
#     by name.
#   Monitor list with county and coordinates (API aqx_p_07).
# Output:
#   data-raw/air/aqi_hourly_<year>.csv.gz   every hourly row, as downloaded (not in git)
#   data/air/monitors.csv                   monitor ID, name, type, county and coordinates
#   data/air/monitor_day.csv.gz             daily mean NO2 and PM2.5 per monitor, May-September
# 2023 is downloaded only after the check of what the design can detect, which uses 2017-2019
# alone (spec v3).

source("R/00_setup.R")
raw_dir <- file.path(paths$raw, "air")
out_dir <- file.path(paths$data, "air")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

air_years <- c(2017, 2018, 2019)
key <- "api_key=af57253c-e838-46da-a1f5-12b43afd75f3"

# 1. Monitor list ------------------------------------------------------------------------------
monitors <- download_logged(
  paste0("https://data.moenv.gov.tw/api/v2/aqx_p_07?", key, "&limit=1000&format=JSON"),
  file.path(raw_dir, "monitors.json"), "MOENV API aqx_p_07: air quality monitor list") |>
  fromJSON() |>
  as_tibble() |>
  transmute(siteid, sitename, sitetype, county_zh = str_replace_all(county, "台", "臺"),
            lon = as.numeric(twd97lon), lat = as.numeric(twd97lat)) |>
  left_join(tpass |> select(county_zh, county, cohort = cohort_2023), by = "county_zh")
write_csv(monitors, file.path(out_dir, "monitors.csv"))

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
