# Download the control data: holiday calendar, rail distance to the regional hubs,
# daily weather near each station, and county boundaries for the map.
#
# Sources:
#   - DGPA government office calendar (data.gov.tw #14718): holidays and make-up workdays.
#   - TRA fares (data.gov.tw #6998): the shortest rail distance between stations. Its prices
#     are the post-June-2025 fares, so only the distance is used.
#   - Open-Meteo historical weather API (ECMWF IFS / ERA5 reanalysis), one point per 0.1-degree
#     cell that holds a station: daily rain and maximum wind gusts. Credit: Open-Meteo
#     (Zippenfenig 2023, doi:10.5281/zenodo.7970649), "Generated using Copernicus Climate
#     Change Service information".
#   - County boundaries (Ministry of the Interior, data.gov.tw #7442), as GeoJSON converted
#     by github.com/kiang/taiwan_basecode (2020-08-20 version).
# Needs data-raw/tra/tra_stations.json from 01_download_tra.R.
# Output: data/controls/ and data/county_polygons.csv.gz

source("R/00_setup.R")
raw_dir <- file.path(paths$raw, "controls")
out_dir <- file.path(paths$data, "controls")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# 1. Holiday calendar -------------------------------------------------------------------
dgpa <- "https://www.dgpa.gov.tw/FileConversion?filename=dgpa/files/202407/"
# 2017 and 2018 are the earliest years in the dataset; the Milestone 3 figures use them as extra
# years without TPASS (R/07_figures_m3_v2.R).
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
  mutate(long_weekend = day_off & n() >= 3 & any(named_holiday)) |>   # 3+ days off with a holiday
  ungroup() |>
  select(-run)
write_csv(calendar, file.path(out_dir, "calendar.csv"))
cat("Calendar:", nrow(calendar), "days;", sum(calendar$long_weekend), "long-weekend days\n")

# 2. Rail distance to the regional hubs ---------------------------------------------------
hubs <- c("1000", "3300", "4220", "4400")   # Taipei, Taichung, Tainan, Kaohsiung
fares_file <- download_logged(
  "https://ods.railway.gov.tw/tra-ods-web/ods/download/dataResource/b9acae0f5fbf4e689e6aaff2109241b0",
  file.path(raw_dir, "tra_fares.json"), "data.gov.tw #6998: TRA fares and distances (171 MB)")
fares <- fromJSON(fares_file)
as_tibble(fares[c("startStaCode", "endStaCode", "mileage")]) |>
  filter(endStaCode %in% hubs) |>
  group_by(code = startStaCode, hub = endStaCode) |>
  summarise(km = min(mileage), .groups = "drop") |>    # each pair is listed both ways round the island
  bind_rows(tibble(code = hubs, hub = hubs, km = 0)) |>
  pivot_wider(names_from = hub, values_from = km, names_prefix = "km_") |>
  write_csv(file.path(out_dir, "distance_to_hubs.csv"))
rm(fares); invisible(gc())

# 3. Daily weather per 0.1-degree cell ------------------------------------------------------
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
  if (!is.null(res$daily)) res <- list(res)             # one location returns a single object
  map2_dfr(res, cl$cell, \(r, id) tibble(
    cell = id,
    date = as.Date(unlist(r$daily$time)),
    rain_mm = map_dbl(r$daily$precipitation_sum, \(v) v %||% NA_real_),
    gust_kmh = map_dbl(r$daily$wind_gusts_10m_max, \(v) v %||% NA_real_)))
}

weather_file <- file.path(out_dir, "weather_daily.csv")
if (!file.exists(weather_file)) {                       # slow (about 40 minutes): runs only once
  periods <- list(c("2019-05-01", "2019-12-31"), c("2023-05-01", "2023-12-31"))
  batches <- split(cells, ceiling(seq_len(nrow(cells)) / 10))
  weather <- map_dfr(periods, \(p) map_dfr(seq_along(batches), \(i) {
    message("weather ", p[1], " batch ", i, "/", length(batches))
    Sys.sleep(20)                                       # stay well inside the free-use limits
    get_weather(batches[[i]], p[1], p[2])
  }))
  write_csv(weather, weather_file)
}
cat("Weather:", nrow(read_csv(weather_file, show_col_types = FALSE)), "cell-days for", nrow(cells), "cells\n")

# 4. County boundaries for the map ----------------------------------------------------------
geo_file <- download_logged(
  "https://raw.githubusercontent.com/kiang/taiwan_basecode/master/county/geo/20200820.json",
  file.path(paths$raw, "geo", "taiwan_counties_20200820.json"),
  "Ministry of the Interior county boundaries (data.gov.tw #7442), GeoJSON by github.com/kiang/taiwan_basecode")
geo <- fromJSON(geo_file, simplifyVector = FALSE)
# Each county is a polygon or a set of polygons; each polygon has an outer ring and maybe holes.
# Keep the main island and Penghu (Kinmen and Matsu sit far off the map).
rings <- map_dfr(geo$features, \(f) {
  polys <- if (f$geometry$type == "Polygon") list(f$geometry$coordinates) else f$geometry$coordinates
  imap_dfr(polys, \(poly, p) imap_dfr(poly, \(pts, r) tibble(
    county_zh = f$properties$COUNTYNAME, piece = p, ring = r,
    lon = map_dbl(pts, 1), lat = map_dbl(pts, 2))))
})
rings |>
  group_by(county_zh, piece) |>
  filter(all(lon > 119 & lon < 122.2 & lat > 21.8 & lat < 25.4)) |>   # drop whole off-map islands
  ungroup() |>
  mutate(across(c(lon, lat), \(v) round(v, 4))) |>
  write_csv(file.path(paths$data, "county_polygons.csv.gz"))
cat("County polygons:", n_distinct(rings$county_zh), "counties\n")
