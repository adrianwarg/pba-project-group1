# Numbers for the paper and the slides, all read from output/tables/ and data/. The documents source
# this file from the project root (_quarto.yml sets the working directory) and write every number in
# the text with inline R, so no result is typed by hand.

library(tidyverse)
tab <- \(f) read_csv(file.path("output", "tables", f), show_col_types = FALSE)
num <- \(x, d = 1) formatC(abs(x), format = "f", digits = d, big.mark = ",")
pct_sign <- "%"                                   # the slides set this to "\\%" for LaTeX
pct <- \(x, d = 1) paste0(case_when(round(x, d) > 0 ~ "+", round(x, d) < 0 ~ "−", TRUE ~ ""), num(x, d), pct_sign)
share <- \(x, d = 0) paste0(num(x, d), pct_sign)
big <- \(x, r = 0) format(round(x, r), big.mark = ",")
ci <- \(row) paste(pct(row$lo_pct), "to", pct(row$hi_pct))
pv <- \(p) map_chr(p, \(x) if (is.na(x)) "" else if (x < 0.001) "< 0.001" else formatC(x, format = "f", digits = if (x < 0.1) 3 else 2))

# Main estimates and checks (R/04_analysis.R, R/10_sdid.R, R/13_pretest_placebo.R)
res <- tab("results.csv") |> filter(part == "H1")
get <- \(start, est = "Weighted by station size") res |> filter(estimand == est, str_starts(spec, fixed(start))) |> slice(1)
w <- get("Main: "); typ <- get("Main: ", "Typical station"); tot <- get("Main: ", "Total entries")
tot_old <- get("Main, earlier weather", "Total entries")
checks18 <- res |> filter(estimand == "Weighted by station size", !is.na(lo_pct),
                          !str_starts(spec, "Placebo|Fake start|Main: |Main, earlier weather"))
placebo <- res |> filter(estimand == "Weighted by station size", str_starts(spec, "Placebo"))
fake <- get("Fake start"); es_p <- get("Event study: joint")$p
perm <- get("Station means")
win1 <- get("After window Jul 1"); win2 <- get("After window Aug 28")
no_kh <- get("Without Kaohsiung"); no_yl <- get("Without Yilan"); no_east <- get("Without the east coast")
b20 <- get("Without stations within 20")
shown <- bind_rows(win1, no_kh, no_yl, no_east, b20)
split_wd <- get("Workdays only"); split_do <- get("Days off only")
loo <- tab("headline_leave_one_county_out.csv")
prec <- tab("precision.csv"); mde_w <- prec$mde_pct[prec$estimand == "Weighted by station size"]
es <- tab("event_study_ddd.csv")
pre_bins <- es |> filter(bin < 0, bin > min(bin)) |> pull(pct)
post_bins <- es |> filter(bin >= 0) |> pull(pct)
es6 <- es |> filter(bin == 6)
pre_plc <- tab("event_study_pretest_placebo.csv") |> filter(tpass_year != 2023)
sdid <- tab("sdid.csv"); sd_row <- \(e) sdid |> filter(estimator == e)

# What the size means (R/06_significance.R)
sig <- tab("significance.csv")
s <- \(start) sig$value[str_starts(sig$measure, fixed(start))][1]
src <- read_csv(file.path("data", "source_figures.csv"), show_col_types = FALSE)
pass_share <- src$value[src$name == "pass_share_tra_sep2023"]
anyway_up <- s("Pass trips that would have been made anyway, at the upper limit")
anyway_est <- s("Pass trips that would have been made anyway, at the estimate")
co2 <- s("Per month, average trip")
iot_co2 <- c(s("IOT: TPASS's CO2 cut (p. 274)"), s("IOT: TPASS's CO2 cut (pp. 216-217, 430)"), s("IOT: value of the CO2 cut at NT$300"))

# Follow-ups (R/07_income.R, R/08_air_quality.R, R/11_follow_ups.R)
fu <- tab("followup_results.csv"); f <- \(start) fu |> filter(str_starts(label, fixed(start))) |> slice(1)
days_off <- f("Effect on days off"); gas <- f("Gasoline sales"); diesel <- f("Diesel")
gas_fake <- f("Gasoline, fake start"); crash_oct <- f("Casualty crashes, October")
gas_power <- as.numeric(str_extract(gas$note, "(?<=power at -1%: )\\d+"))
day_split <- str_match(days_off$note, "workdays ([+-][0-9.]+)%, days off ([+-][0-9.]+)%")[, 2:3] |> as.numeric()
air <- tab("air_gate.csv"); air_mde <- \(pol) range(air$mde_pct[air$pollutant == pol])
inc_gate <- tab("income_gate.csv"); inc_mde <- range(inc_gate$mde_pct)
inc <- tab("income_terciles.csv"); third <- \(t) inc |> filter(tercile == t)
sav <- tab("savings_monthly_ticket.csv")
sav_single <- sav |> filter(str_starts(compared_with, "44")); sav_month <- sav |> filter(str_starts(compared_with, "TRA"))
new_per_100 <- 100 - anyway_est                  # new trips per 100 pass trips, at the Poisson estimate
new_per_100_up <- 100 - anyway_up                # and at the upper limit

# Groups of stations (R/14_subgroups.R)
sg <- tab("subgroups.csv"); sgr <- \(g) sg |> filter(group == g)
non_comm <- sgr("Other stations"); comm <- sgr("Commuter stations"); gap_day <- sgr("Gap (commuter vs other)")
large <- sgr("Above the median"); small <- sgr("At or below"); gap_size <- sgr("Gap (above vs below)")
sgc <- tab("subgroup_checks.csv")
sgc_v <- \(start, g) sgc |> filter(str_starts(check, fixed(start)), group == g) |> pull(value)
sg_pre <- \(g) sgc_v("Pre-trend test", g)
sg_placebo <- sgc |> filter(str_starts(check, "Placebo|Fake start"))
both_types <- sgc |> filter(str_starts(check, "Day-type gap, only the")) |> mutate(n = as.integer(str_extract(check, "\\d+")))

tpass <- read_csv(file.path("data", "tpass_dates.csv"), show_col_types = FALSE)
gas_counties <- setdiff(tpass$county_zh, c("高雄市", "宜蘭縣"))
gas_n <- read_csv(file.path("data", "fuel", "county_month_fuel.csv"), show_col_types = FALSE) |>
  filter(county_zh %in% gas_counties, year %in% c(2017:2019, 2023), month %in% 5:9) |> nrow()

# Data and sample (R/01, R/03, R/05)
stations <- read_csv(file.path("data", "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
st <- stations |> filter(balanced) |> mutate(july = cohort == "Wave 1")
zhongli <- stations |> filter(name_zh == "中壢")
monthly <- tab("monthly_entries.csv") |> mutate(y = year(month), m = month(month))
mayjun <- \(years) mean(monthly$entries[monthly$y %in% years & monthly$m %in% 5:6])
below_2023 <- 100 * (1 - mayjun(2023) / mayjun(2015:2019))
avg_1519 <- mean(monthly$entries[monthly$y %in% 2015:2019])
above_2024 <- 100 * (mean(monthly$entries[monthly$y == 2024]) / avg_1519 - 1)
gap <- tab("weekly_gap.csv")
gap_mid <- \(y23) mean(gap$gap[(gap$year == 2023) == y23 & gap$week %in% 3:7])
gap_sep <- \(y23) mean(gap$gap[(gap$year == 2023) == y23 & gap$week >= 10])
