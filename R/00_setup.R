# Shared setup. Every script starts with source("R/00_setup.R").
# Run the scripts from the project root, the folder with pba-project-group1.Rproj.

suppressPackageStartupMessages({
  library(tidyverse)
  library(data.table)
  library(jsonlite)
})
invisible(Sys.setlocale("LC_TIME", "C"))            # English month names in plots
options(timeout = max(3600, getOption("timeout")))   # large downloads need more than 60 seconds

paths <- list(raw = "data-raw", data = "data", fig = "output/figures", tab = "output/tables")
for (p in paths) dir.create(p, recursive = TRUE, showWarnings = FALSE)

# Log points to percent change
pct <- function(b) 100 * (exp(b) - 1)

# Weather bins (analysis_plan.md, spec v3 section 2)
rain_bins <- \(mm) cut(mm, c(-Inf, 10, 40, 80, 200, Inf), right = FALSE,
                       labels = c("rain <10", "rain 10-40", "rain 40-80", "rain 80-200", "rain 200+"))
gust_bins <- \(kmh) cut(kmh, c(-Inf, 60, 90, Inf), right = FALSE, labels = c("gust <60", "gust 60-90", "gust 90+"))
tmax_bins <- \(c) cut(c, c(-Inf, 30, 32, 34, Inf), right = FALSE,
                      labels = c("tmax <30", "tmax 30-32", "tmax 32-34", "tmax 34+"))

# Download a file once and record it in data/manifest_downloads.csv
# (source, URL, download date, size and MD5 checksum). Files already on disk are not downloaded again.
manifest_file <- file.path(paths$data, "manifest_downloads.csv")

download_logged <- function(url, dest, source, tries = 3) {
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  fresh <- !file.exists(dest)
  if (fresh) {
    for (i in seq_len(tries)) {
      ok <- tryCatch({ download.file(url, dest, mode = "wb", quiet = TRUE); TRUE },
                     error = function(e) { message("  retry ", i, ": ", conditionMessage(e)); FALSE })
      if (ok) break
      Sys.sleep(20 * i)
    }
    if (!ok) stop("Download failed: ", url)
  }
  row <- tibble(file = dest, source = source, url = url,
                downloaded = format(if (fresh) Sys.Date() else as.Date(file.mtime(dest))),
                bytes = file.size(dest), md5 = unname(tools::md5sum(dest)))
  old <- if (file.exists(manifest_file)) read_csv(manifest_file, col_types = cols(.default = "c")) else NULL
  if (!is.null(old)) old <- old |> filter(file != dest)
  bind_rows(old, mutate(row, across(everything(), as.character))) |>
    arrange(file) |>
    write_csv(manifest_file)
  invisible(dest)
}

# TPASS start date for each county, with sources (typed by hand in data/tpass_dates.csv).
# The column cohort_2023 has three values:
#   "Wave 1": TPASS covered TRA from July 1, 2023. In the reports these are the July counties.
#   "Wave 2" (October 2, 2023) and "Later" (January 2024): the later counties.
tpass <- read_csv(file.path(paths$data, "tpass_dates.csv"), show_col_types = FALSE) |>
  mutate(tra_start = as.Date(tra_start))

regions <- list(North   = c("Keelung City", "Taipei City", "New Taipei City", "Taoyuan City"),
                Central = c("Miaoli County", "Taichung City", "Changhua County", "Nantou County"),
                South   = c("Tainan City", "Kaohsiung City", "Pingtung County"))
