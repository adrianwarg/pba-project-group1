# Figures for the paper and the slides, drawn as one set from the tables in output/tables/. Numbers
# follow the paper: 1 entries by month, 2 causal diagram, 3 weekly gap, 4 event study, 5 checks,
# 6 what the size means, 7 who gets the money, and 8 the effect in groups of stations (slides only).
# The paper's captions carry the finding, the source and what one mark is, so the figures have no titles.
#
# Needs: output/tables/ from 04 (results.csv, event_study_ddd.csv), 05 (monthly_entries.csv,
#        weekly_gap.csv), 06 (significance.csv), 07 (income_terciles.csv) and 14 (subgroups.csv);
#        data/stations.csv (03).
#        Packages: tidyverse and dagitty.
# Output: output/figures/fig1_entries.png to fig7_income.png, and the slide versions in
#         output/figures/slides/.

source("R/00_setup.R")
library(dagitty)
Sys.setlocale("LC_TIME", "C")

# Style --------------------------------------------------------------------------------------------------
# Colours from the dataviz reference palette: blue (slot 1) for the July counties and our estimates,
# orange (slot 2) for the later counties, grey for context. Text in the two ink greys, hairline grid.
col <- c(july = "#257de0", later = "#f47230", context = "#9c9c9c", ink = "#191919", ink2 = "#666666",
         grid = "#e7e7e7", axis = "#c2c2c2")
theme_paper <- function() {
  theme_minimal(base_size = 11) +
    theme(text = element_text(color = col[["ink"]]),
          axis.text = element_text(color = col[["ink2"]]),
          axis.title = element_text(color = col[["ink2"]]),
          panel.grid.major = element_line(color = col[["grid"]], linewidth = 0.3),
          panel.grid.minor = element_blank(),
          legend.position = "top", legend.justification = "left", legend.title = element_blank(),
          legend.text = element_text(color = col[["ink"]]),
          plot.margin = margin(6, 12, 6, 6))
}
save_fig <- \(p, file, height, width = 7) {
  ggsave(file.path(paths$fig, file), p, width = width, height = height, dpi = 200, bg = "white")
}
tab <- \(f) read_csv(file.path(paths$tab, f), show_col_types = FALSE)
note <- \(...) annotate("text", ..., size = 3.2, color = col[["ink2"]])
pct_label <- \(x) paste0(x, "%")

# 1. TRA entries per day, by month ------------------------------------------------------------------------
monthly <- tab("monthly_entries.csv")
avg <- mean(monthly$entries[year(monthly$month) %in% 2015:2019]) / 1000
fig1 <- ggplot(monthly, aes(month, entries / 1000)) +
  geom_hline(yintercept = avg, color = col[["context"]], linewidth = 0.4) +
  note(x = as.Date("2020-07-01"), y = avg, label = "2015–2019 average", hjust = 0, vjust = -0.7) +
  geom_vline(xintercept = as.Date("2023-07-01"), color = col[["ink2"]], linewidth = 0.3) +
  note(x = as.Date("2023-07-01"), y = 0, label = " TPASS covers\n TRA trains", hjust = 0, vjust = -0.3) +
  geom_line(color = col[["ink"]], linewidth = 0.6) +
  scale_x_date(date_breaks = "1 year", date_labels = "%Y", expand = expansion(mult = 0.01)) +
  scale_y_continuous(labels = scales::label_comma(), limits = c(0, NA), expand = expansion(mult = c(0, 0.05))) +
  labs(x = NULL, y = "Entries per day (thousands)") +
  theme_paper()
save_fig(fig1, "fig1_entries.png", height = 2.6)

# 2. Causal diagram (dagitty, as in PBA 5) -----------------------------------------------------------------
# Station-year effects close the path through County, day effects the path through Calendar, and the
# years 2017-2019 remove each group's usual summer pattern. Changes in 2023 that hit only some counties
# stay open, because unobserved local factors may link them to which counties got the pass in July. The
# paper checks them. As in PBA 5, the unobserved factor is its own node, drawn in a dashed box.
dag <- dagitty('dag {
  "TPASS on TRA"          [exposure, pos="0,1"]
  "TRA entries"           [outcome, pos="2.4,1"]
  County                  [pos="1.2,0"]
  "Rain and wind"         [pos="1.2,0.62"]
  "Changes in 2023"       [pos="1.45,1.35"]
  "Local factors"         [latent, pos="1.2,2.2"]
  Calendar                [pos="1.2,3.15"]
  "Usual summer pattern"  [pos="3.75,1"]
  County -> "TPASS on TRA"
  County -> "TRA entries"
  County -> "Usual summer pattern"
  Calendar -> "TPASS on TRA"
  Calendar -> "TRA entries"
  Calendar -> "Usual summer pattern"
  "Usual summer pattern" -> "TRA entries"
  "Rain and wind" -> "TRA entries"
  "Local factors" -> "TPASS on TRA"
  "Local factors" -> "Changes in 2023"
  "Changes in 2023" -> "TRA entries"
  "TPASS on TRA" -> "TRA entries"
}')
print(adjustmentSets(dag, "TPASS on TRA", "TRA entries"))
labels2 <- c(Calendar = "Calendar\n(holidays, school break,\nCOVID recovery)",
             `Usual summer pattern` = "Each group's\nusual summer\npattern",
             `Local factors` = "Unobserved\nlocal factors",
             `Changes in 2023` = "Changes in 2023\nin some counties")
xy <- coordinates(dag)
nodes <- tibble(name = names(xy$x), x = xy$x, y = -xy$y,
                label = coalesce(labels2[name], name),
                key = name %in% c("TPASS on TRA", "TRA entries"),
                latent = name == "Local factors",
                chars = map_dbl(str_split(label, "\n"), \(l) max(nchar(l))) * if_else(key, 1.25, 1),
                lines = str_count(label, "\n") + 1)
edges_dag <- as_tibble(dagitty::edges(dag)[, c("v", "w")]) |>
  mutate(across(c(v, w), as.character),
         kind = case_when(v == "TPASS on TRA" & w == "TRA entries" ~ "effect",
                          v %in% c("Local factors", "Changes in 2023") ~ "open",
                          TRUE ~ "closed"))
head <- arrow(length = unit(2.2, "mm"), type = "closed")
# Each arrow starts and ends just outside its labels. Label sizes are set in inches (about 0.031 in per
# character and 0.064 in per line, each side), so the paper and the slide versions both fit.
draw_dag <- function(width, height, xlim = c(-0.45, 4.2), ylim = c(-3.6, 0.15)) {
  per_x <- width / diff(xlim)
  per_y <- height / diff(ylim)
  box <- nodes |> mutate(hw = (0.031 * chars + 0.05) / per_x, hh = (0.064 * lines + 0.05) / per_y)
  e <- edges_dag |>
    left_join(box |> select(v = name, x0 = x, y0 = y, hw0 = hw, hh0 = hh), by = "v") |>
    left_join(box |> select(w = name, x1 = x, y1 = y, hw1 = hw, hh1 = hh), by = "w") |>
    mutate(dx = x1 - x0, dy = y1 - y0,
           s0 = pmin(hw0 / abs(dx), hh0 / abs(dy)), s1 = pmin(hw1 / abs(dx), hh1 / abs(dy)),
           xs = x0 + s0 * dx, ys = y0 + s0 * dy, xe = x1 - s1 * dx, ye = y1 - s1 * dy)
  # Dashed edges get their arrow heads from a short solid stub at the end, so the heads stay solid
  dashed <- filter(e, kind == "open")
  stubs <- dashed |> mutate(xs = xe - 0.01 * dx, ys = ye - 0.01 * dy)
  ggplot() +
    geom_segment(data = filter(e, kind != "open"), aes(xs, ys, xend = xe, yend = ye, color = kind),
                 linewidth = 0.5, arrow = head) +
    geom_segment(data = dashed, aes(xs, ys, xend = xe, yend = ye, color = kind), linewidth = 0.5, linetype = "22") +
    geom_segment(data = stubs, aes(xs, ys, xend = xe, yend = ye, color = kind), linewidth = 0.5, arrow = head) +
    geom_label(data = nodes, aes(x, y, label = label, fontface = if_else(key, "bold", "plain"),
                                 linewidth = if_else(latent, 0.4, 0), linetype = if_else(latent, "22", "solid")),
               size = 3.4, color = col[["ink"]], border.colour = col[["ink2"]], fill = "white", lineheight = 0.9,
               label.padding = unit(0.2, "lines"), label.r = unit(0, "lines")) +
    scale_linewidth_identity() + scale_linetype_identity() +
    scale_color_manual(values = c(effect = col[["july"]], open = col[["ink2"]], closed = col[["context"]]), guide = "none") +
    coord_cartesian(xlim = xlim, ylim = ylim, expand = FALSE) +
    theme_void()
}
save_fig(draw_dag(7, 3.9), "fig2_causal_diagram.png", height = 3.9)

# 3. The weekly summer gap, 2023 against 2017-2019 ---------------------------------------------------------
gap <- tab("weekly_gap.csv") |>
  mutate(years = factor(years, levels = c("2023: TPASS in the July counties", "2017–2019: no TPASS")))
gap_cols <- c(col[["july"]], col[["context"]]) |> set_names(levels(gap$years))
fig3 <- ggplot(gap, aes(week, gap, group = year, color = years)) +
  geom_hline(yintercept = 0, color = col[["axis"]], linewidth = 0.4) +
  geom_vline(xintercept = -0.5, color = col[["ink2"]], linewidth = 0.3) +
  note(x = -0.4, y = Inf, label = "July 1", hjust = 0, vjust = 1.5) +
  geom_line(data = \(d) filter(d, year != 2023), linewidth = 0.5) +
  geom_line(data = \(d) filter(d, year == 2023), linewidth = 0.8) +
  geom_point(data = \(d) filter(d, year == 2023), aes(fill = years), shape = 21, color = "white",
             size = 2.6, stroke = 0.7, show.legend = FALSE) +
  scale_color_manual(values = gap_cols) +
  scale_fill_manual(values = gap_cols) +
  scale_x_continuous(breaks = seq(-8, 12, 2)) +
  scale_y_continuous(labels = pct_label) +
  labs(x = "Weeks before and after July 1", y = "July counties against later counties") +
  theme_paper()
save_fig(fig3, "fig3_weekly_gap.png", height = 3.0)

# 4. Event study in two-week bins ------------------------------------------------------------------------
es <- tab("event_study_ddd.csv") |>
  mutate(x = bin + if_else(bin == 10, 1, 0.5),          # bin centres; the last bin has three weeks
         ref = bin == min(bin))
fig4 <- ggplot(es, aes(x, pct)) +
  geom_hline(yintercept = 0, color = col[["axis"]], linewidth = 0.4) +
  geom_vline(xintercept = -0.5, color = col[["ink2"]], linewidth = 0.3) +
  note(x = -0.4, y = Inf, label = "July 1", hjust = 0, vjust = 1.5) +
  geom_errorbar(data = \(d) filter(d, !ref), aes(ymin = lo, ymax = hi), width = 0, color = col[["july"]], linewidth = 0.6) +
  geom_point(data = \(d) filter(d, !ref), shape = 21, fill = col[["july"]], color = "white", size = 2.8, stroke = 0.7) +
  geom_point(data = \(d) filter(d, ref), shape = 21, fill = "white", color = col[["july"]], size = 2.4, stroke = 0.9) +
  note(x = es$x[es$ref], y = 0, label = "reference", hjust = 0.5, vjust = 2.2) +
  scale_x_continuous(breaks = seq(-8, 12, 2), limits = c(-8, 12.5)) +
  scale_y_continuous(labels = pct_label) +
  labs(x = "Weeks before and after July 1 (two-week bins)", y = "Effect on TRA entries") +
  theme_paper()
save_fig(fig4, "fig4_event_study.png", height = 2.8)

# 5. Main estimates, checks and placebos -----------------------------------------------------------------
# Only the checks of the paper's Table 3; every check is in results.csv.
shown5 <- tribble(
  ~start,                        ~label,                                               ~kind,
  "Main: ",                      "Main estimate",                                      "Main estimate",
  "After window Jul 1",          "July 1–August 27 only (1280 pass still valid)",      "Checks of Table 3",
  "Without Kaohsiung",           "Without Kaohsiung",                                  "Checks of Table 3",
  "Without Yilan",               "Without Yilan",                                      "Checks of Table 3",
  "Without the east coast",      "Without the east coast",                             "Checks of Table 3",
  "Without stations within 20",  "Without stations within 20 km of the other group",  "Checks of Table 3",
  "Placebo: 2017",               "2017 treated as if it had TPASS",                    "Without TPASS",
  "Placebo: 2018",               "2018 treated as if it had TPASS",                    "Without TPASS",
  "Placebo: 2019",               "2019 treated as if it had TPASS",                    "Without TPASS",
  "Fake start",                  "Spring 2023, before TPASS",                          "Without TPASS")
res5 <- tab("results.csv") |> filter(part == "H1", estimand == "Weighted by station size")
checks <- shown5 |>
  mutate(row = map(start, \(s) res5 |> filter(str_starts(spec, fixed(s))) |> slice(1) |> select(pct, lo_pct, hi_pct))) |>
  unnest(row) |>
  mutate(kind = factor(kind, levels = unique(shown5$kind)), label = fct_rev(fct_inorder(label)))
stopifnot(nrow(checks) == nrow(shown5))
fig5 <- ggplot(checks, aes(pct, label, color = kind)) +
  geom_vline(xintercept = 0, color = col[["axis"]], linewidth = 0.4) +
  geom_errorbar(aes(xmin = lo_pct, xmax = hi_pct), width = 0, linewidth = 0.6, orientation = "y") +
  geom_point(aes(fill = kind), shape = 21, color = "white", size = 2.6, stroke = 0.6) +
  scale_color_manual(values = c(col[["july"]], col[["ink2"]], col[["context"]]) |> set_names(levels(checks$kind))) +
  scale_fill_manual(values = c(col[["july"]], col[["ink2"]], col[["context"]]) |> set_names(levels(checks$kind))) +
  scale_x_continuous(labels = pct_label) +
  labs(x = "Effect on TRA entries, with 95% interval", y = NULL) +
  guides(color = guide_legend(nrow = 1), fill = "none") +
  theme_paper() +
  theme(panel.grid.major.y = element_blank(), legend.text = element_text(size = 9))
save_fig(fig5, "fig5_checks.png", height = 3.0)

# 6. What the size means: the official comparison, fare elasticities and our estimate ---------------------
sig <- tab("significance.csv")
val <- \(pattern) sig$value[str_starts(sig$measure, fixed(pattern))]
ours <- tab("results.csv") |> filter(estimand == "Total entries", str_starts(spec, "Main: "))
size <- tibble(
  row = c("Official comparison:\nMarch 2024 against March 2023", "Official comparison:\nJune 2024 against June 2023",
          "What fare elasticities predict", "Our estimate (Poisson, total entries),\nJuly–September 2023"),
  mid = c(val("TRA entries, March 2024"), val("TRA entries, June 2024"), NA, ours$pct),
  lo = c(NA, NA, val("Predicted change in TRA trips, smallest"), ours$lo_pct),
  hi = c(NA, NA, val("Predicted change in TRA trips, largest"), ours$hi_pct),
  kind = c("context", "context", "range", "ours")) |>
  mutate(row = fct_rev(fct_inorder(row)),
         text = case_when(kind == "range" ~ sprintf("%.0f%% to %.0f%%", lo, hi),
                          kind == "ours" ~ sprintf("%+.1f%% (%.1f%% to %.1f%%)", mid, lo, hi),
                          TRUE ~ sprintf("%+.1f%%", mid)),
         text_x = coalesce(hi, mid))
fig6 <- ggplot(size, aes(y = row)) +
  geom_vline(xintercept = 0, color = col[["axis"]], linewidth = 0.4) +
  geom_segment(data = \(d) filter(d, kind == "range"), aes(x = lo, xend = hi, yend = row),
               color = col[["axis"]], linewidth = 3, lineend = "round") +
  geom_segment(data = \(d) filter(d, kind == "ours"), aes(x = lo, xend = hi, yend = row),
               color = col[["july"]], linewidth = 0.7) +
  geom_point(data = \(d) filter(d, !is.na(mid)), aes(x = mid, fill = kind == "ours"), shape = 21,
             color = "white", size = 3, stroke = 0.7) +
  geom_text(aes(x = text_x, label = text), hjust = 0, nudge_x = 0.6, size = 3.3, color = col[["ink"]]) +
  scale_fill_manual(values = c(`TRUE` = col[["july"]], `FALSE` = col[["context"]]), guide = "none") +
  scale_x_continuous(labels = pct_label, expand = expansion(mult = c(0.03, 0.22))) +
  scale_y_discrete(limits = levels(size$row)) +
  labs(x = "Change in TRA trips", y = NULL) +
  theme_paper() +
  theme(panel.grid.major.y = element_blank())
save_fig(fig6, "fig6_size.png", height = 2.3)

# 7. Who gets the money: entries and savings by township income third ------------------------------------
# The saving is shown against single tickets and against TRA's own monthly ticket (07_income.R).
saving_series <- c("Against 44 single tickets", "Against TRA's monthly ticket")
income <- tab("income_terciles.csv") |>
  mutate(third = sprintf("%s\nNT$%sk, %d stations", tercile, str_replace(income_range_k, " - ", "–"), stations),
         third = fct_rev(fct_inorder(third)))
income7 <- bind_rows(
  income |> transmute(third, panel = "Share of entries before TPASS", series = "Share", value = share_entries,
                      text = sprintf("%.0f%%", value)),
  income |> transmute(third, `Against 44 single tickets` = mean_saving_ntd,
                      `Against TRA's monthly ticket` = mean_saving_monthly_ntd) |>
    pivot_longer(-third, names_to = "series") |>
    mutate(panel = "Monthly saving, daily commuter to the hub", text = paste0("NT$", scales::comma(round(value))))) |>
  mutate(panel = fct_inorder(panel), series = factor(series, levels = c("Share", saving_series)))
bars <- position_dodge2(width = 0.8, reverse = TRUE, preserve = "single")
fig7 <- ggplot(income7, aes(value, third, fill = series)) +
  geom_col(width = 0.8, position = bars) +
  geom_text(aes(label = text, group = series), position = bars, hjust = -0.15, size = 3.1, color = col[["ink"]]) +
  facet_wrap(~panel, scales = "free_x") +
  scale_fill_manual(values = c(Share = col[["july"]], `Against 44 single tickets` = col[["july"]],
                               `Against TRA's monthly ticket` = "#84b9f3"), breaks = saving_series) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.45)), labels = NULL) +
  labs(x = NULL, y = NULL) +
  theme_paper() +
  theme(panel.grid.major = element_blank(), strip.text = element_text(hjust = 0, color = col[["ink"]]),
        panel.spacing = unit(1.5, "lines"), legend.justification = "right")
save_fig(fig7, "fig7_income.png", height = 2.8)

# 8. The effect in groups of stations (slides only; the paper has the table) -------------------------------
sg <- tab("subgroups.csv")
main8 <- tab("results.csv") |> filter(estimand == "Weighted by station size", str_starts(spec, "Main: "))
groups8 <- bind_rows(
  tibble(label = "All 183 stations (main estimate)", pct = main8$pct, lo = main8$lo_pct, hi = main8$hi_pct, p = main8$p,
         kind = "Main estimate"),
  sg |> filter(!str_starts(group, "Gap")) |>
    arrange(match(group, c("Other stations", "Commuter stations", "Above the median", "At or below"))) |>
    transmute(label = sprintf("%s (%d)", recode(group, `Other stations` = "Non-commuter stations",
                                                `Above the median` = "Larger stations", `At or below` = "Smaller stations"),
                              stations),
              pct, lo = lo_pct, hi = hi_pct, p, kind = if_else(p < 0.05, "Different from zero at 5%", "Not different from zero"))) |>
  mutate(label = fct_rev(fct_inorder(label)),
         text = sprintf("%s%.1f%%  (p = %s)", if_else(pct > 0, "+", "−"), abs(pct), formatC(p, format = "f", digits = 2)))
fig8 <- ggplot(groups8, aes(pct, label, color = kind)) +
  geom_vline(xintercept = 0, color = col[["axis"]], linewidth = 0.4) +
  geom_errorbar(aes(xmin = lo, xmax = hi), width = 0, linewidth = 0.7, orientation = "y") +
  geom_point(aes(fill = kind), shape = 21, color = "white", size = 3, stroke = 0.6) +
  geom_text(aes(x = pmax(hi, 0), label = text), hjust = 0, nudge_x = 0.8, size = 3.1, color = col[["ink"]]) +
  scale_color_manual(values = c(`Main estimate` = col[["ink2"]], `Different from zero at 5%` = col[["july"]],
                                `Not different from zero` = col[["context"]])) +
  scale_fill_manual(values = c(`Main estimate` = col[["ink2"]], `Different from zero at 5%` = col[["july"]],
                               `Not different from zero` = col[["context"]]), guide = "none") +
  scale_x_continuous(labels = pct_label, expand = expansion(mult = c(0.03, 0.42))) +
  labs(x = "Effect on TRA entries (blue: p below 0.05)", y = NULL) +
  guides(color = "none") +
  theme_paper() +
  theme(panel.grid.major.y = element_blank(), axis.text.y = element_text(size = 10, color = col[["ink"]]))

# Slides: the same figures sized to the space a slide leaves (148 mm wide, about 50 mm high under a
# title and above the takeaway line), so that they fill the text width and keep their labels' size,
# and a map of the sample stations ----------------------------------------------------------------------
save_slide <- \(p, file, height, width = 5.8) {
  dir.create(file.path(paths$fig, "slides"), showWarnings = FALSE)
  ggsave(file.path(paths$fig, "slides", file), p, width = width, height = height, dpi = 300, bg = "white")
}
save_slide(fig1 + labs(y = "Thousands a day"), "entries.png", height = 1.9)
save_slide(draw_dag(5.8, 2.2), "causal_diagram.png", height = 2.2)
save_slide(fig3 + labs(y = "Gap between the groups"), "weekly_gap.png", height = 1.95)
save_slide(fig4, "event_study.png", height = 1.75)
fig5_slide <- fig5 +
  scale_color_manual(values = set_names(c(col[["july"]], col[["ink2"]], col[["context"]]), levels(checks$kind)),
                     labels = c("Main estimate", "Checks", "Without TPASS")) +
  theme(legend.location = "plot", axis.text.y = element_text(size = 9))
save_slide(fig5_slide, "checks.png", height = 2.3)
short_rows <- \(x) x |> str_replace("Official comparison:\n", "Official: ") |> str_replace(" against ", " vs. ") |>
  str_replace("(?s)Our estimate.*", "This study (Poisson, total entries)")
save_slide(fig6 + scale_y_discrete(limits = levels(size$row), labels = short_rows), "size.png", height = 1.55)
save_slide(fig8, "groups.png", height = 1.85)
savings_slide <- filter(income7, series != "Share") |>
  mutate(third = fct_rev(fct_inorder(str_extract(as.character(fct_rev(third)), "^[A-Za-z]+ third")))) |>
  ggplot(aes(value, third, fill = series)) +
  geom_col(width = 0.8, position = bars) +
  geom_text(aes(label = text, group = series), position = bars, hjust = -0.12, size = 3.2, color = col[["ink"]]) +
  scale_fill_manual(values = c(`Against 44 single tickets` = col[["july"]], `Against TRA's monthly ticket` = "#84b9f3"),
                    labels = c("Against single tickets", "Against TRA's 30-day ticket")) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.45)), labels = NULL) +
  guides(fill = guide_legend(ncol = 1)) +
  labs(x = "Monthly saving, by township income", y = NULL) +
  theme_paper() +
  theme(panel.grid.major = element_blank(), axis.text.y = element_text(size = 10, color = col[["ink"]]),
        legend.text = element_text(size = 9.5))
save_slide(savings_slide, "savings.png", height = 2.3, width = 3.3)

stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE) |>
  filter(!is.na(lat)) |>
  mutate(group = case_when(!balanced ~ "Not in the sample",
                           cohort == "Wave 1" ~ "July counties",
                           TRUE ~ "Later counties"))
n_of <- \(g) sum(stations$group == g)
map_labels <- c(`July counties` = paste0("July counties (", n_of("July counties"), " stations)"),
                `Later counties` = paste0("Later counties (", n_of("Later counties"), ")"),
                `Not in the sample` = "Not in the sample")
map <- ggplot(stations, aes(lon, lat, color = group, size = group)) +
  geom_point(data = \(d) filter(d, group == "Not in the sample")) +
  geom_point(data = \(d) filter(d, group != "Not in the sample")) +
  scale_color_manual(values = c(`July counties` = col[["july"]], `Later counties` = col[["later"]],
                                `Not in the sample` = col[["axis"]]), labels = map_labels) +
  scale_size_manual(values = c(`July counties` = 1.4, `Later counties` = 1.4, `Not in the sample` = 0.6),
                    labels = map_labels) +
  coord_quickmap() +
  theme_void(base_size = 11) +
  theme(legend.position = "right", legend.title = element_blank(), legend.text = element_text(color = col[["ink"]]))
save_slide(map, "station_map.png", height = 2.3, width = 3.3)

cat("Figures saved in", paths$fig, "\n")
