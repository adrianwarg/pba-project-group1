# Download TRA (Taiwan Railway) daily entries per station and the TRA station list,
# then combine the ridership files into one table.
#
# Sources (Taiwan Railway Corp., Open Government Data License):
#   - data.gov.tw #8792, "臺鐵每日各站點進出站人數": daily gate entries and exits per station.
#     Three files: 2005 to 2019-04-22 (zip), 2019-04-23 to 2025-12-31 (zip), and 2026 so far (JSON).
#   - data.gov.tw #33425, "臺鐵車站基本資料集": station codes, names, addresses, coordinates.
#
# Output: data-raw/tra/ (raw files, not in git), data/tra_daily.csv.gz (all stations,
#   2019-04-23 onward), output/tables/data_checks_tra.csv.
# Files before 2019-04-23 use another station-code system (TKT_BEG); they are unpacked for the
# planned 1280-pass comparison but not combined here.

source("R/00_setup.R")
raw_dir <- file.path(paths$raw, "tra")
ods <- "https://ods.railway.gov.tw/tra-ods-web/ods/download/dataResource/"

files <- tribble(
  ~dest,                               ~id,                                 ~source,
  "tra_daily_2005_20190422.zip",       "8ae4cabe6924dcdb016927b0dade013a", "data.gov.tw #8792: TRA daily entries per station, 2005 to 2019-04-22",
  "tra_daily_20190423_20251231.zip",   "8ae4cac3799a9b6b01799d00fd37014b", "data.gov.tw #8792: TRA daily entries per station, 2019-04-23 to 2025-12-31",
  "tra_daily_2026.json",               "8ae4cabf6973990e0169947ed32454b9", "data.gov.tw #8792: TRA daily entries per station, 2026 so far",
  "tra_stations.json",                 "0518b833e8964d53bfea3f7691aea0ee", "data.gov.tw #33425: TRA station list"
)
for (i in seq_len(nrow(files))) {
  download_logged(paste0(ods, files$id[i]), file.path(raw_dir, files$dest[i]), files$source[i])
}

# 1. Unpack the zips -------------------------------------------------------------------
# The file names inside these zips are in Big5, which R's unzip() cannot write on most
# systems. So each CSV is read from the zip as raw bytes and saved under an ASCII name
# that keeps the dates from the original name (for example tra_daily_2023.csv).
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

# 2. Combine the files that use today's station codes ------------------------------------
# Column names changed over time (2025 uses upper-snake names), and 2025/2026 pad the codes.
col_map <- c(trnOpDate = "date", TRN_OP_DATE = "date",
             staCode = "code", STA_CODE = "code",
             gateInComingCnt = "entries", GATE_IN_COMING_CNT = "entries",
             gateOutGoingCnt = "exits", GATE_OUT_GOING_CNT = "exits")

read_tra <- function(path) {
  if (!str_ends(path, "json")) {                                        # check the header first
    head <- str_remove(names(fread(path, nrows = 0, encoding = "UTF-8")), "^﻿")
    if (!any(c("trnOpDate", "TRN_OP_DATE") %in% head)) return(NULL)     # old code system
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
daily <- rbindlist(parts)
setorder(daily, date, code)

checks <- tibble(
  check = c("files combined", "rows (station-days)", "first date", "last date", "station codes",
            "duplicate station-days", "calendar days with no rows", "missing counts"),
  value = c(sum(!map_lgl(parts, is.null)), nrow(daily),
            format(min(daily$date)), format(max(daily$date)), uniqueN(daily$code),
            daily[, .N, by = .(date, code)][N > 1, .N],
            length(setdiff(seq(min(daily$date), max(daily$date), by = 1), unique(daily$date))),
            daily[, sum(is.na(entries) | is.na(exits))])
)
print(checks)
write_csv(checks, file.path(paths$tab, "data_checks_tra.csv"))

daily <- unique(daily, by = c("date", "code"))
fwrite(daily, file.path(paths$data, "tra_daily.csv.gz"))
cat("Saved data/tra_daily.csv.gz:", format(nrow(daily), big.mark = ","), "station-days\n")
