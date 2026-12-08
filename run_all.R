# Run every step, from the downloads to the figures. From the project root:
#   Rscript run_all.R   (or open pba-project-group1.Rproj in RStudio and source this file)
# Packages are pinned in renv.lock; on a new computer run renv::restore() once first.

scripts <- c("R/01_download_tra.R",       # TRA ridership and station list
             "R/02_download_controls.R",  # holidays, distance to the hubs, weather
             "R/03_build_panel.R",        # station table and station-day panel
             "R/04_analysis.R",           # estimates
             "R/05_figures.R",            # figures
             "R/06_significance.R",       # what an effect of this size means
             "R/07_income.R",             # township income; what an income test could detect
             "R/08_air_quality.R",        # air quality; what an air-quality test could detect
             "R/09_download_outcomes.R",  # fuel sales, road crashes and home sales (spec v4)
             "R/10_sdid.R",               # synthetic difference-in-differences on the spring 2023 path
             "R/11_follow_ups.R")         # days off, gasoline, crashes, house-price figure
for (s in scripts) {
  message("\n=== ", s)
  source(s, local = new.env())
}

# Render the documents listed in _quarto.yml
if (nzchar(Sys.which("quarto"))) system2("quarto", "render")
