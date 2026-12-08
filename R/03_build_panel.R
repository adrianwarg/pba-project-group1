# Build the station table and the station-day panel.
#
# Needs: data/tra_daily.csv.gz and data-raw/tra/tra_stations.json (01_download_tra.R),
#        data/controls/ (02_download_controls.R) and data/tpass_dates.csv.
# Output:
#   data/stations.csv        one row per TRA station: county, TPASS start, coordinates,
#                            monthly savings with the pass, and whether it is in the sample
#   data/station_day.csv.gz  sample stations, every day of 2017-2019 and 2022-2024,
#                            with rain, wind and holiday flags (spec v2 weather, and ERA5 for spec v3)

source("R/00_setup.R")

# 1. Stations: code, name, county and TPASS start ---------------------------------------------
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

# 2. Monthly savings at July-county stations ------------------------------------------------------
# What a daily commuter to the regional hub saves with the pass: 22 workdays x 2 trips at 2023
# local-train fares (NT$1.46 per km, at least NT$15; fares rose in June 2025), minus the pass price.
# Hubs: Taipei (North), Taichung (Central), the nearer of Tainan and Kaohsiung (South).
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
                                county == "Taichung City" ~ 699,   # price for Taichung residents
                                TRUE ~ 999),
         fare_2023 = pmax(15, round(1.46 * km_hub)),
         savings = pmax(0, 44 * fare_2023 - pass_price)) |>
  select(-c(km_1000, km_3300, km_4220, km_4400))

# 3. Sample ----------------------------------------------------------------------------------------
# in_sample (spec v1): counts on at least 95% of days from 2019-04-23 (the first day of today's
#   station codes) to 2019-12-31, in 2022 and in 2023, and at least 50 entries a day in 2022.
#   The size rule uses data from before TPASS only.
# balanced (spec v2, analysis_plan.md): in_sample, and counts on at least 95% of the days from
#   May 1 to September 30 in each of 2017, 2018, 2019 and 2023.
daily <- read_csv(file.path(paths$data, "tra_daily.csv.gz"),
                  col_types = cols(date = "D", code = "c", .default = "i")) |>
  as.data.table()
daily[, date := as.IDate(date)]
coverage <- daily[, .(days19 = sum(date >= as.IDate("2019-04-23") & year(date) == 2019),
                      days22 = sum(year(date) == 2022), days23 = sum(year(date) == 2023),
                      mean22 = mean(entries[year(date) == 2022])), by = code]
summer_days <- daily[year(date) %in% c(2017, 2018, 2019, 2023) & month(date) %in% 5:9 & !is.na(entries),
                     .N, by = .(code, yr = year(date))][, .(summers_full = sum(N >= 0.95 * 153)), by = code]
stations <- stations |>
  left_join(as_tibble(coverage), by = "code") |>
  left_join(as_tibble(summer_days), by = "code") |>
  mutate(in_sample = coalesce(days19 >= 0.95 * 253 & days22 >= 0.95 * 365 &
                                days23 >= 0.95 * 365 & mean22 >= 50, FALSE),
         balanced = in_sample & coalesce(summers_full == 4, FALSE)) |>
  select(code, name_en, name_zh, county, county_zh, region, cohort, tra_start, lat, lon,
         km_hub, fare_2023, pass_price, savings, mean_entries_2022 = mean22, in_sample, balanced)
write_excel_csv(stations, file.path(paths$data, "stations.csv"))
cat("Ridership codes with no station match:",
    paste(setdiff(unique(daily$code), stations$code), collapse = " "), "\n")
print(stations |> count(cohort, in_sample, balanced))

# 4. Station-day panel with controls ------------------------------------------------------------------
calendar <- read_csv(file.path(paths$data, "controls", "calendar.csv"), show_col_types = FALSE) |>
  transmute(date = as.IDate(date), day_off, long_weekend)
station_cell <- read_csv(file.path(paths$data, "controls", "station_weather_cell.csv"),
                         col_types = cols(code = "c", .default = "d")) |>
  select(code, cell)
weather <- read_csv(file.path(paths$data, "controls", "weather_daily.csv"),
                    col_types = cols(date = "D", .default = "d")) |>
  mutate(date = as.IDate(date))
# ERA5 weather for spec v3 (rain, gusts and maximum temperature), keyed by the cell's coordinates
station_cell_xy <- read_csv(file.path(paths$data, "controls", "station_weather_cell.csv"),
                            col_types = cols(code = "c", .default = "d")) |>
  transmute(code, cell_lat = round(cell_lat, 1), cell_lon = round(cell_lon, 1))
era5 <- read_csv(file.path(paths$data, "controls", "weather_daily_era5.csv"),
                 col_types = cols(date = "D", .default = "d")) |>
  transmute(cell_lat = round(cell_lat, 1), cell_lon = round(cell_lon, 1), date = as.IDate(date),
            rain_era5 = rain_mm, gust_era5 = gust_kmh, tmax_era5 = tmax_c)

panel <- daily[year(date) %in% c(2017:2019, 2022:2024)] |>
  as_tibble() |>
  inner_join(stations |> filter(in_sample) |> select(code), by = "code") |>
  left_join(station_cell, by = "code") |>
  left_join(weather, by = c("cell", "date")) |>      # weather only for May-Dec of 2017-2019 and 2023
  left_join(station_cell_xy, by = "code") |>
  left_join(era5, by = c("cell_lat", "cell_lon", "date")) |>
  left_join(calendar, by = "date") |>
  select(code, date, entries, rain_mm, gust_kmh, rain_era5, gust_era5, tmax_era5, day_off, long_weekend)
fwrite(panel, file.path(paths$data, "station_day.csv.gz"))
cat("Saved data/station_day.csv.gz:", format(nrow(panel), big.mark = ","), "station-days,",
    n_distinct(panel$code), "stations\n")
