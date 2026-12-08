# Follow-up analyses of spec v4 (analysis_plan.md, sections 3-6, as revised after the methodologist
# review): days off against workdays (test 1), gasoline sales with diesel as a negative control (test 2,
# gated), road crashes (descriptive) and house prices near TRA stations (a descriptive figure).
#
# Needs: data/station_day.csv.gz, data/stations.csv (03), data/fuel/, data/crashes/, data/housing/
#        (09), data-raw/tra/tra_stations.json (01), data-raw/income/fia_income_111.csv (07),
#        data/controls/ (02), R/wild_boot.R.
# Output: output/tables/followup_gates.csv, followup_results.csv (every estimate; Holm-adjusted p-values
#         for the two tests), house_price_index.csv; output/figures/fig8_house_prices.png

source("R/00_setup.R")
source("R/wild_boot.R")
B <- 9999
seed_of <- \(label) { u <- utf8ToInt(label); sum(u * seq_along(u)) %% .Machine$integer.max }
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
july_zh <- tpass$county_zh[tpass$cohort_2023 == "Wave 1"]
tra_zh <- tpass$county_zh
main_zh <- setdiff(tra_zh, c("高雄市", "宜蘭縣"))          # without Kaohsiung and Yilan, as for air quality
east_zh <- c("宜蘭縣", "花蓮縣", "臺東縣")
gates <- list(); out <- list()
keep_gate <- \(x) gates[[length(gates) + 1]] <<- x
keep_out <- \(x) out[[length(out) + 1]] <<- x
row_out <- \(analysis, label, b, lo, hi, p, note, inference, type)
  tibble(analysis, label, estimate = b, pct = pct(b), lo_pct = pct(lo), hi_pct = pct(hi), p, note, inference, type)
power_normal <- \(effect_pct, se) { d <- log(1 + effect_pct / 100) / se; 1 - pnorm(1.96 - d) + pnorm(-1.96 - d) }

# 1. Days off against workdays (follow-up test 1) -------------------------------------------------------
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

# 2. Gasoline, with diesel as a negative control (follow-up test 2) ----------------------------------------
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
                   paste0("reading rule (spec v4): ", rule, "; diesel MDE ", round(max(g_dsl$mde_pct), 1), "%"), fuel_inf(wb), "check"))
  for (chk in list(list("Gasoline, all 19 counties (check)", tra_zh, 5:6, 7:9),
                   list("Gasoline, without the east coast (check)", setdiff(main_zh, east_zh), 5:6, 7:9),
                   list("Gasoline, fake start: May-June against March-April (check)", main_zh, 3:4, 5:6))) {
    wb <- fuel_fit(chk[[2]], "gasoline_kl", 2023, months_before = chk[[3]], months_after = chk[[4]])
    keep_out(row_out("2. Gasoline", chk[[1]], wb$b, wb$lo, wb$hi, wb$p, "", fuel_inf(wb), "check"))
  }
}

# 3. Road crashes (descriptive) ---------------------------------------------------------------------------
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
# What the data can detect: placebo contrasts in 2018 and 2019 (each is the other's mirror image)
placebo <- list(crash_fit(main_zh, ty = 2018, years = 2018:2019),
                crash_fit(main_zh, ty = 2018, years = 2018:2019, before = c("03-01", "04-30"), window = c("05-01", "06-30")))
keep_gate(tibble(outcome = "crashes (descriptive; no gate)", fake_year = 2018, estimate_pct = map_dbl(placebo, \(r) pct(r$b)),
                 mde_pct = map_dbl(placebo, \(r) pct(r$mde)), se = map_dbl(placebo, "se"), line_pct = NA_real_,
                 gate_stat_pct = NA_real_, passes = NA, contrast = c("Jul-Sep vs May-Jun", "May-Jun vs Mar-Apr")))
lab <- "TPASS plus any difference in the June 30, 2023 penalty reform's effect"
r <- crash_fit(main_zh); keep_out(row_out("3. Crashes", "Casualty crashes (17 counties)", r$b, r$lo, r$hi, r$p, lab, crash_inf(r), "descriptive"))
r <- crash_fit(tra_zh); keep_out(row_out("3. Crashes", "Casualty crashes, all 19 counties", r$b, r$lo, r$hi, r$p, lab, crash_inf(r), "descriptive"))
r <- crash_fit(main_zh, "scooter_crashes"); keep_out(row_out("3. Crashes", "Crashes involving a scooter (17 counties)", r$b, r$lo, r$hi, r$p, lab, crash_inf(r), "descriptive"))
oct_zh <- c("新竹市", "新竹縣", "花蓮縣", "雲林縣", "嘉義市", "嘉義縣")
r <- crash_fit(oct_zh, before = c("08-01", "09-30"), window = c("10-02", "12-31"), treated = c("新竹市", "新竹縣", "花蓮縣"), ri = TRUE)
keep_out(row_out("3. Crashes", "Casualty crashes, October rollout (Hsinchu City and County, Hualien vs Yunlin, Chiayi City and County)",
                 r$b, r$lo, r$hi, r$p, sprintf("the penalty reform was in force in both windows; randomization inference p = %.2f (%d assignments)", r$p_ri, r$n_ri),
                 crash_inf(r), "descriptive"))

# 4. House prices near TRA stations (descriptive figure) --------------------------------------------------
fia <- read_csv(file.path(paths$raw, "income", "fia_income_111.csv"), col_types = cols(.default = "c")) |>
  set_names(c("township", "village", paste0("x", 1:8))) |>
  filter(village == "合計") |> pull(township)
addr <- fromJSON(file.path(paths$raw, "tra", "tra_stations.json")) |> as_tibble() |>
  transmute(address = stationAddrTw |> str_remove_all("[[:space:]]") |> str_replace_all("台", "臺"))
station_twp <- unique(unlist(map(addr$address, \(a) { m <- fia[startsWith(a, fia)]; if (length(m)) m[which.max(nchar(m))] else character(0) })))
sales <- read_csv(file.path(paths$data, "housing", "sales.csv.gz"), show_col_types = FALSE) |>
  filter(county_zh %in% tra_zh) |>
  mutate(key = paste0(county_zh, township), station = key %in% station_twp, july = county_zh %in% july_zh,
         age_bin = cut(age, c(-Inf, 5, 10, 20, 30, 40, Inf), right = FALSE) |> fct_na_value_to_level("unknown"),
         area_bin = cut(area_m2, quantile(area_m2, 0:10 / 10), include.lowest = TRUE),
         rooms_bin = factor(pmin(coalesce(rooms, 0), 4)), y = log(price_m2),
         month = floor_date(date, "month"))
hed <- feols(y ~ i(type) + age_bin + area_bin + rooms_bin | key, sales)
sales <- sales[obs(hed), ] |> mutate(y_adj = resid(hed))
index <- sales |>
  mutate(group = paste(if_else(july, "July counties", "Later counties"), if_else(station, "with a TRA station", "without one"), sep = ", ")) |>
  group_by(group, month) |>
  summarise(y = mean(y_adj), n = n(), .groups = "drop") |>
  group_by(group) |>
  mutate(index_pct = 100 * (y - mean(y[month >= as.Date("2023-01-01") & month < as.Date("2023-07-01")]))) |>
  ungroup()
write_csv(index, file.path(paths$tab, "house_price_index.csv"))
cat("House sales in the figure:", nrow(sales), "| station townships:", n_distinct(sales$key[sales$station]), "of", n_distinct(sales$key), "\n")
fig8 <- ggplot(index, aes(month, index_pct, color = group, linetype = group)) +
  geom_hline(yintercept = 0, color = "grey50") +
  geom_vline(xintercept = as.Date(c("2023-07-01", "2023-08-01", "2023-10-01")), color = "grey40", linetype = "dotted") +
  annotate("text", x = as.Date(c("2023-07-01", "2023-08-01", "2023-10-01")), y = Inf, vjust = c(1.3, 3.3, 5.3), hjust = -0.04,
           size = 3, color = "grey25", label = c("July 1: TPASS covers TRA in the July counties", "August 1: youth mortgages (新青安)",
                                                  "October 2: TPASS covers TRA in the first later counties")) +
  geom_line(linewidth = 0.8) +
  scale_color_manual(values = c("indianred", "indianred", "steelblue", "steelblue")) +
  scale_linetype_manual(values = c("solid", "dashed", "solid", "dashed")) +
  labs(x = NULL, y = "Price per m², % from Jan-Jun 2023", color = NULL, linetype = NULL,
       caption = paste("Dwelling sales, adjusted for building type, age, floor area, rooms and township; each line is set to 0",
                       "for January-June 2023.\nDescriptive only: house prices reflect long-run access, which the later counties",
                       "also expected. Source: actual-price registration (MOI).")) +
  theme_minimal(base_size = 11) + theme(legend.position = "top", plot.caption = element_text(hjust = 0, color = "grey30"))
ggsave(file.path(paths$fig, "fig8_house_prices.png"), fig8, width = 9, height = 4.6, dpi = 200, bg = "white")

# 5. Save ----------------------------------------------------------------------------------------------
gates <- bind_rows(gates)
write_csv(gates, file.path(paths$tab, "followup_gates.csv"))
print(gates, width = Inf)
res <- bind_rows(out)
res$p_holm <- NA_real_
res$p_holm[res$type == "test"] <- p.adjust(res$p[res$type == "test"], method = "holm")
write_csv(res, file.path(paths$tab, "followup_results.csv"))
print(res |> select(analysis, label, pct, lo_pct, hi_pct, p, p_holm, type), width = Inf, n = Inf)
