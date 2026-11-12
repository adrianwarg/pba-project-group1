# Figures for Milestone 3.
#
# Needs: data/ (scripts 01-04) and output/tables/ (05_analysis.R). Packages: tidyverse, dagitty.
# Output: output/figures/fig01_*.png to fig08_*.png, and the data behind figures 1, 4 and 5 in
#         output/tables/ (monthly_entries.csv, four_averages.csv, weekly_gap.csv).
#
# All figures use the same two group names:
#   July counties:  the 11 counties where TPASS covered TRA trains from Jul 1, 2023 ("Wave 1" in the data)
#   later counties: the 8 counties where it came in Oct 2023 or Jan 2024 ("Wave 2" and "Later")
#
# The charts reuse tools from the course scripts: annotate() for event lines (PBA 7), group means
# with pivot_wider() for a difference-in-differences table (PBA 4 and 7), dagitty (PBA 5) and
# binned summaries (PBA 8).

source("R/00_setup.R")
library(dagitty)

stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                long_weekend = "l", .default = "d")) |>
  mutate(year = year(date), y = log(entries + 1)) |>
  inner_join(stations |> select(code, cohort), by = "code") |>
  filter(cohort %in% c("Wave 1", "Wave 2", "Later")) |>
  mutate(group = if_else(cohort == "Wave 1", "July counties", "Later counties"))
holidays <- ps |> filter(long_weekend) |> distinct(date) |> pull(date)
tab <- \(f) read_csv(file.path(paths$tab, f), show_col_types = FALSE)
results <- tab("results.csv")
res_of <- \(pattern) results |> filter(str_detect(spec, fixed(pattern))) |> slice(1)
main <- res_of("Main: DDD")
fmt <- \(x, d = 1) paste0(if_else(x > 0, "+", ""), formatC(x, format = "f", digits = d), "%")
pct_lab <- \(v) paste0(if_else(v > 0, "+", ""), v, "%")
grp_pal <- c("July counties" = blue, "Later counties" = orange)

# Weeks are counted from Jul 1 in both years. Each axis break shows the date its week starts.
week_breaks <- seq(-8, 12, 4)
week_starts <- as.Date("2023-07-01") + 7 * week_breaks
week_labels <- paste(month.abb[month(week_starts)], mday(week_starts))

# Figure 1. TRA entries by month, 2019-2026 --------------------------------------------------------
daily_all <- read_csv(file.path(paths$data, "tra_daily.csv.gz"),
                      col_types = cols(date = "D", code = "c", .default = "i"))
monthly <- daily_all |>
  group_by(date) |>
  summarise(entries = sum(entries), .groups = "drop") |>
  mutate(month = floor_date(date, "month")) |>
  group_by(month) |>
  summarise(entries = mean(entries), days = n(), .groups = "drop") |>
  filter(days == days_in_month(month))                       # full months only
write_csv(monthly, file.path(paths$tab, "monthly_entries.csv"))
level_2019 <- mean(monthly$entries[year(monthly$month) == 2019])
may_jun <- \(yr) mean(monthly$entries[year(monthly$month) == yr & month(monthly$month) %in% 5:6])
below_2019 <- 100 * (may_jun(2023) / may_jun(2019) - 1)
cat("May-Jun 2023 vs. May-Jun 2019:", fmt(below_2019), "\n")

fig1 <- ggplot(monthly, aes(month, entries / 1000)) +
  annotate("rect", xmin = as.Date("2021-05-19"), xmax = as.Date("2021-07-26"), ymin = -Inf, ymax = Inf,
           fill = ink[["grid"]], alpha = 0.8) +
  annotate("text", x = as.Date("2021-08-20"), y = 120, label = "COVID alert,\nMay to July 2021",
           hjust = 0, size = 3, colour = ink[["secondary"]], lineheight = 0.95) +
  geom_hline(yintercept = level_2019 / 1000, linetype = "dashed", colour = ink[["muted"]], linewidth = 0.4) +
  annotate("text", x = as.Date("2022-01-01"), y = level_2019 / 1000, label = "2019 average (May–Dec)",
           hjust = 0, vjust = -0.6, size = 3, colour = ink[["secondary"]]) +
  geom_vline(xintercept = as.Date("2023-07-01"), colour = ink[["muted"]], linewidth = 0.4) +
  annotate("text", x = as.Date("2023-08-01"), y = 200, label = "TPASS adds TRA\n(July 1, 2023)",
           hjust = 0, size = 3, colour = ink[["secondary"]], lineheight = 0.95) +
  geom_line(colour = blue, linewidth = 0.7) +
  scale_x_date(date_breaks = "1 year", date_labels = "%Y", expand = expansion(mult = c(0.01, 0.02))) +
  scale_y_continuous(limits = c(0, NA), expand = expansion(mult = c(0, 0.08))) +
  labs(title = paste0("Just before TPASS, TRA entries were still ", round(-below_2019), "% below 2019"),
       subtitle = "Average entries per day at all TRA stations, by month (thousands)",
       x = NULL, y = NULL,
       caption = paste0("The ", round(-below_2019), "% compares May and June 2023 with May and June 2019. ",
                        "Data: TRA daily entries per station (data.gov.tw #8792).")) +
  theme_project()
save_fig(fig1, "fig01_ridership", 9, 3.9)

# Figure 2. Map of the two groups ------------------------------------------------------------------
map_lab <- c("July counties: Jul 1, 2023", "Later counties: Oct 2023 or Jan 2024", "No TRA line")
poly <- read_csv(file.path(paths$data, "county_polygons.csv.gz"), show_col_types = FALSE) |>
  left_join(tpass |> select(county_zh, cohort_2023), by = "county_zh") |>
  mutate(fill = case_when(cohort_2023 == "Wave 1" ~ map_lab[1],
                          cohort_2023 %in% c("Wave 2", "Later") ~ map_lab[2],
                          TRUE ~ map_lab[3]),
         fill = factor(fill, map_lab))
map_pal <- setNames(c(blue, orange, ink[["grid"]]), map_lab)
st_map <- stations |> filter(in_sample, !is.na(lat))
fig2 <- ggplot() +
  geom_polygon(data = poly, aes(lon, lat, group = interaction(county_zh, piece), subgroup = ring, fill = fill),
               colour = ink[["surface"]], linewidth = 0.25, alpha = 0.55) +
  geom_point(data = st_map, aes(lon, lat, size = mean_entries_2019), shape = 21,
             fill = ink[["primary"]], colour = ink[["surface"]], stroke = 0.25, alpha = 0.8) +
  scale_fill_manual(values = map_pal, breaks = map_lab[1:2]) +   # Penghu (no TRA) is cropped out
  scale_size_area(max_size = 4, breaks = c(1000, 10000, 50000), labels = c("1,000", "10,000", "50,000"),
                  name = "Entries per day, 2019") +
  coord_quickmap(xlim = c(119.95, 122.05), ylim = c(21.88, 25.32)) +
  guides(fill = guide_legend(title = "TPASS covers TRA trains from", ncol = 1, order = 1,
                             override.aes = list(alpha = 0.55)),
         size = guide_legend(ncol = 1, order = 2)) +
  labs(title = "Where TPASS covered TRA trains first",
       subtitle = paste0("Dots: the ", nrow(st_map), " stations we compare\n(", sum(st_map$cohort == "Wave 1"),
                         " in July counties, ", sum(st_map$cohort != "Wave 1"), " in later counties)"),
       x = NULL, y = NULL,
       caption = paste0("Start dates: data/tpass_dates.csv (news reports and the\n",
                        "official evaluation). Boundaries: Ministry of the Interior.")) +
  theme_project() +
  theme(axis.text = element_blank(), panel.grid.major.y = element_blank(),
        legend.position = "right", legend.justification = "top",
        legend.title = element_text(colour = ink[["secondary"]], size = 9))
save_fig(fig2, "fig02_map", 5.2, 4.6)

# Figure 3. Causal diagram -------------------------------------------------------------------------
g <- dagitty('dag {
  Place   [pos="2,2.1"]
  Time    [pos="2,-0.1"]
  TPASS   [exposure, pos="0,1"]
  Entries [outcome, pos="4,1"]
  Pattern [pos="6.6,1"]
  Place -> TPASS
  Place -> Entries
  Place -> Pattern
  Time -> TPASS
  Time -> Entries
  Time -> Pattern
  TPASS -> Entries
  Pattern -> Entries
}')
# dagitty says that adjusting for Place and Time closes every back-door path. Station and date
# fixed effects adjust for them only additively, so each area's own summer pattern (a mix of place
# and time) stays in the difference-in-differences. Subtracting 2019 removes it.
print(adjustmentSets(g, "TPASS", "Entries"))
dag_text <- tribble(
  ~name,     ~title,                                    ~note,
  "Place",   "Place: which counties\ngot TPASS first",   "removed by comparing\neach station with itself",
  "Time",    "Time: summer, holidays,\nCOVID recovery",  "removed by comparing with later\ncounties on the same dates",
  "Pattern", "Each area's own\nsummer pattern",          "removed by subtracting the\nsame comparison in 2019",
  "TPASS",   "TPASS covers TRA",                         NA,
  "Entries", "TRA entries",                              NA)
n_lines <- \(s) if_else(is.na(s), 0L, str_count(coalesce(s, ""), "\n") + 1L)
n_chars <- \(s) map_int(str_split(coalesce(s, ""), "\n"), \(v) max(nchar(v)))
# Box sizes in axis units, for a 10 x 5.6 inch figure with the limits set in coord_cartesian() below
nodes <- tibble(name = names(coordinates(g)$x), x = coordinates(g)$x, y = coordinates(g)$y) |>
  left_join(dag_text, by = "name") |>
  mutate(key = name %in% c("TPASS", "Entries"),
         title_h = n_lines(title) * if_else(key, 0.125, 0.111),
         note_h = n_lines(note) * 0.097,
         hw = pmax(n_chars(title) * if_else(key, 0.074, 0.061), n_chars(note) * 0.054) / 2 + 0.12,
         hh = (title_h + note_h + if_else(key, 0, 0.04)) / 2 + 0.08,
         title_y = y + (title_h + note_h + if_else(key, 0, 0.04)) / 2 - title_h / 2,
         note_y = y - (title_h + note_h + 0.04) / 2 + note_h / 2)
box_exit <- \(ux, uy, hw, hh) pmin(if_else(abs(ux) > 1e-9, hw / abs(ux), Inf), if_else(abs(uy) > 1e-9, hh / abs(uy), Inf))
ed <- as_tibble(edges(g)) |>
  left_join(nodes |> select(v = name, x0 = x, y0 = y, hw0 = hw, hh0 = hh), by = "v") |>
  left_join(nodes |> select(w = name, x1 = x, y1 = y, hw1 = hw, hh1 = hh), by = "w") |>
  mutate(len = sqrt((x1 - x0)^2 + (y1 - y0)^2), ux = (x1 - x0) / len, uy = (y1 - y0) / len,
         t0 = box_exit(ux, uy, hw0, hh0) + 0.04, t1 = box_exit(ux, uy, hw1, hh1) + 0.06,
         xs = x0 + ux * t0, ys = y0 + uy * t0, xe = x1 - ux * t1, ye = y1 - uy * t1,
         main = v == "TPASS" & w == "Entries")
fig3 <- ggplot() +
  geom_segment(data = filter(ed, !main), aes(x = xs, y = ys, xend = xe, yend = ye),
               colour = ink[["axis"]], linewidth = 0.5, arrow = arrow(length = unit(2.2, "mm"), type = "closed")) +
  geom_segment(data = filter(ed, main), aes(x = xs, y = ys, xend = xe, yend = ye),
               colour = blue, linewidth = 1.1, arrow = arrow(length = unit(3, "mm"), type = "closed")) +
  annotate("text", x = 2, y = 1.12, label = "the effect we want", colour = ink[["secondary"]], size = 3.1) +
  geom_rect(data = nodes, aes(xmin = x - hw, xmax = x + hw, ymin = y - hh, ymax = y + hh, fill = key, colour = key),
            linewidth = 0.35) +
  geom_text(data = nodes, aes(x, title_y, label = title, colour = I(if_else(key, "white", ink[["primary"]])),
                              fontface = if_else(key, "bold", "plain"), size = I(if_else(key, 3.6, 3.3))),
            lineheight = 1) +
  geom_text(data = filter(nodes, !is.na(note)), aes(x, note_y, label = note), size = 2.9, fontface = "italic",
            colour = ink[["secondary"]], lineheight = 1) +
  scale_fill_manual(values = c(`TRUE` = blue, `FALSE` = ink[["surface"]]), guide = "none") +
  scale_colour_manual(values = c(`TRUE` = blue, `FALSE` = ink[["axis"]]), guide = "none") +
  coord_cartesian(xlim = c(-1.1, 7.8), ylim = c(-0.75, 2.75), expand = FALSE) +
  labs(title = "What else could change TRA entries when TPASS starts",
       subtitle = "Arrows point from a cause to what it affects. The gray text in each box says how our design removes it.",
       x = NULL, y = NULL) +
  theme_project() +
  theme(axis.text = element_blank(), panel.grid.major.y = element_blank())
save_fig(fig3, "fig03_causal_diagram", 10, 5.6)

# Figure 4. The four averages behind the triple difference -----------------------------------------
# Same sample as the regressions in 05_analysis.R (May-Sep, holidays included). A few stations miss
# one day, so the gaps differ from rows 3 and 4 of ladder.csv by less than 0.1 percentage point.
four <- ps |>
  filter(year %in% c(2019, 2023), month(date) %in% 5:9) |>
  mutate(period = if_else(month(date) >= 7, "after", "before")) |>
  group_by(year, group, period) |>
  summarise(m = mean(y), .groups = "drop") |>
  pivot_wider(names_from = period, values_from = m) |>
  mutate(change = after - before)
# The gap is the difference between the two bars, in percentage points, so readers can check it
# by subtracting the labels.
four <- four |> mutate(change_pct = pct(change))
gaps <- four |>
  select(year, group, change_pct) |>
  pivot_wider(names_from = group, values_from = change_pct) |>
  mutate(gap_pts = `July counties` - `Later counties`)
ddd_pts <- gaps$gap_pts[gaps$year == 2023] - gaps$gap_pts[gaps$year == 2019]
four <- four |> left_join(gaps |> select(year, gap_pts), by = "year") |> mutate(ddd_pts = ddd_pts)
write_csv(four, file.path(paths$tab, "four_averages.csv"))
lad_check <- tab("ladder.csv")
cat("Gaps 2023 and 2019 (points):", round(gaps$gap_pts[gaps$year == 2023], 2), round(gaps$gap_pts[gaps$year == 2019], 2),
    "| ladder rows 3 and 4 (%):", round(lad_check$pct[3], 2), round(lad_check$pct[4], 2), "\n")

pts <- \(x) paste0(if_else(x > 0, "+", ""), formatC(x, format = "f", digits = 1), " points")
panel_of <- \(yr) if_else(yr == 2023, "2023, TPASS in July counties from Jul 1", "2019, no TPASS")
f4 <- four |>
  mutate(panel = paste0(panel_of(year), ": gap ", pts(gap_pts)), group = factor(group, names(grp_pal)))
fig4 <- ggplot(f4, aes(group, change_pct, fill = group)) +
  geom_col(width = 0.55) +
  geom_hline(yintercept = 0, colour = ink[["axis"]], linewidth = 0.3) +
  geom_text(aes(label = fmt(change_pct), vjust = if_else(change_pct < 0, 1.5, -0.6)), size = 3.3,
            colour = ink[["primary"]]) +
  facet_wrap(~panel) +
  scale_fill_manual(values = grp_pal) +
  scale_y_continuous(labels = pct_lab, expand = expansion(mult = c(0.2, 0.2))) +
  labs(title = "The summer gap between the two groups was about the same in 2019 and 2023",
       subtitle = paste0("Change in entries per station from May–June to July–September. ",
                         "The 2023 gap minus the 2019 gap is ", pts(ddd_pts), "."),
       x = NULL, y = NULL,
       caption = paste0("Averages of log daily entries over stations and days. With rain and wind controls, ",
                        "the regression estimate is ", fmt(main$pct), ".")) +
  theme_project() +
  theme(legend.position = "none", axis.text.x = element_text(colour = ink[["primary"]], size = 10))
save_fig(fig4, "fig04_four_averages", 9, 4.4)

# Figure 5. The weekly gap, 2023 and 2019 ----------------------------------------------------------
gap <- ps |>
  filter(year %in% c(2019, 2023), !date %in% holidays) |>
  mutate(week = as.integer(date - make_date(year, 7, 1)) %/% 7) |>
  filter(week >= -8, week <= 12) |>
  group_by(year, week, group) |>
  summarise(m = mean(y), .groups = "drop") |>
  pivot_wider(names_from = group, values_from = m) |>
  mutate(gap = `July counties` - `Later counties`) |>
  group_by(year) |>
  mutate(gap = pct(gap - mean(gap[week < 0]))) |>
  ungroup() |>
  mutate(series = if_else(year == 2023, "2023: TPASS from Jul 1", "2019: no TPASS"))
write_csv(gap, file.path(paths$tab, "weekly_gap.csv"))
series_pal <- c("2023: TPASS from Jul 1" = blue, "2019: no TPASS" = ink[["muted"]])
ends <- gap |> filter(week == max(week))
fig5 <- ggplot(gap, aes(week, gap, colour = series)) +
  geom_hline(yintercept = 0, colour = ink[["axis"]], linewidth = 0.3) +
  geom_vline(xintercept = -0.5, colour = ink[["muted"]], linewidth = 0.3) +
  annotate("text", x = -0.3, y = Inf, label = "TPASS starts", hjust = 0, vjust = 1.5,
           size = 3, colour = ink[["secondary"]]) +
  geom_line(linewidth = 0.7) +
  geom_point(shape = 21, size = 1.9, stroke = 0.7, fill = ink[["surface"]]) +
  geom_text(data = ends, aes(label = series), hjust = -0.1, size = 3.2, colour = ink[["primary"]],
            show.legend = FALSE) +
  scale_colour_manual(values = series_pal) +
  scale_x_continuous(breaks = week_breaks, labels = week_labels, expand = expansion(add = c(0.4, 5.2))) +
  scale_y_continuous(labels = pct_lab) +
  labs(title = "No jump in the gap when TPASS started",
       subtitle = paste0("Entries at July-county stations relative to later-county stations, by week. ",
                         "Both years are set to zero\nfor the 8 weeks before July 1."),
       x = "Week starting", y = NULL,
       caption = paste0("Holiday long weekends are left out because they fall on different dates in 2019 and 2023. ",
                        "Data: TRA (data.gov.tw #8792).")) +
  theme_project() +
  theme(legend.position = "none")
save_fig(fig5, "fig05_weekly_gap", 9, 4.4)

# Figure 6. From a naive comparison to our estimate ------------------------------------------------
# Rows 1-3 of ladder.csv, then row 6: the triple difference with its county bootstrap interval.
lad <- tab("ladder.csv") |>
  filter(step %in% c(1, 2, 3, 6)) |>
  arrange(step) |>
  mutate(row = c("1. Jul–Sep 2023 vs. Jul–Sep 2022",
                 "2. Jul–Sep vs. May–Jun 2023",
                 "3. Minus the same change in later counties",
                 "4. Minus the same comparison in 2019"),
         note = c("includes the COVID recovery",
                  "includes the usual summer change",
                  "difference-in-differences; includes the July counties' own summer pattern",
                  "triple difference: our estimate"),
         ours = step == 6,
         row = fct_rev(factor(row, levels = row)))
fig6 <- ggplot(lad, aes(pct, row)) +
  geom_vline(xintercept = 0, colour = ink[["axis"]], linewidth = 0.3) +
  geom_errorbar(aes(xmin = lo, xmax = hi, colour = ours), orientation = "y", width = 0, linewidth = 0.7) +
  geom_point(aes(fill = ours), shape = 21, size = 2.8, stroke = 0.6, colour = ink[["surface"]]) +
  geom_text(aes(x = pmax(hi, pct) + 1.2, label = paste0(fmt(pct), "  ", note)), hjust = 0, size = 3.1,
            colour = ink[["secondary"]]) +
  scale_colour_manual(values = c(`TRUE` = blue, `FALSE` = ink[["muted"]]), guide = "none") +
  scale_fill_manual(values = c(`TRUE` = blue, `FALSE` = ink[["muted"]]), guide = "none") +
  scale_x_continuous(labels = pct_lab, breaks = seq(-10, 30, 10), expand = expansion(add = c(1, 46))) +
  labs(title = paste0("From a naive comparison (", fmt(lad$pct[1]), ") to our estimate (", fmt(lad$pct[4]), ")"),
       subtitle = paste0("Estimated change in entries at July-county stations, with 95% intervals. ",
                         "Each row removes one more explanation."),
       x = NULL, y = NULL,
       caption = paste0("Rows 1–3: intervals from standard errors clustered by station. Row 4 adds rain and wind ",
                        "controls; its interval is a wild bootstrap by county.")) +
  theme_project() +
  theme(panel.grid.major.y = element_blank(), panel.grid.major.x = element_line(colour = ink[["grid"]], linewidth = 0.3),
        axis.text.y = element_text(colour = ink[["primary"]], hjust = 0, size = 9.5))
save_fig(fig6, "fig06_naive_to_causal", 10.5, 3.8)

# Figure 7. Savings: did stations where the pass saves more gain more? -------------------------------
sdd <- tab("station_dd.csv")
base <- mean(sdd$dd[sdd$cohort != "Wave 1"])
f7 <- sdd |> filter(cohort == "Wave 1") |> mutate(rel = pct(dd - base), quarter = ntile(savings, 4))
bins7 <- f7 |> group_by(quarter) |> summarise(savings = median(savings), rel = median(rel), n = n())
print(bins7)
y_max7 <- 26                                               # y-axis limit; stations beyond it are listed
off_chart <- f7 |> filter(abs(rel) > y_max7) |> arrange(-rel)
fig7 <- ggplot(f7, aes(savings, rel)) +
  geom_hline(yintercept = 0, colour = ink[["axis"]], linewidth = 0.3) +
  geom_point(colour = blue, alpha = 0.35, size = 1.7) +
  geom_point(data = bins7, colour = ink[["primary"]], size = 3) +
  coord_cartesian(ylim = c(-y_max7, y_max7)) +
  scale_x_continuous(labels = scales::comma) +
  scale_y_continuous(labels = pct_lab) +
  labs(title = "Stations where the pass saves more did not gain more entries",
       subtitle = paste0("Each dot is a July-county station: its summer change in entries relative to later-county ",
                         "stations, 2023 minus 2019.\nBlack: the median of each quarter of stations, ",
                         "from the smallest savings to the largest."),
       x = "Monthly savings for a daily commuter (NT$)", y = NULL,
       caption = paste0("Savings: 44 local-train trips a month to Taipei, Taichung or Tainan/Kaohsiung at 2023 fares, ",
                        "minus the pass price.\nNot shown: ",
                        paste0(off_chart$name_en, " (", fmt(off_chart$rel, 0), ")", collapse = ", "),
                        ", all small stations.")) +
  theme_project()
save_fig(fig7, "fig07_savings", 9, 4.6)

# Figure 8. Taipei MRT trips between the four stations that TRA also serves ----------------------------
mg <- tab("mrt_weekly_gap.csv")
mrt <- res_of("MRT corridor, total trips")
fig8 <- ggplot(mg, aes(ew, gap)) +
  geom_ribbon(aes(ymin = lo, ymax = hi), fill = ink[["grid"]], alpha = 0.9) +
  geom_hline(yintercept = 0, colour = ink[["axis"]], linewidth = 0.3) +
  geom_vline(xintercept = -0.5, colour = ink[["muted"]], linewidth = 0.3) +
  annotate("text", x = -0.3, y = Inf, label = "TPASS starts", hjust = 0, vjust = 1.5,
           size = 3, colour = ink[["secondary"]]) +
  annotate("text", x = 6, y = Inf, vjust = 1.5, size = 3.2, colour = ink[["primary"]],
           label = paste0("July–September average: ", fmt(mrt$pct))) +
  geom_line(colour = blue, linewidth = 0.7) +
  geom_point(shape = 21, size = 2, stroke = 0.6, fill = blue, colour = ink[["surface"]]) +
  scale_x_continuous(breaks = week_breaks, labels = week_labels) +
  scale_y_continuous(labels = pct_lab, expand = expansion(mult = c(0.05, 0.15))) +
  labs(title = "Taipei MRT trips along the TRA line did not fall",
       subtitle = paste0("MRT trips among Nangang, Songshan, Taipei Main and Banqiao relative to other MRT trips, ",
                         "2023 minus 2019, by week.\nGray band: the middle 95% of 2,000 random sets of four ",
                         "other busy stations."),
       x = "Week starting", y = NULL,
       caption = "Data: Taipei Metro trips by hour and station pair (data.gov.tw #128506). Holiday long weekends left out.") +
  theme_project()
save_fig(fig8, "fig08_mrt", 9, 4.4)

cat("Figures saved in", paths$fig, "\n")
