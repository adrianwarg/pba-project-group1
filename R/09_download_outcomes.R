# Download and build the outcomes of the follow-up questions: gasoline and diesel sales by county and
# month, and casualty road crashes by county and day.
#
# Sources:
#   Energy Administration, monthly gasoline and diesel sold at filling stations by county, in
#     kilolitres (data.gov.tw #8849; one CSV per month from January 2015, in one zip).
#   National Police Agency, casualty road crashes (A1 and A2), one row per party
#     (data.gov.tw #158862 for 2018, #158863 for 2019, #167905 for 2023).
# Output:
#   data/fuel/county_month_fuel.csv        county, year, month, gasoline_kl, diesel_kl
#   data/crashes/county_day_crashes.csv.gz  county, date, crashes, scooter crashes

source("R/00_setup.R")

# Counties named as in data/tpass_dates.csv (county_zh, with 臺)
county_zh_all <- c(tpass$county_zh, "澎湖縣", "金門縣", "連江縣")

# Read every CSV in a zip whose file names may be in Big5 (R's unzip() cannot write them), as text
read_zip_csvs <- function(zf, pattern) {
  lst <- unzip(zf, list = TRUE)
  keep <- which(grepl(pattern, lst$Name, useBytes = TRUE) & lst$Length > 0)
  map(set_names(keep, lst$Name[keep]), \(i) {
    con <- unz(zf, lst$Name[i], open = "rb")
    on.exit(close(con))
    raw <- readBin(con, "raw", n = lst$Length[i])
    txt <- iconv(list(raw), from = "UTF-8", to = "UTF-8")
    if (is.na(txt)) txt <- iconv(list(raw), from = "BIG5", to = "UTF-8")
    sub("^﻿", "", txt)
  })
}

# 1. Gasoline and diesel by county and month ------------------------------------------------------
fuel_dir <- file.path(paths$data, "fuel")
dir.create(fuel_dir, recursive = TRUE, showWarnings = FALSE)
fuel_zip <- download_logged("https://www.moeaea.gov.tw/ECW/populace/opendata/wHandOpenData_File.ashx?set_id=15",
                            file.path(paths$raw, "fuel", "fuel_county_month.zip"),
                            "data.gov.tw #8849: gasoline and diesel sales by county and month (Energy Administration)")
fuel <- read_zip_csvs(fuel_zip, "opendata[0-9]{5}[.]csv$") |>
  imap_dfr(\(txt, name) {
    ym <- regmatches(name, regexpr("[0-9]{5}(?=[.]csv$)", name, perl = TRUE, useBytes = TRUE))
    rows <- read_csv(I(txt), col_names = FALSE, col_types = cols(.default = "c"), skip = 4)
    rows |>
      transmute(county_zh = str_remove_all(X1, "[[:space:]　]") |> str_replace_all("台", "臺"),
                gasoline_kl = parse_number(X3), diesel_kl = parse_number(X4)) |>
      filter(county_zh %in% county_zh_all) |>
      mutate(year = as.integer(substr(ym, 1, 3)) + 1911L, month = as.integer(substr(ym, 4, 5)))
  })
write_csv(fuel |> arrange(county_zh, year, month), file.path(fuel_dir, "county_month_fuel.csv"))
cat("Fuel:", nrow(fuel), "county-months,", min(fuel$year), "to", max(fuel$year), "| months per year:",
    paste(names(table(fuel$year)), table(fuel$year) / n_distinct(fuel$county_zh), sep = ":", collapse = " "), "\n")

# 2. Casualty road crashes by county and day --------------------------------------------------------
# One row per party; a crash is the row for party 1 (當事者順位 = 1). A crash involves a scooter if any
# party's vehicle is a 機車. The county is the police department's (處理單位名稱警局層); crashes handled
# by the freeway police and other special units have no county and are left out.
crash_dir <- file.path(paths$data, "crashes")
dir.create(crash_dir, recursive = TRUE, showWarnings = FALSE)
crash_ids <- c("2018" = 158862, "2019" = 158863, "2023" = 167905)
crash_cols <- c("發生日期", "發生時間", "事故類別名稱", "處理單位名稱警局層", "發生地點", "當事者順位",
                "當事者區分-類別-大類別名稱-車種", "經度", "緯度")
crash_file <- file.path(crash_dir, "county_day_crashes.csv.gz")
if (!file.exists(crash_file)) {
  crashes <- imap_dfr(crash_ids, \(id, yr) {
    url <- fromJSON(paste0("https://data.gov.tw/api/v2/rest/dataset/", id))$result$distribution$resourceDownloadUrl[1]
    zf <- download_logged(url, file.path(paths$raw, "crashes", paste0("crashes_", yr, ".zip")),
                          paste0("data.gov.tw #", id, ": casualty road crashes (A1, A2), ", yr))
    parties <- read_zip_csvs(zf, "[.]csv$") |>
      map(\(txt) fread(text = txt, select = crash_cols, colClasses = "character", encoding = "UTF-8")) |>
      rbindlist()
    setnames(parties, c("date", "time", "class", "unit", "place", "order", "vehicle", "lon", "lat"))
    parties[, crash := paste(date, time, class, unit, place, lon, lat)]
    per_crash <- parties[, .(scooter = any(vehicle == "機車"), first = any(order == "1")), by = .(crash, date, unit, class)]
    message(yr, ": ", nrow(parties), " party rows, ", nrow(per_crash), " crashes, ", sum(per_crash$first), " with a party 1")
    per_crash[first == TRUE]
  })
  crashes[, county_zh := str_replace_all(sub("(政府)?警察局$", "", unit), "台", "臺")]
  cat("Crashes by handling unit outside the counties (left out):\n")
  print(crashes[!county_zh %in% county_zh_all, .N, by = unit][order(-N)])
  crashes[county_zh %in% county_zh_all, .(crashes = .N, scooter_crashes = sum(scooter), a1 = sum(class == "A1")),
          by = .(county_zh, date = as.Date(date, "%Y%m%d"))] |>
    arrange(county_zh, date) |>
    fwrite(crash_file)
}
cr <- read_csv(crash_file, show_col_types = FALSE)
cat("Crashes:", format(sum(cr$crashes), big.mark = ","), "in", n_distinct(cr$county_zh), "counties |",
    paste(names(tapply(cr$crashes, year(cr$date), sum)), tapply(cr$crashes, year(cr$date), sum), sep = ": ", collapse = "; "), "\n")
