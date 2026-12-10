# The data behind the two descriptive figures: TRA entries by month, and the weekly summer gap between
# the July counties and the later counties. R/12_figures.R draws them.
#
# Needs: data/tra_daily.csv.gz (01_download_tra.R), data/stations.csv and data/station_day.csv.gz
#        (03_build_panel.R).
# Output: output/tables/monthly_entries.csv and weekly_gap.csv.

source("R/00_setup.R")

stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c")) |>
  mutate(group = if_else(cohort == "Wave 1", "July counties", "Later counties"))

# 1. TRA entries per day, by month, 2015-2026 (all stations, full months only) --------------------------
monthly <- read_csv(file.path(paths$data, "tra_daily.csv.gz"),
                    col_types = cols(date = "D", code = "c", .default = "i")) |>
  group_by(date) |>
  summarise(entries = sum(entries, na.rm = TRUE)) |>
  mutate(month = floor_date(date, "month")) |>
  group_by(month) |>
  summarise(entries = mean(entries), days = n()) |>
  filter(days == days_in_month(month))
write_csv(monthly, file.path(paths$tab, "monthly_entries.csv"))

# 2. The summer gap between the two groups, 2023 and 2017-2019 -------------------------------------------
# Weeks are counted from July 1 of each year (week 0 is July 1-7): 8 weeks before July 1 and 13
# weeks from July 1, to the end of September. Holiday long weekends are left out because they fall
# on different dates each year. Each year's gap is set to 0 for the 8 weeks before July 1.
summers <- read_csv(file.path(paths$data, "station_day.csv.gz"),
                    col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                     long_weekend = "l", .default = "d")) |>
  filter(year(date) %in% c(2017, 2018, 2019, 2023), !is.na(entries)) |>
  mutate(year = year(date),
         week = as.integer(date - make_date(year, 7, 1)) %/% 7) |>
  filter(week >= -8, week <= 12, !long_weekend) |>
  inner_join(stations |> filter(balanced) |> select(code, group), by = "code")

weekly_gap <- summers |>
  group_by(year, week, group) |>
  summarise(mean_log = mean(log(entries + 1)), .groups = "drop") |>
  pivot_wider(names_from = group, values_from = mean_log) |>
  mutate(gap = `July counties` - `Later counties`) |>
  group_by(year) |>
  mutate(gap = 100 * (exp(gap - mean(gap[week < 0])) - 1)) |>
  ungroup() |>
  mutate(years = if_else(year == 2023, "2023: TPASS in the July counties", "2017–2019: no TPASS"))
write_csv(weekly_gap, file.path(paths$tab, "weekly_gap.csv"))
