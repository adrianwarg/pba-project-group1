# Figures for Milestone 3, version 2 (November 10, 2026): four figures, drawn as in the class code.
#
# Needs: data/ (scripts 01-04; the 2017 and 2018 holiday calendars come from 02_download_controls.R)
#        and the TRA files from before 2019-04-23 in data-raw/tra/ (01_download_tra.R).
#        Packages: tidyverse and dagitty.
# Output: output/figures/m3_v2/ (four PNG files) and output/tables/m3_v2/ (the data behind them).
#
# Two groups of stations:
#   July counties:  the 11 counties where TPASS covered TRA trains from July 1, 2023 ("Wave 1" in the data)
#   later counties: the 8 counties where it came in October 2023 or January 2024 ("Wave 2" and "Later")

source("R/00_setup.R")
library(dagitty)
fig_dir <- file.path(paths$fig, "m3_v2")
tab_dir <- file.path(paths$tab, "m3_v2")
dir.create(fig_dir, showWarnings = FALSE)
dir.create(tab_dir, showWarnings = FALSE)

# 1. Data --------------------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c")) |>
  mutate(group = if_else(cohort == "Wave 1", "July counties", "Later counties"))

# Entries from April 23, 2019 on use today's station codes
new <- read_csv(file.path(paths$data, "tra_daily.csv.gz"),
                col_types = cols(date = "D", code = "c", .default = "i"))

# Entries before April 23, 2019 use other station codes, so we match the stations by name.
# Some stations that opened in 2018 have "站" (station) at the end of the name, and three
# names were shortened.
clean_name <- function(x) {
  x |> str_trim() |> str_replace_all("臺", "台") |> str_remove("站$")
}
renamed <- c("長榮" = "長榮大學", "科工" = "科工館", "林榮新" = "林榮新光")
old <- c("tra_daily_2005-2017.csv", "tra_daily_2018.csv", "tra_daily_20190422.csv") |>
  map(\(f) read_csv(file.path(paths$raw, "tra", f), col_types = cols(.default = "c"))) |>
  bind_rows() |>
  set_names(c("date", "old_code", "name", "entries", "exits")) |>
  mutate(date = ymd(date), entries = as.integer(entries), name = clean_name(name)) |>
  filter(year(date) >= 2015) |>
  mutate(name = coalesce(unname(renamed[name]), name))

old_matched <- old |>
  inner_join(stations |> transmute(code, name = clean_name(name_zh)), by = "name")
share_matched <- sum(old_matched$entries, na.rm = TRUE) / sum(old$entries, na.rm = TRUE)
cat("Share of 2015 to 2019-04-22 entries matched to a station:", round(share_matched, 4), "\n")
old_coded <- old_matched |>
  group_by(date, code) |>
  summarise(entries = sum(entries), .groups = "drop")    # one station (Fengfu) had two old codes

# 2. Figure 1: TRA entries per day, by month, 2015-2026 ------------------------------------------
monthly <- bind_rows(old |> select(date, entries), new |> select(date, entries)) |>
  group_by(date) |>
  summarise(entries = sum(entries, na.rm = TRUE)) |>
  mutate(month = floor_date(date, "month")) |>
  group_by(month) |>
  summarise(entries = mean(entries), days = n()) |>
  filter(days == days_in_month(month))                   # full months only
write_csv(monthly, file.path(tab_dir, "monthly_entries.csv"))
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
ggsave(file.path(fig_dir, "fig1_entries_2015_2026.png"), fig1, width = 8, height = 3.6, dpi = 200,
       bg = "white")

# 3. Figure 2: causal diagram (dagitty, as in PBA 5) ---------------------------------------------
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
# group with itself and the two groups on the same dates adjusts for them one at a time, so the
# local summer pattern (the two together) is still in the comparison. The years 2017-2019 remove it.
print(adjustmentSets(dag, "TPASS on TRA", "TRA entries"))
png(file.path(fig_dir, "fig2_causal_diagram.png"), width = 6, height = 2.6, units = "in", res = 200)
plot(dag)
dev.off()

# 4. Figure 3: the summer gap between the two groups, 2023 and 2017-2019 -----------------------------
# Weeks are counted from July 1 of each year (week 0 is July 1-7): 8 weeks before and 13 weeks
# from July 1, to the end of September. Holiday long weekends are left out because they fall on
# different dates each year.
holidays <- read_csv(file.path(paths$data, "controls", "calendar.csv"), show_col_types = FALSE) |>
  filter(long_weekend) |>
  pull(date)
summers <- bind_rows(old_coded |> filter(year(date) %in% 2017:2018),
                     new |> filter(year(date) %in% c(2019, 2023)) |> select(date, code, entries)) |>
  mutate(year = year(date),
         week = as.integer(date - make_date(year, 7, 1)) %/% 7) |>
  filter(week >= -8, week <= 12) |>
  inner_join(stations |> filter(in_sample) |> select(code, name_en, group, savings), by = "code")

# Keep the stations with counts on at least 95% of these days in all four years
days_per_year <- summers |> distinct(year, date) |> count(year, name = "days")
full_stations <- summers |>
  filter(!is.na(entries)) |>
  count(code, year) |>
  left_join(days_per_year, by = "year") |>
  group_by(code) |>
  summarise(full = n() == 4 & all(n >= 0.95 * days)) |>
  filter(full) |>
  pull(code)
dropped <- stations |> filter(in_sample, !code %in% full_stations)
cat("Stations left out (no counts in all four summers):", paste(dropped$name_en, collapse = ", "), "\n")
summers <- summers |> filter(code %in% full_stations, !date %in% holidays)

weekly_gap <- summers |>
  group_by(year, week, group) |>
  summarise(mean_log = mean(log(entries + 1)), .groups = "drop") |>
  pivot_wider(names_from = group, values_from = mean_log) |>
  mutate(gap = `July counties` - `Later counties`) |>
  group_by(year) |>
  mutate(gap = 100 * (exp(gap - mean(gap[week < 0])) - 1)) |>   # 0 = the 8 weeks before July 1
  ungroup() |>
  mutate(years = if_else(year == 2023, "2023: TPASS in the July counties",
                         "2017–2019: no TPASS"))
write_csv(weekly_gap, file.path(tab_dir, "weekly_gap.csv"))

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
ggsave(file.path(fig_dir, "fig3_summer_gap.png"), fig3, width = 8, height = 4.2, dpi = 200, bg = "white")

# 5. Figure 4: change at each July-county station, by how much the pass saves ------------------------
# For each station: the change in mean log entries from the 8 weeks before July 1 to July 1 to
# September 29, minus the average change at later-county stations in the same year; then 2023 minus
# the average of 2017-2019. Savings (04_build_panel.R): 44 local-train trips a month to the
# regional hub (Taipei, Taichung, Tainan or Kaohsiung) at 2023 fares, minus the pass price.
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
write_csv(station_change, file.path(tab_dir, "station_change.csv"))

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
ggsave(file.path(fig_dir, "fig4_savings.png"), fig4, width = 8, height = 4, dpi = 200, bg = "white")

# 6. Numbers quoted in the text ------------------------------------------------------------------
tibble(item = c("share_matched", "stations_july", "stations_later"),
       value = c(share_matched,
                 sum(stations$group[stations$code %in% full_stations] == "July counties"),
                 sum(stations$group[stations$code %in% full_stations] == "Later counties"))) |>
  write_csv(file.path(tab_dir, "checks.csv"))
station_change |>
  filter(group == "July counties") |>
  mutate(savings_bin = cut(savings, breaks = seq(-500, 4500, 1000))) |>
  group_by(savings_bin) |>
  summarise(stations = n(), mean_change = mean(change)) |>
  print()
cat("Figures saved in", fig_dir, "\n")
