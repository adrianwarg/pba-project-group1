# Reproduce everything, from the raw downloads to the figures. Run from the project root:
#   Rscript run_all.R        (or open pba-project-group1.Rproj in RStudio and source this file)
#
# The first run downloads about 200 MB into data-raw/ and streams 3.6 GB of Taipei MRT files
# (each deleted after use); with the slow weather API it takes about an hour. Later runs reuse
# data-raw/ and data/ and take a few minutes. Packages are pinned in renv.lock: run
# renv::restore() once on a new computer.

scripts <- c("R/01_download_tra.R",       # TRA ridership and station list
             "R/02_download_controls.R",  # holidays, distances, weather, county boundaries
             "R/03_download_mrt.R",       # Taipei MRT trips by station pair
             "R/04_build_panel.R",        # station table and station-day panel
             "R/05_analysis.R",           # estimates and the data behind the figures
             "R/06_figures_m3.R",         # Milestone 3 figures, first draft (eight figures)
             "R/07_figures_m3_v2.R")      # Milestone 3 figures, second version (four figures)
for (s in scripts) {
  message("\n=== ", s)
  source(s, local = new.env())
}

# Render the Milestone 3 reports (also possible with the Render button in RStudio)
if (nzchar(Sys.which("quarto"))) {
  system2("quarto", c("render", "milestone3.qmd"))
  system2("quarto", c("render", "milestone3_v2.qmd"))
}
