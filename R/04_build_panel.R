# Build the station table and the station-day analysis panel.
#
# Needs: data/tra_daily.csv.gz and data-raw/tra/tra_stations.json (01_download_tra.R),
#        data/controls/ (02_download_controls.R), data/tpass_dates.csv (by hand, with sources).
# Output:
#   data/stations.csv      one row per TRA station: county, TPASS cohort, coordinates, savings dose,
#                          and whether it is in the analysis sample
#   data/station_day.csv.gz  sample stations, every day of 2019 (from Apr 23) and 2022-2024,
#                          with weather bins and holiday flags

source("R/00_setup.R")

# 1. Stations: code -> name, county, TPASS cohort ----------------------------------------
stations <- fromJSON(file.path(paths$raw, "tra", "tra_stations.json")) |>
  as_tibble() |>
  transmute(code = stationCode, name_zh = stationName, name_en = stationEName,
            county_zh = stationAddrTw |> str_remove_all("[[:space:]]") |>
              str_replace_all("台", "臺") |> str_sub(1, 3),
            lat = suppressWarnings(as.numeric(word(gps, 1))),
            lon = suppressWarnings(as.numeric(word(gps, 2)))) |>
  filter(!code %in% c("1001", "1998", "5999")) |>     # round-island ticket code, rail yard, workshop
  inner_join(tpass |> select(county_zh, county, cohort = cohort_2023, tra_start), by = "county_zh") |>
  mutate(region = case_when(county %in% regions$North ~ "North",
                            county %in% regions$Central ~ "Central",
                            county %in% regions$South ~ "South",
                            TRUE ~ "Other"))

# 2. Savings dose for wave-1 stations ---------------------------------------------------------
# Monthly savings from TPASS for a daily commuter to the regional hub, at 2023 local-train fares
# (NT$1.46/km, minimum NT$15; fares rose in June 2025): 22 workdays x 2 trips, minus the pass price.
# Hubs: Taipei (north), Taichung (central), the nearer of Tainan or Kaohsiung (south).
hub_km <- read_csv(file.path(paths$data, "controls", "distance_to_hubs.csv"),
                   col_types = cols(code = "c", .default = "d"))
stations <- stations |>
  left_join(hub_km, by = "code") |>
  mutate(km_hub = case_when(cohort != "Wave 1" ~ NA_real_,
                            region == "North" ~ km_1000,
                            region == "Central" ~ km_3300,
                            region == "South" ~ pmin(km_4220, km_4400)),
         pass_price = case_when(cohort != "Wave 1" ~ NA_real_,
                                region == "North" ~ 1200,
                                county == "Taichung City" ~ 699,   # Taichung residents' price
                                TRUE ~ 999),
         fare_2023 = pmax(15, round(1.46 * km_hub)),
         savings = pmax(0, 44 * fare_2023 - pass_price)) |>
  select(-c(km_1000, km_3300, km_4220, km_4400))

# 3. Analysis sample ---------------------------------------------------------------------------
# Keep stations with data on >= 95% of days in 2019 (from Apr 23), 2022 and 2023, and >= 50
# entries/day in 2022. The size rule uses pre-TPASS data only.
daily <- read_csv(file.path(paths$data, "tra_daily.csv.gz"),
                  col_types = cols(date = "D", code = "c", .default = "i")) |>
  as.data.table()
daily[, date := as.IDate(date)]
coverage <- daily[, .(days19 = sum(year(date) == 2019), days22 = sum(year(date) == 2022),
                      days23 = sum(year(date) == 2023),
                      mean22 = mean(entries[year(date) == 2022]),
                      mean19 = mean(entries[year(date) == 2019])), by = code]
stations <- stations |>
  left_join(as_tibble(coverage), by = "code") |>
  mutate(in_sample = coalesce(days19 >= 0.95 * 253 & days22 >= 0.95 * 365 &
                                days23 >= 0.95 * 365 & mean22 >= 50, FALSE)) |>
  select(code, name_en, name_zh, county, county_zh, region, cohort, tra_start, lat, lon,
         km_hub, fare_2023, pass_price, savings, mean_entries_2019 = mean19,
         mean_entries_2022 = mean22, in_sample)
write_excel_csv(stations, file.path(paths$data, "stations.csv"))
cat("Ridership codes with no station match:",
    paste(setdiff(unique(daily$code), stations$code), collapse = " "), "\n")
print(stations |> count(cohort, in_sample))

# 4. Station-day panel with controls ---------------------------------------------------------------
calendar <- read_csv(file.path(paths$data, "controls", "calendar.csv"), show_col_types = FALSE) |>
  transmute(date = as.IDate(date), day_off, long_weekend)
station_cell <- read_csv(file.path(paths$data, "controls", "station_weather_cell.csv"),
                         col_types = cols(code = "c", .default = "d")) |>
  select(code, cell)
weather <- read_csv(file.path(paths$data, "controls", "weather_daily.csv"),
                    col_types = cols(date = "D", .default = "d")) |>
  mutate(date = as.IDate(date))

panel <- daily[year(date) %in% c(2019, 2022, 2023, 2024)] |>
  as_tibble() |>
  inner_join(stations |> filter(in_sample) |> select(code), by = "code") |>
  left_join(station_cell, by = "code") |>
  left_join(weather, by = c("cell", "date")) |>      # weather only for May-Dec of 2019 and 2023
  left_join(calendar, by = "date") |>
  select(code, date, entries, rain_mm, gust_kmh, day_off, long_weekend)
fwrite(panel, file.path(paths$data, "station_day.csv.gz"))
cat("Saved data/station_day.csv.gz:", format(nrow(panel), big.mark = ","), "station-days,",
    n_distinct(panel$code), "stations\n")
