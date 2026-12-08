# What an effect of this size means (question 2 in analysis_plan.md, spec v3 section 4).
# Calculations only, no tests. Every input is a column of output/tables/significance.csv with its source.
#
# Sources:
#   output/tables/results.csv and precision.csv (04_analysis.R): the change in total entries (Poisson)
#     and its upper limit.
#   data/tra_daily.csv.gz and data/stations.csv (01, 03): TRA entries at every station.
#   data/source_figures.csv: figures typed by hand from the official evaluation (IOT 2026) and from
#     Paulley et al. (2006), with the page of each.
#   TRA passenger-km by train class (data.gov.tw #45069) and passengers by train class (#30529), for the
#     average trip length in 2019 (#45069 ends in 2021, so 2023 is not available).
# Output: output/tables/significance.csv, output/figures/fig7_significance.png

source("R/00_setup.R")
src <- read_csv(file.path(paths$data, "source_figures.csv"), show_col_types = FALSE)
fig <- \(n) src$value[src$name == n]
s <- fig("pass_share_tra_sep2023") / 100
out <- list()
put <- \(item, measure, value, unit, note = "") out[[length(out) + 1]] <<- tibble(item, measure, value, unit, note)

# The effect on total entries (Poisson, ERA5 weather): estimate and upper limit of the 95% interval
results <- read_csv(file.path(paths$tab, "results.csv"), show_col_types = FALSE)
precision <- read_csv(file.path(paths$tab, "precision.csv"), show_col_types = FALSE)
pois_row <- results |> filter(estimand == "Total entries", str_starts(spec, "Main: "))
effect <- c(estimate = pct(pois_row$estimate),
            upper_limit = precision$largest_effect_allowed_pct[precision$estimand == "Total entries"])
added_share <- effect / (100 + effect)       # share of July-September 2023 entries that TPASS added
put("0. Effect", paste("Change in total entries,", names(effect)), effect, "percent",
    "Poisson, July counties, July-September 2023 (results.csv)")

# 1. Added entries per day ----------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
daily <- read_csv(file.path(paths$data, "tra_daily.csv.gz"), col_types = cols(date = "D", code = "c", .default = "i")) |>
  inner_join(stations |> select(code, cohort, balanced), by = "code")
jul_sep23 <- daily |> filter(cohort == "Wave 1", date >= as.Date("2023-07-01"), date <= as.Date("2023-09-30"))
days <- n_distinct(jul_sep23$date)
B <- c(sample = sum(jul_sep23$entries[jul_sep23$balanced], na.rm = TRUE) / days,
       all = sum(jul_sep23$entries, na.rm = TRUE) / days)
put("1. Added entries", "Mean daily entries, July-county sample stations, Jul-Sep 2023", B[["sample"]], "entries a day",
    sprintf("%d stations", n_distinct(jul_sep23$code[jul_sep23$balanced])))
put("1. Added entries", "Mean daily entries, all July-county stations, Jul-Sep 2023", B[["all"]], "entries a day",
    sprintf("%d stations; the same percent effect assumed at stations outside the sample", n_distinct(jul_sep23$code)))
for (k in names(effect)) {
  put("1. Added entries", paste("Added entries a day, sample stations, at the", sub("_", " ", k)),
      B[["sample"]] * added_share[[k]], "entries a day")
  put("1. Added entries", paste("Added entries a day, all July-county stations, at the", sub("_", " ", k)),
      B[["all"]] * added_share[[k]], "entries a day")
  put("1. Added entries", paste("Added entries, July-September 2023, all July-county stations, at the", sub("_", " ", k)),
      B[["all"]] * added_share[[k]] * days, "entries", sprintf("%d days", days))
}

# 2. Share of pass trips that would have been made anyway -----------------------------------------------
for (k in names(effect)) {
  put("2. Anyway", paste("Pass trips that would have been made anyway, at the", sub("_", " ", k)),
      100 * (1 - added_share[[k]] / s), "percent of pass trips",
      sprintf("1 - [e / (100 + e)] / s, s = %.2f%% (pass share of TRA trips, Sep 2023, national)", 100 * s))
}

# 3. Pass trips per added trip, and the average trip length (used for CO2 in item 6) ---------------------
# The money per added trip at a full single fare was dropped in spec v4: IOT 2026 gives the fare gap by
# pass scheme for all modes together (Table 6.69), never TRA's part of it.
trip_dir <- file.path(paths$raw, "tra")
pkm <- download_logged("https://ods.railway.gov.tw/tra-ods-web/ods/download/dataResource/f7b0c7e4e7034dbf8f311edbc20b6401",
                       file.path(trip_dir, "tra_passenger_km.csv"), "data.gov.tw #45069: TRA passenger-km by train class") |>
  read_csv(show_col_types = FALSE)
pax <- download_logged("https://ods.railway.gov.tw/tra-ods-web/ods/download/dataResource/2368c96097c64fb3bc166d1ee33ced82",
                       file.path(trip_dir, "tra_passengers.csv"), "data.gov.tw #30529: TRA passengers by train class") |>
  read_csv(show_col_types = FALSE)
classes <- c("自強號", "莒光號", "區間列車", "普通車")
pkm19 <- pkm |> filter(年別 == 2019); pax19 <- pax |> filter(年別 == 2019)
trip_km <- c(all_trips = sum(map_dbl(classes, \(cl) pkm19[[paste0(cl, "延人公里")]])) / sum(map_dbl(classes, \(cl) pax19[[cl]])),
             local_trains = pkm19[["區間列車延人公里"]] / pax19[["區間列車"]])
put("3. Pass trips", "Average TRA trip, 2019", trip_km[["all_trips"]], "km", "passenger-km / passengers (#45069, #30529)")
put("3. Pass trips", "Average local-train trip, 2019", trip_km[["local_trains"]], "km", "區間列車 (#45069, #30529)")
for (k in names(effect)) {
  per_added <- s / added_share[[k]]
  put("3. Pass trips", paste("Pass trips per added trip, at the", sub("_", " ", k)), per_added, "trips",
      "s x (100 + e) / e: trips with the pass discount for each trip TPASS added")
}

# 4. The official figure, reproduced from the open data -------------------------------------------------------
# IOT compares TRA trips in March and June 2024 with the same months of 2023 (Table 6.21, all counties).
month_total <- daily |>
  filter(format(date, "%Y-%m") %in% c("2023-03", "2024-03", "2023-06", "2024-06")) |>
  group_by(ym = format(date, "%Y-%m")) |>
  summarise(entries = sum(entries, na.rm = TRUE))
growth <- \(m) 100 * (month_total$entries[month_total$ym == paste0("2024-", m)] /
                        month_total$entries[month_total$ym == paste0("2023-", m)] - 1)
put("4. Official comparison", "TRA entries, March 2024 against March 2023 (our data, all stations)", growth("03"), "percent")
put("4. Official comparison", "TRA trips, March 2024 against March 2023 (IOT Table 6.21)", fig("iot_tra_growth_mar2024"), "percent")
put("4. Official comparison", "TRA entries, June 2024 against June 2023 (our data, all stations)", growth("06"), "percent")
put("4. Official comparison", "TRA trips, June 2024 against June 2023 (IOT Table 6.21)", fig("iot_tra_growth_jun2024"), "percent")

# 5. What published fare elasticities predict -------------------------------------------------------------
# Pass trips change by (price ratio)^elasticity - 1; total TRA trips by the pass share times that.
grid <- expand_grid(ratio = c(fig("price_ratio_low"), fig("price_ratio_high")),
                    elasticity = c(fig("elasticity_low"), fig("elasticity_high"))) |>
  mutate(pass_trips = 100 * (ratio^elasticity - 1), total = s * pass_trips)
put("5. Elasticities", "Predicted change in TRA trips, smallest (price 50% of the fare, elasticity -0.29)",
    min(grid$total), "percent", "s x [(price ratio)^elasticity - 1]; Paulley et al. 2006; IOT p. 271")
put("5. Elasticities", "Predicted change in TRA trips, largest (price 30% of the fare, elasticity -0.50)",
    max(grid$total), "percent", "a benchmark: constant elasticities are a rough guide for cuts this large")

# 6. CO2 at the upper limit -----------------------------------------------------------------------------------
# Every added trip is assumed to replace a car trip of the full length, one person in the car: an upper bound.
added_92 <- B[["all"]] * added_share[["upper_limit"]] * days
for (k in names(trip_km)) {
  t_co2 <- added_92 * trip_km[[k]] * fig("car_g_co2_per_km") / 1e6
  put("6. CO2", paste("CO2 cut, July-September 2023, upper bound,", if (k == "all_trips") "average trip" else "local-train trip"),
      t_co2, "t CO2", "added trips at the upper limit x trip length x car g/km")
  put("6. CO2", paste("Per month,", if (k == "all_trips") "average trip" else "local-train trip"),
      t_co2 / days * 365.25 / 12, "t CO2 a month")
  put("6. CO2", paste("Value at the carbon fee, July-September 2023,", if (k == "all_trips") "average trip" else "local-train trip"),
      t_co2 * fig("carbon_fee_ntd_per_t"), "NT$", "NT$300 a tonne is Taiwan's carbon fee, not a social cost of carbon")
}
put("6. CO2", "IOT: TPASS's CO2 cut (pp. 216-217, 430)", fig("iot_co2_total_t_month"), "t CO2 a month", "all of TPASS, all modes")
put("6. CO2", "IOT: TPASS's CO2 cut (p. 274)", fig("iot_co2_p274_t_month"), "t CO2 a month", "all of TPASS, all modes")
put("6. CO2", "IOT: value of the CO2 cut at NT$300 a tonne (Table 6.66), in tonnes", fig("iot_co2_value_ntd_year") /
      fig("carbon_fee_ntd_per_t") / 12, "t CO2 a month", "NT$103.3 million a year / NT$300 / 12")
put("6. CO2", "IOT's car CO2 cut in car-km", fig("iot_co2_car_t_month") / fig("car_g_co2_per_km"), "million car-km a month",
    "12,711 t / 128.51 g/km")
put("6. CO2", "IOT's scooter CO2 cut in scooter-km", fig("iot_co2_scooter_t_month") / fig("scooter_g_co2_per_km"),
    "million scooter-km a month", "2,610 t / 88.06 g/km")

significance <- bind_rows(out)
write_csv(significance, file.path(paths$tab, "significance.csv"))
print(significance |> mutate(value = signif(value, 4)) |> select(item, measure, value, unit), n = Inf, width = Inf)

# 7. Figure: the official comparison, the elasticity benchmark and our estimate, on one axis -----------------
val <- \(m) significance$value[significance$measure == m]
lab <- c(official_mar = "Official comparison:\nMarch 2024 vs. March 2023",
         official_jun = "Official comparison:\nJune 2024 vs. June 2023",
         elasticity = "What fare elasticities predict",
         ours = "Our estimate: effect of TPASS,\nJuly-September 2023")
fig7_d <- tibble(
  row = factor(names(lab), levels = rev(names(lab)), labels = rev(lab)),
  mid = c(growth("03"), growth("06"), NA, pct(pois_row$estimate)),
  lo = c(NA, NA, min(grid$total), pois_row$lo_pct),
  hi = c(NA, NA, max(grid$total), effect[["upper_limit"]]),
  ours = names(lab) == "ours")
fig7 <- ggplot(fig7_d, aes(y = row)) +
  geom_vline(xintercept = 0, color = "grey40") +
  geom_errorbar(aes(xmin = lo, xmax = hi, color = ours), orientation = "y", width = 0.2, linewidth = 0.8, na.rm = TRUE) +
  geom_point(aes(x = mid, color = ours), size = 3, na.rm = TRUE) +
  geom_text(aes(x = coalesce(mid, (lo + hi) / 2),
                label = if_else(is.na(mid), sprintf("%.0f%% to %.0f%%", lo, hi), sprintf("%+.1f%%", mid))),
            nudge_y = 0.3, size = 3.6, color = "grey20") +
  scale_color_manual(values = c(`TRUE` = "indianred", `FALSE` = "steelblue"), guide = "none") +
  scale_x_continuous(labels = \(x) paste0(x, "%"), expand = expansion(mult = c(0.03, 0.06))) +
  labs(x = "Change in TRA trips", y = NULL,
       caption = paste0("Official comparison: all TRA entries in our data; IOT 2026 (Table 6.21) reports +",
                        sprintf("%.1f", fig("iot_tra_growth_mar2024")), "% and +",
                        sprintf("%.1f", fig("iot_tra_growth_jun2024")), "%.\n",
                        "Elasticities: pass prices at 30-50% of the fare and short-run elasticities of -0.29 to -0.50\n",
                        "(Paulley et al. 2006), times the 25% of TRA trips made with a pass.\n",
                        "Our estimate: change in total entries in the July counties (Poisson), with its 95% interval.")) +
  theme_minimal(base_size = 12) +
  theme(panel.grid.major.y = element_blank(), panel.grid.minor = element_blank(),
        plot.caption = element_text(hjust = 0, color = "grey30"), plot.caption.position = "plot")
ggsave(file.path(paths$fig, "fig7_significance.png"), fig7, width = 8, height = 4.4, dpi = 200, bg = "white")
