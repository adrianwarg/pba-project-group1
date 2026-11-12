# Shared setup: packages, folders, colors, plot theme and small helpers.
# Every other script starts with source("R/00_setup.R").
# Run all scripts from the project root (the folder that holds this repo's .Rproj file).

suppressPackageStartupMessages({
  library(tidyverse)
  library(data.table)
  library(jsonlite)
  library(fixest)
})
invisible(Sys.setlocale("LC_TIME", "C"))           # English month names in plots
options(timeout = max(3600, getOption("timeout")))  # big downloads outlast the 60-second default

paths <- list(raw = "data-raw", data = "data", fig = "output/figures", tab = "output/tables")
for (p in paths) dir.create(p, recursive = TRUE, showWarnings = FALSE)

# Log points -> % change
pct <- function(b) 100 * (exp(b) - 1)

# Download helper ---------------------------------------------------------------------
# Downloads a file once (skips it if it is already on disk) and records it in
# data/manifest_downloads.csv: where it came from, when, its size and its MD5 checksum.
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

# TPASS rollout by county, with sources (built by hand: see data/tpass_dates.csv) ------
tpass <- read_csv(file.path(paths$data, "tpass_dates.csv"), show_col_types = FALSE) |>
  mutate(tra_start = as.Date(tra_start))

regions <- list(North   = c("Keelung City", "Taipei City", "New Taipei City", "Taoyuan City"),
                Central = c("Miaoli County", "Taichung City", "Changhua County", "Nantou County"),
                South   = c("Tainan City", "Kaohsiung City", "Pingtung County"))

# Colors and theme ----------------------------------------------------------------------
# Categorical slots 1-3 of a palette checked for color-blind readers, in a fixed order.
pal <- c("Wave 1" = "#2a78d6", "Wave 2" = "#eb6834", "Later" = "#1baf7a")
ink <- c(primary = "#0b0b0b", secondary = "#52514e", muted = "#898781",
         grid = "#e1e0d9", axis = "#c3c2b7", surface = "#fcfcfb")
blue <- pal[["Wave 1"]]; orange <- pal[["Wave 2"]]; red <- "#e34948"

theme_project <- function(base_size = 10) {
  theme_minimal(base_size = base_size) +
    theme(plot.background = element_rect(fill = ink[["surface"]], colour = NA),
          panel.grid.minor = element_blank(),
          panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = ink[["grid"]], linewidth = 0.3),
          axis.text = element_text(colour = ink[["muted"]]),
          axis.title = element_text(colour = ink[["secondary"]]),
          plot.title = element_text(colour = ink[["primary"]], face = "bold"),
          plot.title.position = "plot",
          plot.subtitle = element_text(colour = ink[["secondary"]]),
          plot.caption = element_text(colour = ink[["muted"]], hjust = 0),
          plot.caption.position = "plot",
          strip.text = element_text(colour = ink[["primary"]], face = "bold", hjust = 0),
          legend.position = "top", legend.justification = "left",
          legend.title = element_blank(), legend.text = element_text(colour = ink[["secondary"]]))
}

save_fig <- function(plot, name, width = 8, height = 4.5) {
  ggsave(file.path(paths$fig, paste0(name, ".png")), plot, width = width, height = height,
         dpi = 200, bg = ink[["surface"]])
}
