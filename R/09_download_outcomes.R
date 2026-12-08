# Download and build the outcomes of the spec v4 follow-up questions (analysis_plan.md, spec v4):
# gasoline and diesel sales by county and month, casualty road crashes by county and day, and home
# sales with their prices.
#
# Sources:
#   Energy Administration, monthly gasoline and diesel sold at filling stations by county, in
#     kilolitres (data.gov.tw #8849; one CSV per month from January 2015, in one zip).
#   National Police Agency, casualty road crashes (A1 and A2), one row per party
#     (data.gov.tw #158862 for 2018, #158863 for 2019, #167905 for 2023).
#   Ministry of the Interior, actual-price registration of real-estate sales, quarterly files of all
#     counties (plvr.land.moi.gov.tw).
# Output:
#   data/fuel/county_month_fuel.csv        county, year, month, gasoline_kl, diesel_kl
#   data/crashes/county_day_crashes.csv.gz  county, date, crashes, scooter crashes
#   data/housing/sales.csv.gz              dwelling sales, January 2022 to December 2024 (for a figure)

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

# 3. Home sales (actual-price registration) ------------------------------------------------------------
# Quarterly files of registrations, all counties; the file letter gives the county. Sales are registered
# up to a year or more after the contract, so each contract year gets the same window: registrations
# from its first quarter to the second quarter of the next year (for 2022: 111S1 to 112S2). Since the
# methodologist review of spec v4, house prices are a descriptive figure for 2022-2024 (all months). Kept: sales of dwellings (a building in the deal; apartment, building with lift, townhouse or
# studio; a use that is residential or not stated, since older files often record "見其他登記事項"
# instead of the use, but not commercial, office or industrial; at least one year old, so that first
# transfers of pre-sale units are left out), without notes that mark a special price (sales
# between relatives or employees, debt settlements, urgent sales, defects, auctions or public tenders).
house_dir <- file.path(paths$data, "housing")
dir.create(house_dir, recursive = TRUE, showWarnings = FALSE)
letters_zh <- c(a = "臺北市", b = "臺中市", c = "基隆市", d = "臺南市", e = "高雄市", f = "新北市", g = "宜蘭縣",
                h = "桃園市", i = "嘉義市", j = "新竹縣", k = "苗栗縣", m = "南投縣", n = "彰化縣", o = "新竹市",
                p = "雲林縣", q = "嘉義縣", t = "屏東縣", u = "花蓮縣", v = "臺東縣", w = "金門縣", x = "澎湖縣", z = "連江縣")
house_cols <- c("鄉鎮市區", "交易標的", "交易年月日", "建物型態", "主要用途", "建築完成年月", "建物移轉總面積平方公尺",
                "移轉層次", "總樓層數", "建物現況格局-房", "總價元", "單價元平方公尺", "備註", "編號")
special <- "親友|特殊關係|員工|債權|債務|急買|急賣|瑕疵|凶宅|法拍|拍賣|政府機關|標售|標讓"
house_file <- file.path(house_dir, "sales.csv.gz")
if (!file.exists(house_file)) {
  seasons <- c(paste0(rep(111:113, each = 4), "S", 1:4), "114S1", "114S2")
  sales <- map_dfr(seasons, \(s) {
    zf <- download_logged(paste0("https://plvr.land.moi.gov.tw//DownloadSeason?season=", s, "&type=zip&fileName=lvr_landcsv.zip"),
                          file.path(paths$raw, "housing", paste0("lvr_", s, ".zip")),
                          paste("Ministry of the Interior actual-price registration, sales, all counties, season", s))
    Sys.sleep(2)
    read_zip_csvs(zf, "^[a-z]_lvr_land_a[.]csv$") |>
      imap_dfr(\(txt, name) {
        x <- fread(text = txt, colClasses = "character", encoding = "UTF-8", skip = 0)[-1]   # row 2 is the English header
        x <- x[, intersect(house_cols, names(x)), with = FALSE]
        x[, county_zh := letters_zh[[substr(name, 1, 1)]]]
        x[, season := s]
        x
      })
  })
  setDT(sales)
  sales <- unique(sales, by = "編號")
  sales[, roc := as.integer(substr(交易年月日, 1, nchar(交易年月日) - 4))]
  sales[, date := as.Date(sprintf("%d-%s-%s", roc + 1911L, substr(交易年月日, nchar(交易年月日) - 3, nchar(交易年月日) - 2),
                                  substr(交易年月日, nchar(交易年月日) - 1, nchar(交易年月日))), optional = TRUE)]
  built <- as.integer(substr(sales$建築完成年月, 1, nchar(sales$建築完成年月) - 4)) + 1911L
  sales[, in_window := season %in% c(paste0(roc, "S", 1:4), paste0(roc + 1L, "S", 1:2))]
  out <- sales[in_window & grepl("建物", 交易標的) & grepl("^(公寓|華廈|住宅大樓|透天厝|套房)", 建物型態) & (grepl("住", 主要用途) | !grepl("商|辦公|工|廠|農|倉|停車", 主要用途)) &
                 !grepl(special, 備註) & !is.na(date) & year(date) %in% 2022:2024,
               .(county_zh, township = str_replace_all(鄉鎮市區, "台", "臺"), date, type = sub("[(（].*", "", 建物型態),
                 age = year(date) - built[.I], area_m2 = as.numeric(建物移轉總面積平方公尺), floor = 移轉層次, floors = 總樓層數,
                 rooms = as.integer(`建物現況格局-房`), price = as.numeric(總價元), price_m2 = as.numeric(單價元平方公尺))]
  out <- out[price_m2 > 0 & area_m2 > 0 & (is.na(age) | age >= 1)]
  fwrite(out, house_file)
}
hs <- read_csv(house_file, show_col_types = FALSE)
cat("Home sales kept:", format(nrow(hs), big.mark = ","), "|", paste(names(table(year(hs$date))), table(year(hs$date)), sep = ": ", collapse = "; "), "\n")
