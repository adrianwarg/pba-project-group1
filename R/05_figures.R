# Figures for the reports, drawn as in the class code.
#
# Needs: data/tra_daily.csv.gz (01_download_tra.R), data/stations.csv and data/station_day.csv.gz
#        (03_build_panel.R), and output/tables/ from 04_analysis.R for figures 5 and 6.
#        Packages: tidyverse and dagitty.
# Output: output/figures/fig1_entries.png to fig6_estimates.png, and the data behind figures 1, 3
#         and 4 in output/tables/ (monthly_entries.csv, weekly_gap.csv, station_change.csv).
# Figures 1-4 are the Milestone 3 figures; 5 and 6 show the regression results.

source("R/00_setup.R")
library(dagitty)

stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c")) |>
  mutate(group = if_else(cohort == "Wave 1", "July counties", "Later counties"))

# 1. Figure 1: TRA entries per day, by month, 2015-2026 ----------------------------------------------
monthly <- read_csv(file.path(paths$data, "tra_daily.csv.gz"),
                    col_types = cols(date = "D", code = "c", .default = "i")) |>
  group_by(date) |>
  summarise(entries = sum(entries, na.rm = TRUE)) |>
  mutate(month = floor_date(date, "month")) |>
  group_by(month) |>
  summarise(entries = mean(entries), days = n()) |>
  filter(days == days_in_month(month))                   # full months only
write_csv(monthly, file.path(paths$tab, "monthly_entries.csv"))
avg_2015_2019 <- mean(monthly$entries[year(monthly$month) %in% 2015:2019])

fig1 <- ggplot(monthly, aes(x = month, y = entries / 1000)) +
  geom_line(color = "steelblue") +
  geom_hline(yintercept = avg_2015_2019 / 1000, linetype = "dashed") +
  annotate("text", x = ymd("2020-03-15"), y = avg_2015_2019 / 1000 + 30,
           label = "2015–2019 average", hjust = 0, size = 5) +
  geom_vline(xintercept = ymd("2023-07-01"), color = "indianred") +
  annotate("text", x = ymd("2023-09-01"), y = 250, label = "TPASS adds\nTRA trains",
           hjust = 0, size = 5, color = "indianred") +
  scale_x_date(date_breaks = "1 year", date_labels = "%Y", expand = expansion(mult = 0.01)) +
  expand_limits(y = 0) +
  labs(x = NULL, y = "Entries per day (thousands)",
       caption = "Data: TRA daily entries per station (data.gov.tw #8792), all stations, full months.") +
  theme_minimal(base_size = 14)
ggsave(file.path(paths$fig, "fig1_entries.png"), fig1, width = 8, height = 3.6, dpi = 200, bg = "white")

# 2. Figure 2: causal diagram (dagitty, as in PBA 5) --------------------------------------------------
dag <- dagitty('dag {
  "TPASS on TRA"              [exposure, pos="0,1"]
  "TRA entries"               [outcome, pos="2,1"]
  County                      [pos="1,0"]
  "Summer and COVID recovery" [pos="1,2"]
  "Local summer pattern"      [pos="3.6,1"]
  County -> "TPASS on TRA"
  County -> "TRA entries"
  County -> "Local summer pattern"
  "Summer and COVID recovery" -> "TPASS on TRA"
  "Summer and COVID recovery" -> "TRA entries"
  "Summer and COVID recovery" -> "Local summer pattern"
  "Local summer pattern" -> "TRA entries"
  "TPASS on TRA" -> "TRA entries"
}')
# dagitty finds that County and "Summer and COVID recovery" close every back door. Comparing each
# group with itself, and the two groups on the same dates, adjusts for them one at a time, so the
# local summer pattern (the two together) is still in the comparison. The years 2017-2019 remove it.
print(adjustmentSets(dag, "TPASS on TRA", "TRA entries"))
png(file.path(paths$fig, "fig2_causal_diagram.png"), width = 6, height = 2.6, units = "in", res = 200)
plot(dag)
dev.off()

# 3. Figure 3: the summer gap between the two groups, 2023 and 2017-2019 --------------------------------
# Weeks are counted from July 1 of each year (week 0 is July 1-7): 8 weeks before July 1 and 13
# weeks from July 1, to the end of September. Holiday long weekends are left out because they fall
# on different dates each year.
summers <- read_csv(file.path(paths$data, "station_day.csv.gz"),
                    col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                     long_weekend = "l", .default = "d")) |>
  filter(year(date) %in% c(2017, 2018, 2019, 2023), !is.na(entries)) |>
  mutate(year = year(date),
         week = as.integer(date - make_date(year, 7, 1)) %/% 7) |>
  filter(week >= -8, week <= 12, !long_weekend) |>
  inner_join(stations |> filter(balanced) |> select(code, name_en, group, savings), by = "code")
cat("Stations left out (no counts in all four summers):",
    paste(stations$name_en[stations$in_sample & !stations$balanced], collapse = ", "), "\n")

weekly_gap <- summers |>
  group_by(year, week, group) |>
  summarise(mean_log = mean(log(entries + 1)), .groups = "drop") |>
  pivot_wider(names_from = group, values_from = mean_log) |>
  mutate(gap = `July counties` - `Later counties`) |>
  group_by(year) |>
  mutate(gap = 100 * (exp(gap - mean(gap[week < 0])) - 1)) |>   # 0 = the 8 weeks before July 1
  ungroup() |>
  mutate(years = if_else(year == 2023, "2023: TPASS in the July counties", "2017–2019: no TPASS"))
write_csv(weekly_gap, file.path(paths$tab, "weekly_gap.csv"))

fig3 <- ggplot(weekly_gap, aes(x = week, y = gap, group = year, color = years)) +
  geom_hline(yintercept = 0) +
  geom_vline(xintercept = -0.5, linetype = "dashed") +
  annotate("text", x = -0.3, y = 7.5, label = "July 1", hjust = 0, size = 5) +
  geom_line() +
  geom_point() +
  scale_color_manual(values = c("2017–2019: no TPASS" = "gray60",
                                "2023: TPASS in the July counties" = "steelblue")) +
  scale_x_continuous(breaks = seq(-8, 12, 2)) +
  labs(x = "Weeks before and after July 1",
       y = "July counties vs. later counties (%)",
       color = NULL,
       caption = paste("Mean log entries per station and week. Each line is set to 0 for the 8 weeks",
                       "before July 1.\nHoliday long weekends are left out.",
                       "Data: TRA (data.gov.tw #8792).")) +
  theme_minimal(base_size = 14) +
  theme(legend.position = "top")
ggsave(file.path(paths$fig, "fig3_summer_gap.png"), fig3, width = 8, height = 4.2, dpi = 200, bg = "white")

# 4. Figure 4: change at each July-county station, by how much the pass saves ---------------------------
# For each station: the change in mean log entries from the 8 weeks before July 1 to July 1 -
# September 29, minus the average change at later-county stations in the same year; then 2023 minus
# the average of 2017-2019. Savings are computed in 03_build_panel.R.
station_change <- summers |>
  mutate(period = if_else(week < 0, "before", "after")) |>
  group_by(code, name_en, group, savings, year, period) |>
  summarise(mean_log = mean(log(entries + 1)), .groups = "drop") |>
  pivot_wider(names_from = period, values_from = mean_log) |>
  mutate(change = after - before) |>
  group_by(year) |>
  mutate(change = change - mean(change[group == "Later counties"])) |>
  group_by(code, name_en, group, savings) |>
  summarise(change = 100 * (exp(change[year == 2023] - mean(change[year != 2023])) - 1),
            .groups = "drop")
write_csv(station_change, file.path(paths$tab, "station_change.csv"))

fig4 <- station_change |>
  filter(group == "July counties") |>
  ggplot(aes(x = savings, y = change)) +
  geom_hline(yintercept = 0, linetype = "dashed") +
  geom_point(color = "steelblue", alpha = 0.5) +
  stat_summary_bin(fun = "mean", color = "indianred1", size = 3, geom = "point", binwidth = 1000) +
  labs(x = "Monthly savings for a daily commuter (NT$)",
       y = "Change in entries (%)",
       caption = paste("Blue: one July-county station. Red: the mean for each NT$1,000 of savings.",
                       "\nSavings: 44 local-train trips a month to the regional hub at 2023 fares,",
                       "minus the pass price.")) +
  theme_minimal(base_size = 14)
ggsave(file.path(paths$fig, "fig4_savings.png"), fig4, width = 8, height = 4, dpi = 200, bg = "white")

station_change |> count(group, name = "stations") |> print()

# 5. Figure 5: event study of the triple difference in two-week bins (spec v3, check 13) ---------------
es <- read_csv(file.path(paths$tab, "event_study_ddd.csv"), show_col_types = FALSE)
fig5 <- ggplot(es, aes(x = bin + if_else(bin == 10, 1.5, 1) - 0.5, y = pct)) +
  geom_hline(yintercept = 0) +
  geom_vline(xintercept = -0.5, linetype = "dashed") +
  geom_errorbar(aes(ymin = lo, ymax = hi), width = 0.3, color = "steelblue") +
  geom_point(color = "steelblue", size = 2) +
  scale_x_continuous(breaks = seq(-8, 12, 2)) +
  labs(x = "Weeks before and after July 1 (two-week bins)",
       y = "Effect, stations weighted by size (%)",
       caption = paste("July counties vs. later counties, 2023 minus 2017-2019, with 95% intervals.",
                       "Weeks -8 and -7 are set to 0.
Stations weighted by their entries in May-June 2017-2019.",
                       "Standard errors clustered by county.")) +
  theme_minimal(base_size = 14)
ggsave(file.path(paths$fig, "fig5_event_study.png"), fig5, width = 8, height = 4.2, dpi = 200, bg = "white")

# 6. Figure 6: main estimate and checks, for both estimates ----------------------------------------------
est <- read_csv(file.path(paths$tab, "results.csv"), show_col_types = FALSE) |>
  filter(part == "H1", !is.na(lo_pct),
         !str_detect(spec, "^Event study|^HonestDiD|^Savings dose|^Placebo|^Fake start|^Main, ")) |>
  mutate(main = str_starts(spec, "Main") & estimand != "Total entries",
         spec = if_else(estimand == "Total entries", "Change in total entries (Poisson)", spec),
         estimand = if_else(estimand == "Total entries", "Weighted by station size", estimand),
         spec = fct_rev(fct_inorder(spec)))
fig6 <- ggplot(est, aes(x = pct, y = spec, color = main)) +
  geom_vline(xintercept = 0) +
  geom_errorbar(aes(xmin = lo_pct, xmax = hi_pct), width = 0.3) +
  geom_point(size = 2) +
  facet_wrap(~estimand) +
  scale_color_manual(values = c(`TRUE` = "indianred", `FALSE` = "steelblue"), guide = "none") +
  labs(x = "Effect of TPASS on TRA entries (%), with 95% interval", y = NULL,
       caption = paste("Red: main estimate. Intervals: wild cluster bootstrap by county, except the Poisson",
                       "row (jackknife by county)\nand the station-means row (randomization inference).")) +
  theme_minimal(base_size = 11)
ggsave(file.path(paths$fig, "fig6_estimates.png"), fig6, width = 9, height = 6.5, dpi = 200, bg = "white")

cat("Figures saved in", paths$fig, "\n")
