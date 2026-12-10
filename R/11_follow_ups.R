# Follow-up analyses: days off against workdays (H2), gasoline sales with diesel as a negative control
# (H3, run only if the comparison could detect a 3% change in 2017-2019), and road crashes in the
# October 2023 rollout (descriptive).
#
# Needs: data/station_day.csv.gz, data/stations.csv (03), data/fuel/, data/crashes/ (09),
#        data/controls/ (02), R/wild_boot.R.
# Output: output/tables/followup_gates.csv (what the gasoline and diesel comparisons could detect),
#         followup_results.csv (every estimate)

source("R/00_setup.R")
source("R/wild_boot.R")
B <- 9999
seed_of <- \(label) { u <- utf8ToInt(label); sum(u * seq_along(u)) %% .Machine$integer.max }
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
july_zh <- tpass$county_zh[tpass$cohort_2023 == "Wave 1"]
tra_zh <- tpass$county_zh
main_zh <- setdiff(tra_zh, c("高雄市", "宜蘭縣"))          # without Kaohsiung and Yilan, as for air quality
gates <- list(); out <- list()
keep_gate <- \(x) gates[[length(gates) + 1]] <<- x
keep_out <- \(x) out[[length(out) + 1]] <<- x
row_out <- \(analysis, label, b, lo, hi, p, note, inference, type)
  tibble(analysis, label, estimate = b, pct = pct(b), lo_pct = pct(lo), hi_pct = pct(hi), p, note, inference, type)
power_normal <- \(effect_pct, se) { d <- log(1 + effect_pct / 100) / se; 1 - pnorm(1.96 - d) + pnorm(-1.96 - d) }

# 1. Days off against workdays (H2) -------------------------------------------------------
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l", long_weekend = "l", .default = "d")) |>
  filter(!is.na(entries), year(date) %in% c(2017:2019, 2023), month(date) %in% 5:9) |>
  inner_join(stations |> filter(balanced) |> select(code, county, cohort), by = "code") |>
  mutate(year = year(date), y = log(entries + 1), after = month(date) >= 7, july = cohort == "Wave 1",
         D = as.integer(july & after), D23 = D * (year == 2023), off = as.integer(day_off),
         D_off = D * off, D23_off = D23 * off, code_yr_off = paste(code, year, off),
         rain_bin = rain_bins(rain_era5), gust_bin = gust_bins(gust_era5))
ps <- ps |> left_join(ps |> filter(year != 2023, !after) |> group_by(code) |> summarise(w = mean(entries)), by = "code")
set.seed(seed_of("days off"))
wb <- wild_boot_any(ps, "y", c("D", "D_off", "D23", "D23_off", "rain_bin", "gust_bin"), "D23_off",
                    c("code_yr_off", "date"), "county", w = "w", B = B)
fit_off <- feols(y ~ D + D_off + D23 + D23_off + rain_bin + gust_bin | code_yr_off + date, ps, weights = ~w)
keep_out(row_out("1. Days off", "Effect on days off minus effect on workdays", wb$b, wb$lo, wb$hi, wb$p,
                 sprintf("workdays %+.1f%%, days off %+.1f%% (stations weighted by size)",
                         pct(coef(fit_off)[["D23"]]), pct(coef(fit_off)[["D23"]] + coef(fit_off)[["D23_off"]])),
                 sprintf("WCR bootstrap by county (%d), %s draws", wb$G, format(B, big.mark = ",")), "test"))

# 2. Gasoline, with diesel as a negative control (H3) ----------------------------------------
fuel_all <- read_csv(file.path(paths$data, "fuel", "county_month_fuel.csv"), show_col_types = FALSE) |>
  filter(county_zh %in% tra_zh, year %in% c(2017:2019, 2023), month %in% 3:9) |>
  mutate(july = county_zh %in% july_zh, cty_yr = paste(county_zh, year), ym = paste(year, month))
fuel_all <- fuel_all |> left_join(fuel_all |> filter(year != 2023, month %in% 5:6) |> group_by(county_zh) |>
                                    summarise(w_gas = mean(gasoline_kl), w_dsl = mean(diesel_kl)), by = "county_zh")
fuel_fit <- function(counties, outcome, ty, years = c(2017:2019, 2023), months_before = 5:6, months_after = 7:9) {
  d <- fuel_all |> filter(county_zh %in% counties, year %in% years, month %in% c(months_before, months_after)) |>
    mutate(D = as.integer(july & month %in% months_after), D23 = D * (year == ty), y = log(.data[[outcome]]))
  set.seed(seed_of(paste(outcome, ty, length(counties), min(months_before))))
  wild_boot_any(d, "y", c("D", "D23"), "D23", c("cty_yr", "ym"), "county_zh",
                w = if (outcome == "gasoline_kl") "w_gas" else "w_dsl", B = B)
}
fuel_gate <- \(outcome) map_dfr(c(2017, 2018, 2019), \(ty) {
  wb <- fuel_fit(main_zh, outcome, ty, years = 2017:2019)
  tibble(outcome, fake_year = ty, estimate_pct = pct(wb$b), mde_pct = pct(wb$mde), se = wb$se, line_pct = 3)
}) |> mutate(gate_stat_pct = max(pmax(mde_pct, abs(estimate_pct))), passes = gate_stat_pct <= line_pct)
g_gas <- fuel_gate("gasoline_kl"); keep_gate(g_gas)
g_dsl <- fuel_gate("diesel_kl") |> mutate(passes = NA); keep_gate(g_dsl)   # diesel's MDE, for the reading rule
fuel_inf <- \(wb) sprintf("WCR bootstrap by county (%d), %s draws", wb$G, format(B, big.mark = ","))
if (g_gas$passes[1]) {
  wb <- fuel_fit(main_zh, "gasoline_kl", 2023)
  keep_out(row_out("2. Gasoline", "Gasoline sales (17 counties, without Kaohsiung and Yilan)", wb$b, wb$lo, wb$hi, wb$p,
                   sprintf("weighted average of county changes, weights = May-June 2017-2019 sales; power at -1%%: %.0f%% (normal approximation)",
                           100 * power_normal(-1, wb$se)), fuel_inf(wb), "test"))
  gas_b <- wb$b
  wb <- fuel_fit(main_zh, "diesel_kl", 2023)
  rule <- if (wb$lo > 0 || wb$hi < 0 || max(g_dsl$mde_pct) > abs(pct(gas_b))) "cannot rule out a regional shock" else "no sign of a regional shock"
  keep_out(row_out("2. Gasoline", "Diesel sales (negative control)", wb$b, wb$lo, wb$hi, wb$p,
                   paste0("reading rule: ", rule, "; diesel MDE ", round(max(g_dsl$mde_pct), 1), "%"), fuel_inf(wb), "check"))
  wb <- fuel_fit(main_zh, "gasoline_kl", 2023, months_before = 3:4, months_after = 5:6)
  keep_out(row_out("2. Gasoline", "Gasoline, fake start: May-June against March-April (check)", wb$b, wb$lo, wb$hi, wb$p,
                   "", fuel_inf(wb), "check"))
}

# 3. Road crashes in the October 2023 rollout (descriptive) ---------------------------------------------------------------------------
busiest <- stations |> filter(balanced) |> group_by(county_zh) |> slice_max(mean_entries_2022, n = 1) |> ungroup() |>
  select(county_zh, code) |>
  left_join(read_csv(file.path(paths$data, "controls", "station_weather_cell.csv"), col_types = cols(code = "c", .default = "d")) |>
              select(code, cell_lat, cell_lon), by = "code") |>
  mutate(cell_lat = round(cell_lat, 1), cell_lon = round(cell_lon, 1))
era5 <- read_csv(file.path(paths$data, "controls", "weather_daily_era5.csv"), show_col_types = FALSE) |>
  mutate(cell_lat = round(cell_lat, 1), cell_lon = round(cell_lon, 1))
crash_panel <- expand_grid(county_zh = tra_zh, date = seq(as.Date("2018-01-01"), as.Date("2023-12-31"), by = "day")) |>
  filter(year(date) %in% c(2018, 2019, 2023), month(date) >= 3) |>
  left_join(read_csv(file.path(paths$data, "crashes", "county_day_crashes.csv.gz"), show_col_types = FALSE), by = c("county_zh", "date")) |>
  mutate(across(c(crashes, scooter_crashes), \(v) coalesce(as.numeric(v), 0))) |>
  left_join(busiest |> select(county_zh, cell_lat, cell_lon), by = "county_zh") |>
  left_join(era5, by = c("cell_lat", "cell_lon", "date")) |>
  mutate(year = year(date), md = format(date, "%m-%d"), rain_bin = rain_bins(rain_mm), gust_bin = gust_bins(gust_kmh),
         cty_yr = paste(county_zh, year))
crash_fit <- function(counties, outcome = "crashes", ty = 2023, years = c(2018, 2019, 2023), before = c("05-01", "06-30"),
                      window = c("07-01", "09-30"), treated = july_zh, ri = FALSE) {
  d <- crash_panel |> filter(county_zh %in% counties, year %in% years,
                             (md >= before[1] & md <= before[2]) | (md >= window[1] & md <= window[2]))
  f <- as.formula(paste(outcome, "~ D + D23 + rain_bin + gust_bin | cty_yr + date"))
  est <- \(tr, dd = d) { dd <- dd |> mutate(D = as.integer(county_zh %in% tr & md >= window[1]), D23 = D * (year == ty))
    coef(fepois(f, dd))[["D23"]] }
  b <- est(treated)
  bj <- map_dbl(counties, \(cn) est(treated, filter(d, county_zh != cn)))
  G <- length(counties); se <- sqrt((G - 1) / G * sum((bj - b)^2)); tc <- qt(0.975, G - 1)
  r <- list(b = b, se = se, lo = b - tc * se, hi = b + tc * se, p = 2 * pt(-abs(b / se), G - 1), mde = (tc + qnorm(0.8)) * se, G = G)
  if (ri) {                                    # every way to choose length(treated) of the counties as treated
    perm <- combn(counties, length(treated), simplify = FALSE) |> map_dbl(\(tr) est(tr))
    r$p_ri <- mean(abs(perm) >= abs(b) - 1e-12); r$n_ri <- length(perm)
  }
  r
}
crash_inf <- \(r) sprintf("Poisson, county jackknife (CV3), t with %d df", r$G - 1)
# A nationwide reform of traffic penalties started on June 30, 2023, so the July counties cannot be
# compared with the later counties in July-September. In October-December, the reform applied to both
# the October counties and the January 2024 counties.
oct_zh <- c("新竹市", "新竹縣", "花蓮縣", "雲林縣", "嘉義市", "嘉義縣")
r <- crash_fit(oct_zh, before = c("08-01", "09-30"), window = c("10-02", "12-31"), treated = c("新竹市", "新竹縣", "花蓮縣"), ri = TRUE)
keep_out(row_out("3. Crashes", "Casualty crashes, October rollout (Hsinchu City and County, Hualien vs Yunlin, Chiayi City and County)",
                 r$b, r$lo, r$hi, r$p, sprintf("the penalty reform was in force in both windows; randomization inference p = %.2f (%d assignments)", r$p_ri, r$n_ri),
                 crash_inf(r), "descriptive"))

# 4. Save ----------------------------------------------------------------------------------------------
gates <- bind_rows(gates)
write_csv(gates, file.path(paths$tab, "followup_gates.csv"))
print(gates, width = Inf)
res <- bind_rows(out)
write_csv(res, file.path(paths$tab, "followup_results.csv"))
print(res |> select(analysis, label, pct, lo_pct, hi_pct, p, type), width = Inf, n = Inf)
