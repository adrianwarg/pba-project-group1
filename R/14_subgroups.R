# Did the effect differ across stations? Two splits, both fixed from May-June 2017-2019, before TPASS:
#   size:     mean daily entries above, or at or below, the median of the 183 stations
#   day type: more entries per workday than per day off ("commuter stations"), or not ("other stations")
# For each group: the main triple difference on its stations, weighted by size. For each split: the
# difference between the two groups, from one model in which every coefficient and fixed effect differs
# by group. Wild cluster bootstrap by county, and Holm's correction over the six tests.
# Checks: the pre-trend test within each group, the placebo years and the fake spring start for each
# test, and the day-type gap with equal weights, in the counties with both kinds of station, and
# without each county in turn.
#
# Needs: data/station_day.csv.gz and data/stations.csv (03_build_panel.R), R/wild_boot.R.
# Output: output/tables/subgroups.csv (the six tests), subgroup_checks.csv
# Takes about 15 minutes.

source("R/00_setup.R")
source("R/wild_boot.R")
base_years <- c(2017, 2018, 2019)
B <- 9999
B_check <- 999
seed_of <- \(label) { u <- utf8ToInt(label); sum(u * seq_along(u)) %% .Machine$integer.max }

# 1. Data and groups -----------------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
bal <- read_csv(file.path(paths$data, "station_day.csv.gz"),
                col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                 long_weekend = "l", .default = "d")) |>
  filter(!is.na(entries)) |>
  mutate(date = as.IDate(date), year = year(date), md = format(date, "%m-%d"), y = log(entries + 1),
         code_yr = paste(code, year), rain_bin = rain_bins(rain_era5), gust_bin = gust_bins(gust_era5)) |>
  inner_join(stations |> filter(balanced) |> select(code, county, cohort), by = "code") |>
  mutate(july = cohort == "Wave 1")

groups <- bal |>
  filter(year %in% base_years, month(date) %in% 5:6) |>
  group_by(code) |>
  summarise(w = mean(entries), workday = mean(entries[!day_off]), day_off = mean(entries[day_off]))
size_cut <- median(groups$w)
groups <- groups |> mutate(large = w > size_cut, commuter = workday > day_off)
bal <- bal |> inner_join(groups |> select(code, w, large, commuter), by = "code")
cat("Median of mean daily entries:", round(size_cut), "| large:", sum(groups$large), "| commuter stations:",
    sum(groups$commuter), "\n")

ddd_data <- function(dat, years = c(base_years, 2023), before = c("05-01", "06-30"), window = c("07-01", "09-30"),
                     tpass_year = 2023) {
  dat |>
    filter(year %in% years, (md >= before[1] & md <= before[2]) | (md >= window[1] & md <= window[2])) |>
    mutate(D = as.integer(july & md >= window[1]), D23 = D * (year == tpass_year))
}

# 2. Estimates ------------------------------------------------------------------------------------------
# The effect in one group: the main model on that group's stations
group_fit <- function(d, label, B) {
  set.seed(seed_of(label))
  wild_boot_any(d, "y", c("D", "D23", "rain_bin", "gust_bin"), "D23", c("code_yr", "date"), "county", w = "w", B = B)
}
# The gap between the groups of a split: D23g is the first group's effect minus the second's (in logs).
# With common_weather, the weather bins are shared by the two groups: in some placebo windows a rare
# bin falls on a single date of one group, where the date effects absorb it.
gap_fit <- function(d, gvar, label, B, weighted = TRUE, common_weather = FALSE) {
  d <- d |> mutate(g = as.integer(.data[[gvar]]), Dg = D * g, D23g = D23 * g, date_g = paste(date, g),
                   rain_g = interaction(rain_bin, g), gust_g = interaction(gust_bin, g))
  weather <- if (common_weather) c("rain_bin", "gust_bin") else c("rain_g", "gust_g")
  set.seed(seed_of(label))
  wild_boot_any(d, "y", c("D", "D23", "Dg", "D23g", weather), "D23g", c("code_yr", "date_g"), "county",
                w = if (weighted) "w" else NULL, B = B)
}
tests <- tribble(
  ~split,     ~group,                 ~gvar,      ~value,
  "Size",     "Above the median",     "large",    TRUE,
  "Size",     "At or below",          "large",    FALSE,
  "Size",     "Gap (above vs below)", "large",    NA,
  "Day type", "Commuter stations",    "commuter", TRUE,
  "Day type", "Other stations",       "commuter", FALSE,
  "Day type", "Gap (commuter vs other)", "commuter", NA)
run_test <- function(i, d, B, tag = "", common_weather = FALSE) {
  t <- tests[i, ]
  label <- paste(t$split, t$group, tag)
  if (is.na(t$value)) gap_fit(d, t$gvar, label, B, common_weather = common_weather)
  else group_fit(filter(d, .data[[t$gvar]] == t$value), label, B)
}

main_d <- ddd_data(bal)
out <- map_dfr(seq_len(nrow(tests)), \(i) {
  wb <- run_test(i, main_d, B)
  t <- tests[i, ]
  dd <- if (is.na(t$value)) main_d else filter(main_d, .data[[t$gvar]] == t$value)
  t |> select(split, group) |>
    mutate(stations = n_distinct(dd$code), july_counties = n_distinct(dd$county[dd$july]),
           later_counties = n_distinct(dd$county[!dd$july]), station_days = nrow(dd),
           share_july_entries = if (is.na(t$value)) NA else
             100 * sum(groups$w[groups$code %in% dd$code[dd$july]]) / sum(groups$w[groups$code %in% main_d$code[main_d$july]]),
           estimate = wb$b, pct = pct(wb$b), lo_pct = pct(wb$lo), hi_pct = pct(wb$hi), p = wb$p, mde_pct = pct(wb$mde))
}) |>
  mutate(p_holm = p.adjust(p, "holm"))
print(out, width = Inf)

# 3. Checks ---------------------------------------------------------------------------------------------
checks <- list()
keep <- \(x) checks[[length(checks) + 1]] <<- x

# Pre-trend test within each group: the event study of 04_analysis.R (section 5) on the group's stations
pre_test <- function(d) {
  d <- d |>
    filter(year %in% c(base_years, 2023), !long_weekend) |>
    mutate(ew = as.integer(date - as.IDate(paste0(year, "-07-01"))) %/% 7) |>
    filter(ew >= -8, ew <= 12) |>
    mutate(bin = pmin(2L * (ew %/% 2L), 10L), tr = as.integer(july), tr23 = tr * (year == 2023))
  fit <- feols(y ~ i(bin, tr, ref = -8) + i(bin, tr23, ref = -8) + rain_bin + gust_bin | code^year + date,
               data = d, weights = ~w, cluster = ~county)
  wald(fit, keep = "^bin::-[0-9]+:tr23$", print = FALSE)$p
}
for (i in which(!is.na(tests$value))) {
  t <- tests[i, ]
  keep(tibble(check = "Pre-trend test (p)", split = t$split, group = t$group,
              value = pre_test(filter(bal, .data[[t$gvar]] == t$value))))
}

# Placebo years and the fake spring start, for each of the six tests (999 draws each)
placebos <- list(list(tag = "Fake start: May-June against March-April 2023", args = list(before = c("03-01", "04-30"), window = c("05-01", "06-30"))),
                 list(tag = "Placebo: 2017 as the TPASS year", args = list(years = base_years, tpass_year = 2017)),
                 list(tag = "Placebo: 2018 as the TPASS year", args = list(years = base_years, tpass_year = 2018)),
                 list(tag = "Placebo: 2019 as the TPASS year", args = list(years = base_years, tpass_year = 2019)))
for (pl in placebos) {
  d <- do.call(ddd_data, c(list(dat = bal), pl$args))
  for (i in seq_len(nrow(tests))) {
    shared <- FALSE
    wb <- tryCatch(run_test(i, d, B_check, pl$tag), error = \(e) NULL)
    if (is.null(wb)) { shared <- TRUE; wb <- run_test(i, d, B_check, pl$tag, common_weather = TRUE) }
    keep(tibble(check = pl$tag, split = tests$split[i], group = tests$group[i], value = pct(wb$b), p = wb$p,
                note = if (shared) "weather bins shared by the two groups" else NA_character_))
  }
}

# The day-type gap with equal weights, in the counties that have both kinds of station, and without
# each county in turn (point estimates)
gap_point <- function(d, weighted = TRUE) {
  d <- d |> mutate(g = as.integer(commuter), Dg = D * g, D23g = D23 * g, date_g = paste(date, g),
                   rain_g = interaction(rain_bin, g), gust_g = interaction(gust_bin, g))
  fit <- feols(y ~ D + D23 + Dg + D23g + rain_g + gust_g | code_yr + date_g, d, weights = if (weighted) ~w else NULL)
  pct(coef(fit)[["D23g"]])
}
both <- main_d |> group_by(county) |> summarise(n_types = n_distinct(commuter)) |> filter(n_types == 2) |> pull(county)
keep(tibble(check = "Day-type gap, equal weights", split = "Day type", group = "Gap (commuter vs other)",
            value = gap_point(main_d, weighted = FALSE)))
keep(tibble(check = sprintf("Day-type gap, only the %d counties with both kinds", length(both)), split = "Day type",
            group = "Gap (commuter vs other)", value = gap_point(filter(main_d, county %in% both))))
loo <- map_dbl(unique(main_d$county), \(cn) gap_point(filter(main_d, county != cn)))
keep(tibble(check = "Day-type gap without each county in turn: smallest", split = "Day type",
            group = "Gap (commuter vs other)", value = min(loo)))
keep(tibble(check = "Day-type gap without each county in turn: largest", split = "Day type",
            group = "Gap (commuter vs other)", value = max(loo)))
keep(tibble(check = "Later counties with commuter stations", split = "Day type", group = "Commuter stations",
            value = n_distinct(main_d$county[main_d$commuter & !main_d$july])))

# 4. Save -------------------------------------------------------------------------------------------------
write_csv(out |> mutate(size_cut = round(size_cut),
                        across(c(pct, lo_pct, hi_pct, mde_pct, share_july_entries), \(v) round(v, 1)),
                        across(c(p, p_holm), \(v) signif(v, 3))),
          file.path(paths$tab, "subgroups.csv"))
checks <- bind_rows(checks)
write_csv(checks, file.path(paths$tab, "subgroup_checks.csv"))
print(checks, n = Inf, width = Inf)
