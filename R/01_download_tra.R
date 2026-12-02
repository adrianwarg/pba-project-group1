# Download TRA daily entries per station and the TRA station list, and combine the
# ridership files into one table from 2015 on.
#
# Sources (Taiwan Railway Corp., Open Government Data License):
#   data.gov.tw #8792, daily gate entries and exits per station. Three files: 2005 to
#     2019-04-22 (zip), 2019-04-23 to 2025-12-31 (zip), and 2026 so far (JSON).
#   data.gov.tw #33425, station list: codes, names, addresses, coordinates.
# Output: data-raw/tra/ (not in git), data/tra_daily.csv.gz, output/tables/data_checks_tra.csv

source("R/00_setup.R")
raw_dir <- file.path(paths$raw, "tra")
ods <- "https://ods.railway.gov.tw/tra-ods-web/ods/download/dataResource/"
first_year <- 2015

files <- tribble(
  ~dest,                             ~id,                                 ~source,
  "tra_daily_2005_20190422.zip",     "8ae4cabe6924dcdb016927b0dade013a", "data.gov.tw #8792: TRA daily entries per station, 2005 to 2019-04-22",
  "tra_daily_20190423_20251231.zip", "8ae4cac3799a9b6b01799d00fd37014b", "data.gov.tw #8792: TRA daily entries per station, 2019-04-23 to 2025-12-31",
  "tra_daily_2026.json",             "8ae4cabf6973990e0169947ed32454b9", "data.gov.tw #8792: TRA daily entries per station, 2026 so far",
  "tra_stations.json",               "0518b833e8964d53bfea3f7691aea0ee", "data.gov.tw #33425: TRA station list"
)
for (i in seq_len(nrow(files))) {
  download_logged(paste0(ods, files$id[i]), file.path(raw_dir, files$dest[i]), files$source[i])
}

# 1. Unpack the zips -----------------------------------------------------------------------
# The file names inside the zips are in Big5, and R's unzip() can't write them on most systems.
# So each CSV is read from the zip as bytes and saved under an ASCII name with the dates of the
# original name (for example tra_daily_2023.csv).
unpack <- function(zf) {
  lst <- unzip(zf, list = TRUE)
  csv <- which(grepl("[.]csv$", lst$Name, useBytes = TRUE) &
                 !grepl("^(manifest|schema)", lst$Name, useBytes = TRUE))
  for (i in csv) {
    dates <- regmatches(lst$Name[i], regexpr("[0-9-]+[.]csv$", lst$Name[i], useBytes = TRUE))
    dest <- file.path(raw_dir, paste0("tra_daily_", dates))
    if (file.exists(dest)) next
    con <- unz(zf, lst$Name[i], open = "rb")
    writeBin(readBin(con, "raw", n = lst$Length[i]), dest)
    close(con)
  }
}
walk(file.path(raw_dir, files$dest[str_ends(files$dest, "zip")]), unpack)

# 2. Files from 2019-04-23 on: today's station codes -------------------------------------------
# Column names changed over time (2025 uses upper-case names), and 2025-2026 pad the codes.
col_map <- c(trnOpDate = "date", TRN_OP_DATE = "date",
             staCode = "code", STA_CODE = "code",
             gateInComingCnt = "entries", GATE_IN_COMING_CNT = "entries",
             gateOutGoingCnt = "exits", GATE_OUT_GOING_CNT = "exits")

read_tra <- function(path) {
  if (!str_ends(path, "json")) {
    head <- str_remove(names(fread(path, nrows = 0, encoding = "UTF-8")), "^﻿")
    if (!any(c("trnOpDate", "TRN_OP_DATE") %in% head)) return(NULL)     # old code system, see step 3
  }
  d <- if (str_ends(path, "json")) as.data.table(fromJSON(path)) else
    fread(path, colClasses = "character", encoding = "UTF-8")
  setnames(d, str_remove(names(d), "^﻿"))
  setnames(d, names(d), unname(col_map[names(d)]))
  d[, .(date = as.IDate(date, format = "%Y%m%d"),
        code = sprintf("%04d", as.integer(code)),
        entries = as.integer(entries), exits = as.integer(exits))]
}

ride_files <- list.files(raw_dir, pattern = "^tra_daily_.*[.](csv|json)$", full.names = TRUE)
parts <- map(ride_files, read_tra)
new <- rbindlist(parts)

# 3. Files before 2019-04-23: old codes, matched to today's codes by name ------------------------
# These files use ticket codes (TKT_BEG) and station names (STOP_NAME). After writing 台 for 臺 and
# dropping a final 站 (some stations that opened in 2018 have it), only three names differ from the
# station list. Fengfu (豐富) has two old codes, so counts are summed by station and day.
clean_name <- function(x) x |> str_trim() |> str_replace_all("臺", "台") |> str_remove("站$")
renamed <- c("長榮" = "長榮大學", "科工" = "科工館", "林榮新" = "林榮新光")
station_names <- fromJSON(file.path(raw_dir, "tra_stations.json")) |>
  as_tibble() |>
  filter(!stationCode %in% c("1001", "1998", "5999")) |>   # round-island ticket code, rail yard, workshop
  transmute(code = stationCode, name = clean_name(stationName))

old <- c("tra_daily_2005-2017.csv", "tra_daily_2018.csv", "tra_daily_20190422.csv") |>
  map(\(f) read_csv(file.path(raw_dir, f), col_types = cols(.default = "c"))) |>
  bind_rows() |>
  set_names(c("date", "old_code", "name", "entries", "exits")) |>
  mutate(date = ymd(date), entries = as.integer(entries), exits = as.integer(exits),
         name = clean_name(name)) |>
  filter(year(date) >= first_year) |>
  mutate(name = coalesce(unname(renamed[name]), name))
old_matched <- old |> inner_join(station_names, by = "name")
share_matched <- sum(old_matched$entries) / sum(old$entries)
old_daily <- old_matched |>
  group_by(date, code) |>
  summarise(entries = sum(entries), exits = sum(exits), .groups = "drop") |>
  as.data.table()
old_daily[, date := as.IDate(date)]

daily <- rbindlist(list(old_daily, new), use.names = TRUE)
setorder(daily, date, code)

# A few station-days in 2015-2018 have negative counts (as low as -8); treat them as missing
negative <- daily[, sum(entries < 0 | exits < 0, na.rm = TRUE)]
daily[entries < 0, entries := NA]
daily[exits < 0, exits := NA]

# 4. Checks and save -----------------------------------------------------------------------------
checks <- tibble(
  check = c("files combined", "share of 2015-2019 entries matched by name", "rows (station-days)",
            "first date", "last date", "station codes", "duplicate station-days",
            "calendar days with no rows", "negative counts set to missing", "missing counts"),
  value = c(sum(!map_lgl(parts, is.null)) + 3, round(share_matched, 6), nrow(daily),
            format(min(daily$date)), format(max(daily$date)), uniqueN(daily$code),
            daily[, .N, by = .(date, code)][N > 1, .N],
            length(setdiff(seq(min(daily$date), max(daily$date), by = 1), unique(daily$date))),
            negative, daily[, sum(is.na(entries) | is.na(exits))])
)
print(checks)
write_csv(checks, file.path(paths$tab, "data_checks_tra.csv"))

daily <- unique(daily, by = c("date", "code"))
fwrite(daily, file.path(paths$data, "tra_daily.csv.gz"))
cat("Saved data/tra_daily.csv.gz:", format(nrow(daily), big.mark = ","), "station-days\n")
