# Download the control data: the holiday calendar, the rail distance from each station to the
# regional hubs, the air-quality monitor list, and daily weather near each station and monitor.
#
# Sources:
#   DGPA government office calendar (data.gov.tw #14718): holidays and make-up workdays.
#     2017 is the first year in the dataset.
#   TRA fares (data.gov.tw #6998): the shortest rail distance between stations. The prices in the
#     file are the fares from June 2025 on, so only the distance is used.
#   Ministry of Environment monitor list with county and coordinates (API aqx_p_07).
#   Open-Meteo historical weather API: daily rain and maximum wind gusts at one point per
#     0.1-degree cell with a station (no model named; used in Milestone 4), and rain, gusts and
#     maximum temperature from ERA5 at the station and monitor cells (the main data). Credit: Open-Meteo
#     (Zippenfenig 2024, doi:10.5281/zenodo.7970649), "Generated using Copernicus Climate Change
#     Service information".
# Needs data-raw/tra/tra_stations.json (01_download_tra.R).
# Output: data/controls/ and data/air/monitors.csv
# The fare file (171 MB) is used only when distance_to_hubs.csv is missing, the weather API
# (about 20 minutes per year) only for years missing from weather_daily.csv, and the ERA5 request
# (about an hour) only when weather_daily_era5.csv is missing.

source("R/00_setup.R")
raw_dir <- file.path(paths$raw, "controls")
out_dir <- file.path(paths$data, "controls")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# 1. Holiday calendar --------------------------------------------------------------------------
dgpa <- "https://www.dgpa.gov.tw/FileConversion?filename=dgpa/files/202407/"
cal_files <- c("2017" = "f9efbeb6-af1b-4adf-9034-3c8a95a5a192.csv",
               "2018" = "d645842e-7b26-43e4-9f08-1172c61dde91.csv",
               "2019" = "5f2ff9c5-a235-4819-8c62-f064fc5bffb8.csv",
               "2022" = "cbe02c09-d3ce-4912-ace4-69b7129efa9f.csv",
               "2023" = "dd89fe8c-25f5-4035-a31e-7c14b44a74d7.csv",
               "2024" = "777152e9-fdd1-4a61-876c-2733e7692538.csv")
calendar <- imap_dfr(cal_files, \(f, yr) {
  download_logged(paste0(dgpa, f, "&nfix=&name=", yr, ".csv"),
                  file.path(raw_dir, paste0("calendar_", yr, ".csv")),
                  paste("data.gov.tw #14718: DGPA office calendar", yr)) |>
    read_csv(col_types = cols(.default = "c")) |>
    set_names(c("date", "weekday_zh", "off", "note"))
}) |>
  transmute(date = ymd(date),
            day_off = off == "2",                          # 2 = day off, 0 = workday
            note = replace_na(note, ""),
            makeup_workday = wday(date) %in% c(1, 7) & !day_off,
            named_holiday = day_off & note != "") |>
  mutate(run = consecutive_id(day_off)) |>
  group_by(run) |>
  mutate(long_weekend = day_off & n() >= 3 & any(named_holiday)) |>   # 3 or more days off with a holiday
  ungroup() |>
  select(-run)
write_csv(calendar, file.path(out_dir, "calendar.csv"))
cat("Calendar:", nrow(calendar), "days,", sum(calendar$long_weekend), "long-weekend days\n")

# 2. Rail distance to the regional hubs ----------------------------------------------------------
hubs <- c("1000", "3300", "4220", "4400")   # Taipei, Taichung, Tainan, Kaohsiung
dist_file <- file.path(out_dir, "distance_to_hubs.csv")
if (!file.exists(dist_file)) {
  fares_file <- download_logged(
    "https://ods.railway.gov.tw/tra-ods-web/ods/download/dataResource/b9acae0f5fbf4e689e6aaff2109241b0",
    file.path(raw_dir, "tra_fares.json"), "data.gov.tw #6998: TRA fares and distances (171 MB)")
  fares <- fromJSON(fares_file)
  as_tibble(fares[c("startStaCode", "endStaCode", "mileage")]) |>
    filter(endStaCode %in% hubs) |>
    group_by(code = startStaCode, hub = endStaCode) |>
    summarise(km = min(mileage), .groups = "drop") |>   # each pair is listed both ways round the island
    bind_rows(tibble(code = hubs, hub = hubs, km = 0)) |>
    pivot_wider(names_from = hub, values_from = km, names_prefix = "km_") |>
    write_csv(dist_file)
  rm(fares); invisible(gc())
}

# 3. Daily weather per 0.1-degree cell -------------------------------------------------------------
stations <- fromJSON(file.path(paths$raw, "tra", "tra_stations.json")) |>
  as_tibble() |>
  transmute(code = stationCode,
            lat = suppressWarnings(as.numeric(word(gps, 1))),
            lon = suppressWarnings(as.numeric(word(gps, 2)))) |>
  filter(!is.na(lat)) |>
  mutate(cell_lat = round(lat, 1), cell_lon = round(lon, 1))
cells <- stations |> distinct(cell_lat, cell_lon) |> arrange(cell_lat, cell_lon) |> mutate(cell = row_number())
stations |>
  left_join(cells, by = c("cell_lat", "cell_lon")) |>
  select(code, cell, cell_lat, cell_lon) |>
  write_csv(file.path(out_dir, "station_weather_cell.csv"))

get_weather <- function(cl, start, end) {
  url <- paste0("https://archive-api.open-meteo.com/v1/archive",
                "?latitude=", paste(cl$cell_lat, collapse = ","),
                "&longitude=", paste(cl$cell_lon, collapse = ","),
                "&start_date=", start, "&end_date=", end,
                "&daily=precipitation_sum,wind_gusts_10m_max&timezone=Asia%2FTaipei")
  for (attempt in 1:5) {
    res <- tryCatch(fromJSON(url, simplifyVector = FALSE), error = \(e) e)
    if (!inherits(res, "error")) break
    message("  retrying after: ", conditionMessage(res))
    Sys.sleep(60 * attempt)
  }
  if (inherits(res, "error")) stop(res)
  if (!is.null(res$daily)) res <- list(res)             # a single location comes back as one object
  map2_dfr(res, cl$cell, \(r, id) tibble(
    cell = id,
    date = as.Date(unlist(r$daily$time)),
    rain_mm = map_dbl(r$daily$precipitation_sum, \(v) v %||% NA_real_),
    gust_kmh = map_dbl(r$daily$wind_gusts_10m_max, \(v) v %||% NA_real_)))
}

# May to December of each year in the analysis. Years already in the file are not downloaded again.
weather_file <- file.path(out_dir, "weather_daily.csv")
weather_years <- c(2017, 2018, 2019, 2023)
have <- if (file.exists(weather_file)) read_csv(weather_file, show_col_types = FALSE) else tibble()
todo <- setdiff(weather_years, if (nrow(have) > 0) unique(year(have$date)) else integer())
if (length(todo) > 0) {
  batches <- split(cells, ceiling(seq_len(nrow(cells)) / 10))
  added <- map_dfr(todo, \(y) map_dfr(seq_along(batches), \(i) {
    message("weather ", y, " batch ", i, "/", length(batches))
    Sys.sleep(20)                                       # stay inside the API's free-use limits
    get_weather(batches[[i]], paste0(y, "-05-01"), paste0(y, "-12-31"))
  }))
  write_csv(bind_rows(have, added), weather_file)
}
cat("Weather:", nrow(read_csv(weather_file, show_col_types = FALSE)), "cell-days for", nrow(cells), "cells\n")

# 4. Air-quality monitor list (Ministry of Environment API aqx_p_07; public key from the dataset page) ---
monitors <- download_logged(
  "https://data.moenv.gov.tw/api/v2/aqx_p_07?api_key=af57253c-e838-46da-a1f5-12b43afd75f3&limit=1000&format=JSON",
  file.path(paths$raw, "air", "monitors.json"), "MOENV API aqx_p_07: air quality monitor list") |>
  fromJSON() |>
  as_tibble() |>
  transmute(siteid, sitename, sitetype, county_zh = str_replace_all(county, "台", "臺"),
            lon = as.numeric(twd97lon), lat = as.numeric(twd97lat)) |>
  left_join(tpass |> select(county_zh, county, cohort = cohort_2023), by = "county_zh")
dir.create(file.path(paths$data, "air"), showWarnings = FALSE)
write_csv(monitors, file.path(paths$data, "air", "monitors.csv"))

# 5. ERA5 weather ------------------------------------------------------------------------
# One fixed reanalysis (ERA5, about 25 km; Hersbach et al. 2020) for rain, gusts and daily maximum
# temperature in all four years, at the 0.1-degree cells of the TRA stations and of the monitors.
# weather_daily.csv above (no model named in the request) stays for the Milestone 4 estimate.
# Output: data/controls/weather_daily_era5.csv, one row per cell and day, keyed by cell_lat, cell_lon.
era5_cells <- bind_rows(stations |> select(lat, lon), monitors |> select(lat, lon)) |>
  transmute(cell_lat = round(lat, 1), cell_lon = round(lon, 1)) |>
  distinct() |>
  arrange(cell_lat, cell_lon)

get_era5 <- function(cl, start, end) {
  url <- paste0("https://archive-api.open-meteo.com/v1/archive?models=era5",
                "&latitude=", paste(cl$cell_lat, collapse = ","),
                "&longitude=", paste(cl$cell_lon, collapse = ","),
                "&start_date=", start, "&end_date=", end,
                "&daily=precipitation_sum,wind_gusts_10m_max,temperature_2m_max&timezone=Asia%2FTaipei")
  for (attempt in 1:5) {
    res <- tryCatch(fromJSON(url, simplifyVector = FALSE), error = \(e) e)
    if (!inherits(res, "error")) break
    message("  retrying after: ", conditionMessage(res))
    Sys.sleep(120 * attempt)
  }
  if (inherits(res, "error")) stop(res)
  if (!is.null(res$daily)) res <- list(res)
  value <- \(v) map_dbl(v, \(x) x %||% NA_real_)
  map_dfr(seq_along(res), \(k) tibble(
    cell_lat = cl$cell_lat[k], cell_lon = cl$cell_lon[k],
    date = as.Date(unlist(res[[k]]$daily$time)),
    rain_mm = value(res[[k]]$daily$precipitation_sum),
    gust_kmh = value(res[[k]]$daily$wind_gusts_10m_max),
    tmax_c = value(res[[k]]$daily$temperature_2m_max)))
}

# March to December of each year, in two parts (May-December first; March-April added for the
# fake start, check 17). Each part is saved in data-raw as soon as it is complete and downloaded only once.
# The whole request takes about an hour, so it runs only when weather_daily_era5.csv (in git) is missing.
era5_file <- file.path(out_dir, "weather_daily_era5.csv")
if (!file.exists(era5_file)) {
  era5_parts <- expand_grid(y = weather_years, part = c("may_dec", "mar_apr")) |>
    mutate(file = file.path(raw_dir, paste0("era5_", y, if_else(part == "may_dec", "", "_mar_apr"), ".csv")),
           start = paste0(y, if_else(part == "may_dec", "-05-01", "-03-01")),
           end = paste0(y, if_else(part == "may_dec", "-12-31", "-04-30")),
           label = paste("Open-Meteo ERA5 daily weather,", if_else(part == "may_dec", "May-Dec", "Mar-Apr"), y,
                         "(122 cells, 10 per request)"))
  batches <- split(era5_cells, ceiling(seq_len(nrow(era5_cells)) / 10))
  for (k in seq_len(nrow(era5_parts))) {
    p <- era5_parts[k, ]
    if (!file.exists(p$file)) {
      map_dfr(seq_along(batches), \(i) {
        message("ERA5 ", p$y, " ", p$part, " batch ", i, "/", length(batches))
        Sys.sleep(30)                                     # stay inside the API's free-use limits
        get_era5(batches[[i]], p$start, p$end)
      }) |> write_csv(p$file)
    }
    download_logged("https://archive-api.open-meteo.com/v1/archive?models=era5", p$file, p$label)
  }
  map_dfr(era5_parts$file, \(f) read_csv(f, show_col_types = FALSE)) |>
    arrange(cell_lat, cell_lon, date) |>
    write_csv(era5_file)
}
era5 <- read_csv(era5_file, show_col_types = FALSE)
cat("ERA5 weather:", nrow(era5), "cell-days for", nrow(era5_cells), "cells | missing values:",
    sum(is.na(era5$rain_mm)), "rain,", sum(is.na(era5$gust_kmh)), "gust,", sum(is.na(era5$tmax_c)), "temperature\n")
