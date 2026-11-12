# Download Taipei MRT trips by date x hour x station pair and keep daily pair totals.
#
# Source: Taipei Rapid Transit Corp., "臺北捷運每日分時各站OD流量統計資料" (data.gov.tw #128506).
#   One CSV per month (about 300 MB): date, hour, entry station, exit station, trips.
# Keeps Apr-Sep of 2019 (no TPASS) and 2023 (TPASS from Jul 1). Each raw file is deleted after it
# is aggregated; the monthly parts stay in data-raw/mrt_months/ (not in git).
# Output: data/mrt/mrt_od_daily.rds (about 14 MB) and data/mrt/mrt_manifest.csv.
# The first run takes 15-40 minutes, depending on the connection.

source("R/00_setup.R")
part_dir <- file.path(paths$raw, "mrt_months")
out_dir <- file.path(paths$data, "mrt")
dir.create(part_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

if (!file.exists(file.path(out_dir, "mrt_od_daily.rds"))) {
  # The resource lists one download URL per month
  listing_url <- paste0("https://data.taipei/api/dataset/63f31c7e-7fc3-418b-bd82-b95158755b4d/",
                        "resource/eb481f58-1238-4cff-8caa-fa7bb20cb4f4/download")
  listing <- fread(listing_url, encoding = "UTF-8")
  setnames(listing, 1:4, c("seq", "year", "month", "url"))
  todo <- listing[year %in% c(2019, 2023) & month %in% 4:9][order(year, month)]
  peak_hours <- c(7L, 8L, 17L, 18L)                     # 07:00-08:59 and 17:00-18:59

  for (i in seq_len(nrow(todo))) {
    ym <- sprintf("%d%02d", todo$year[i], todo$month[i])
    part <- file.path(part_dir, sprintf("mrt_%s.rds", ym))
    if (file.exists(part)) next
    raw <- file.path(tempdir(), sprintf("mrt_od_%s.csv", ym))
    for (attempt in 1:3) {
      ok <- tryCatch({ download.file(todo$url[i], raw, mode = "wb", quiet = TRUE); TRUE },
                     error = \(e) { message("  retry ", attempt, ": ", conditionMessage(e)); FALSE })
      if (ok) break
      Sys.sleep(30 * attempt)
    }
    if (!ok) stop("Download failed for ", ym)
    d <- fread(raw, encoding = "UTF-8", header = TRUE,
               col.names = c("date", "hour", "o", "d", "trips"),
               colClasses = c("character", "integer", "character", "character", "integer"))
    agg <- d[, .(trips = sum(trips), peak = sum(trips[hour %in% peak_hours])), by = .(date, o, d)]
    agg[, date := as.IDate(date)]
    saveRDS(agg, part)
    cat(ym, ":", format(nrow(agg), big.mark = ","), "pair-days\n")
    unlink(raw)
    rm(d, agg); invisible(gc())
  }

  od <- rbindlist(lapply(sort(list.files(part_dir, full.names = TRUE)), readRDS))
  saveRDS(od, file.path(out_dir, "mrt_od_daily.rds"))
  od[, .(days = uniqueN(date), stations = uniqueN(o), pairs = uniqueN(paste(o, d)),
         trips_per_day = round(sum(trips) / uniqueN(date))), by = .(month = format(date, "%Y-%m"))][
    todo[, .(month = sprintf("%d-%02d", year, month), url)], on = "month"][, downloaded := format(Sys.Date())] |>
    fwrite(file.path(out_dir, "mrt_manifest.csv"))
}
print(fread(file.path(out_dir, "mrt_manifest.csv")))
