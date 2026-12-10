# The event-study pre-test (check 13) in the summers without TPASS.
#
# In 2023 the joint test that the three two-week bins before July 1 are zero rejects (p = 0.033).
# The same event study and test are run with each of 2017, 2018 and 2019 as the TPASS year against
# the other two years without TPASS, as in the placebo years of check 16, to see whether such
# rejections also happen without TPASS. Bins, weights, weather, fixed effects and clustering are those
# of section 5 of 04_analysis.R.
#
# Needs: data/station_day.csv.gz and data/stations.csv (03_build_panel.R), output/tables/results.csv (04).
# Output: output/tables/event_study_pretest_placebo.csv
# Takes about a minute.

source("R/00_setup.R")
suppressPackageStartupMessages(library(fixest))
base_years <- c(2017, 2018, 2019)

stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                long_weekend = "l", .default = "d")) |>
  filter(!is.na(entries)) |>
  mutate(date = as.IDate(date), year = year(date), y = log(entries + 1),
         rain_bin = rain_bins(rain_era5), gust_bin = gust_bins(gust_era5)) |>
  inner_join(stations |> select(code, county, cohort, balanced), by = "code") |>
  mutate(july = cohort == "Wave 1")
weights <- ps |>
  filter(year %in% base_years, month(date) %in% 5:6) |>
  group_by(code) |>
  summarise(w = mean(entries))
bal <- ps |> left_join(weights, by = "code") |> filter(balanced)

pre_test <- function(years, tpass_year) {
  d <- bal |>
    filter(year %in% years, !long_weekend) |>
    mutate(ew = as.integer(date - as.IDate(paste0(year, "-07-01"))) %/% 7) |>
    filter(ew >= -8, ew <= 12) |>
    mutate(bin = pmin(2L * (ew %/% 2L), 10L), tr = as.integer(july), tr23 = tr * (year == tpass_year))
  fit <- feols(y ~ i(bin, tr, ref = -8) + i(bin, tr23, ref = -8) + rain_bin + gust_bin | code^year + date,
               data = d, weights = ~w, cluster = ~county)
  keep <- "^bin::-[0-9]+:tr23$"
  wt <- wald(fit, keep = keep, print = FALSE)
  b <- coef(fit)[grep(keep, names(coef(fit)))]
  tibble(tpass_year, against = paste(setdiff(years, tpass_year), collapse = ", "),
         bin = as.integer(str_match(names(b), "bin::(-?\\d+):tr23")[, 2]), pct = pct(b),
         wald_F = wt$stat, p = wt$p, counties = n_distinct(d$county))
}

# The 2023 test must match 04_analysis.R before the placebo years are run
real <- pre_test(c(base_years, 2023), 2023)
p_04 <- read_csv(file.path(paths$tab, "results.csv"), show_col_types = FALSE) |>
  filter(str_starts(spec, "Event study: joint")) |>
  pull(p)
stopifnot(abs(real$p[1] - p_04) < 1e-4)

out <- bind_rows(real, map(base_years, \(ty) pre_test(base_years, ty))) |>
  mutate(bin = paste0("bin_", if_else(bin < 0, paste0("m", abs(bin)), as.character(bin)), "_pct")) |>
  pivot_wider(names_from = bin, values_from = pct) |>
  mutate(rejects_5pct = p < 0.05)
write_csv(out, file.path(paths$tab, "event_study_pretest_placebo.csv"))
print(out, width = Inf)
cat("Years without TPASS whose pre-test rejects at 5%:", sum(out$rejects_5pct[out$tpass_year != 2023]), "of 3\n")
