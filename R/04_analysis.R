# Estimates, as written in analysis_plan.md (spec v2, November 16, 2026; spec v3, December 3-7; spec v4,
# December 7).
#
# Did TPASS coverage of TRA trains from July 1, 2023 raise the number of TRA trips?
# Triple difference: July-county stations vs. later-county stations, July-September vs. May-June,
# 2023 minus 2017-2019. Estimates: the change with stations weighted by their entries before TPASS
# (the headline), the change at a typical station (every station counts the same), and the change
# in total entries (Poisson). Inference: wild cluster bootstrap by county; the 95% interval inverts
# the same restricted test that gives the p-value (changed December 4, 2026; analysis_plan.md).
# Weather: ERA5 rain and gust bins (spec v3). The main estimates with the spec v2 weather, which
# Milestone 4 reports, are run first, so they use the same bootstrap draws as on December 4.
#
# Needs: data/station_day.csv.gz and data/stations.csv (03_build_panel.R), R/wild_boot.R.
# Output: output/tables/results.csv (every estimate), precision.csv, ladder.csv, event_study_ddd.csv,
#         event_study_pretest.csv, headline_leave_one_county_out.csv, poisson_leave_one_county_out.csv
# Takes about 15 minutes, most of it in the bootstrap.

source("R/00_setup.R")
source("R/wild_boot.R")
set.seed(20230701)
base_years <- c(2017, 2018, 2019)     # years without TPASS
B_main <- 9999                        # bootstrap draws for the main estimates
B_check <- 999                        # and for each check

# 1. Data -------------------------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                long_weekend = "l", .default = "d")) |>
  filter(!is.na(entries)) |>
  mutate(date = as.IDate(date), year = year(date), md = format(date, "%m-%d"), y = log(entries + 1),
         code_yr = paste(code, year),
         rain_bin = rain_bins(rain_era5), gust_bin = gust_bins(gust_era5), tmax_bin = tmax_bins(tmax_era5),
         rain_v2 = rain_bins(rain_mm), gust_v2 = gust_bins(gust_kmh)) |>
  inner_join(stations |> select(code, name_en, county, region, cohort, savings, balanced), by = "code") |>
  mutate(july = cohort == "Wave 1")

# Weight for the headline: mean daily entries in May-June of 2017-2019
weights <- ps |>
  filter(year %in% base_years, month(date) %in% 5:6) |>
  group_by(code) |>
  summarise(w = mean(entries))
ps <- ps |> left_join(weights, by = "code")

# Border stations: within 10 km or 20 km (straight line) of any station in the other group
xy <- stations |> filter(!is.na(lat))
rad <- pi / 180
km <- 6371 * acos(pmin(1, outer(sin(xy$lat * rad), sin(xy$lat * rad)) +
                           outer(cos(xy$lat * rad), cos(xy$lat * rad)) * cos(outer(xy$lon * rad, xy$lon * rad, "-"))))
other_group <- outer(xy$cohort == "Wave 1", xy$cohort == "Wave 1", "!=")
near_other <- apply(ifelse(other_group, km, Inf), 1, min)
border <- xy$code[near_other < 10]
border20 <- xy$code[near_other < 20]

bal <- ps |> filter(balanced)
cat("Stations:", n_distinct(bal$code), "(", n_distinct(bal$code[bal$july]), "in July counties ) | counties:",
    n_distinct(bal$county), "| sample stations within 10 / 20 km of the other group:",
    sum(unique(bal$code) %in% border), "/", sum(unique(bal$code) %in% border20), "\n")

# 2. Helpers -----------------------------------------------------------------------------------------
# Station-days in a before window and an after window, with the treatment terms. D23 is 1 at
# July-county stations in the after window of the TPASS year (2023, or a fake year in check 16).
ddd_data <- function(dat = bal, years = c(base_years, 2023), window = c("07-01", "09-30"),
                     before = c("05-01", "06-30"), tpass_year = 2023) {
  dat |>
    filter(year %in% years,
           (md >= before[1] & md <= before[2]) | (md >= window[1] & md <= window[2])) |>
    mutate(after = md >= window[1], D = as.integer(july & after), D23 = D * (year == tpass_year))
}

# Wild cluster bootstrap by county for the D23 coefficient, weighted or not (R/wild_boot.R).
weather_terms <- list(era5 = c("rain_bin", "gust_bin"), v2 = c("rain_v2", "gust_v2"), none = character(0),
                      heat = c("rain_bin", "gust_bin", "tmax_bin"))
wild_boot <- function(d, weighted, weather = "era5", B = B_check) {
  wild_boot_any(d, "y", c("D", "D23", weather_terms[[weather]]), "D23", c("code_yr", "date"), "county",
                w = if (weighted) "w" else NULL, B = B)
}

res <- list()
add <- function(part, estimand, spec, b, lo, hi, p, inference, n_obs = NA, stations = NA) {
  res[[length(res) + 1]] <<- tibble(part, estimand, spec, estimate = b, pct = pct(b), lo_pct = pct(lo),
                                    hi_pct = pct(hi), p, inference, n_obs, stations)
}
estimands <- c(weighted = "Weighted by station size", typical = "Typical station")
# Each check gets its own seed, derived from its label, so that adding or dropping a check does not
# change the draws of the others (spec v4). The main estimates keep the seed set at the top.
seed_of <- \(label) { u <- utf8ToInt(label); sum(u * seq_along(u)) %% .Machine$integer.max }
run <- function(spec, d, weather = "era5", B = B_check, reseed = TRUE) {
  if (reseed) set.seed(seed_of(spec))
  out <- list()
  for (e in names(estimands)) {
    wb <- wild_boot(d, weighted = e == "weighted", weather = weather, B = B)
    add("H1", estimands[[e]], spec, wb$b, wb$lo, wb$hi, wb$p,
        sprintf("wild cluster bootstrap by county (%d counties, %s draws)", wb$G, format(B, big.mark = ",")),
        wb$n, n_distinct(d$code))
    out[[estimands[[e]]]] <- wb
  }
  invisible(out)
}

# Change in total entries: Poisson regression on entries (Santos Silva and Tenreyro 2006), with a
# jackknife by county (CV3) and t critical values with G - 1 degrees of freedom.
pois <- \(d, weather = "era5") fepois(as.formula(paste("entries ~", paste(c("D", "D23", weather_terms[[weather]]),
                                                                       collapse = " + "), "| code^year + date")), d)
jackknife <- function(fit_fun, d) {
  b <- fit_fun(d)
  county_list <- unique(d$county)
  b_jack <- map_dbl(county_list, \(cn) fit_fun(filter(d, county != cn)))
  G <- length(county_list)
  list(b = b, se = sqrt((G - 1) / G * sum((b_jack - b)^2)), G = G, t_crit = qt(0.975, G - 1),
       loo = tibble(county = county_list, pct_without = pct(b_jack)))
}
add_poisson <- function(spec, d, weather = "era5") {
  jk <- jackknife(\(x) coef(pois(x, weather))[["D23"]], d)
  add("H1", "Total entries", spec, jk$b, jk$b - jk$t_crit * jk$se, jk$b + jk$t_crit * jk$se,
      2 * pt(-abs(jk$b / jk$se), jk$G - 1), sprintf("Poisson; jackknife by county (CV3), t with %d df", jk$G - 1),
      nobs(pois(d, weather)), n_distinct(d$code))
  invisible(jk)
}

# 3. H1: main estimates ------------------------------------------------------------------------------
main_d <- ddd_data()
t0 <- Sys.time()
# Milestone 4 (spec v2 weather), first, so that it uses the draws of December 4
run("Main, spec v2 weather (Milestone 4)", main_d, weather = "v2", B = B_main, reseed = FALSE)
add_poisson("Main, spec v2 weather (Milestone 4) (Poisson)", main_d, weather = "v2")
# Spec v3: ERA5 weather
main_wb <- run("Main: 2023 minus 2017-2019, rain and wind controls", main_d, B = B_main, reseed = FALSE)
cat(sprintf("Main estimates: %.0f s\n", as.numeric(difftime(Sys.time(), t0, units = "secs"))))
fit_w <- feols(y ~ D + D23 + rain_bin + gust_bin | code^year + date, main_d, weights = ~w, cluster = ~county)
cat("Check: fixest gives the same weighted estimate:", round(coef(fit_w)[["D23"]], 6), "\n")
jk_pois <- add_poisson("Main: 2023 minus 2017-2019, rain and wind controls (Poisson)", main_d)
write_csv(jk_pois$loo, file.path(paths$tab, "poisson_leave_one_county_out.csv"))

# Appendix (spec v3 section 1): the headline without each county in turn, and its CV3 interval
jk_head <- jackknife(\(x) coef(feols(y ~ D + D23 + rain_bin + gust_bin | code^year + date, x, weights = ~w))[["D23"]],
                     main_d)
write_csv(jk_head$loo, file.path(paths$tab, "headline_leave_one_county_out.csv"))
add("H1", estimands[["weighted"]], "Main, jackknife by county (CV3) instead of the bootstrap", jk_head$b,
    jk_head$b - jk_head$t_crit * jk_head$se, jk_head$b + jk_head$t_crit * jk_head$se,
    2 * pt(-abs(jk_head$b / jk_head$se), jk_head$G - 1),
    sprintf("jackknife by county (CV3), t with %d df", jk_head$G - 1), nrow(main_d), n_distinct(main_d$code))

main <- bind_rows(res) |> filter(str_starts(spec, "Main: "))
hi_total <- main$hi_pct[main$estimand == "Total entries"]
tibble(estimand = main$estimand,
       se = c(map_dbl(main_wb, "se"), jk_pois$se),
       mde_pct = c(pct(map_dbl(main_wb, "mde")), pct((jk_pois$t_crit + qnorm(0.8)) * jk_pois$se)),
       largest_effect_allowed_pct = main$hi_pct,
       # If TPASS added at most this share of total entries, and 25.28% of TRA trips were made with a pass
       # (IOT 2026, Table 6.1: September 2023), at least this share of pass trips would have happened anyway.
       pass_trips_anyway_min = 1 - (hi_total / (100 + hi_total)) / 0.2528) |>
  write_csv(file.path(paths$tab, "precision.csv"))

# 4. H1: checks (analysis_plan.md: spec v2 checks 1-11 and spec v3 checks 15-17; the region splits and
#    the storm-day check were dropped in spec v4) ------------------------------------------------------
for (yr in base_years) run(paste("Only", yr, "as the year without TPASS"), ddd_data(years = c(yr, 2023)))
run("Without rain and wind controls", main_d, weather = "none")
run("Without holiday long weekends", main_d |> filter(!long_weekend))
run("Workdays only", main_d |> filter(!day_off))
run("Days off only", main_d |> filter(day_off))
run("After window Jul 1 - Aug 27 (1280 pass still valid)", ddd_data(window = c("07-01", "08-27")))
run("After window Aug 28 - Sep 30, without Yilan", ddd_data(window = c("08-28", "09-30")) |> filter(county != "Yilan County"))
run("Without Kaohsiung (city pass from Apr 27, 2023)", main_d |> filter(county != "Kaohsiung City"))
run("Without Yilan (bus-only pass from Aug 28, 2023)", main_d |> filter(county != "Yilan County"))
run("Without the east coast (Yilan, Hualien, Taitung)",
    main_d |> filter(!county %in% c("Yilan County", "Hualien County", "Taitung County")))
run("Without stations within 10 km of the other group", main_d |> filter(!code %in% border))
run("Without stations within 20 km of the other group", main_d |> filter(!code %in% border20))
run("With maximum temperature (check 15)", main_d, weather = "heat")
for (ty in base_years) {
  run(paste("Placebo:", ty, "as the TPASS year, against the other two years without TPASS (check 16)"),
      ddd_data(years = base_years, tpass_year = ty))
}
run("Fake start: May-June against March-April, 2023 minus 2017-2019 (check 17)",
    ddd_data(before = c("03-01", "04-30"), window = c("05-01", "06-30")))
cat(sprintf("All bootstrap runs: %.0f s\n", as.numeric(difftime(Sys.time(), t0, units = "secs"))))

# 5. From a naive comparison to the triple difference (typical station; ladder.csv) ---------------------
lad <- list()
lad_add <- function(step, label, fit, term) {
  ct <- coeftable(fit)
  lad[[length(lad) + 1]] <<- tibble(step = step, label = label, b = ct[term, 1], se = ct[term, 2])
}
w1 <- bal |> filter(july)
yoy <- w1 |> filter(year %in% c(2022, 2023), month(date) %in% 7:9) |> mutate(post = as.integer(year == 2023))
lad_add(1, "Before-after: Jul-Sep 2023 vs. Jul-Sep 2022", feols(y ~ post | code, yoy, cluster = ~code), "post")
pp <- w1 |> filter(year == 2023, month(date) %in% 5:9) |> mutate(post = as.integer(month(date) >= 7))
lad_add(2, "Before-after: Jul-Sep vs. May-Jun 2023", feols(y ~ post | code, pp, cluster = ~code), "post")
lad_add(3, "Difference-in-differences, 2023", feols(y ~ D | code + date, ddd_data(years = 2023), cluster = ~code), "D")
lad_add(4, "Same comparison in 2017-2019 (no TPASS)",
        feols(y ~ D | code^year + date, ddd_data(years = base_years), cluster = ~code), "D")
typ <- main |> filter(estimand == "Typical station")
bind_rows(lad) |>
  mutate(pct = pct(b), lo = pct(b - 1.96 * se), hi = pct(b + 1.96 * se)) |>
  bind_rows(tibble(step = 5, label = "Triple difference with rain and wind controls (county bootstrap)",
                   b = typ$estimate, se = NA, pct = typ$pct, lo = typ$lo_pct, hi = typ$hi_pct)) |>
  write_csv(file.path(paths$tab, "ladder.csv"))

# 6. Event study in two-week bins and the power of its pre-test (check 13, revised in spec v3; the
#    HonestDiD bounds were dropped in spec v4) ----------------------------------------------------------
# Weeks are counted from July 1 (week 0 is July 1-7). Bins of two weeks, named by their first week:
# -8 (weeks -8 and -7, the reference), -6, -4, -2, and 0, 2, 4, 6, 8, 10 (weeks 10-12). Headline
# weights, standard errors clustered by county. Long weekends are left out, as in spec v2.
es_d <- bal |>
  filter(year %in% c(base_years, 2023), !long_weekend) |>
  mutate(ew = as.integer(date - as.IDate(paste0(year, "-07-01"))) %/% 7) |>
  filter(ew >= -8, ew <= 12) |>
  mutate(bin = pmin(2L * (ew %/% 2L), 10L), tr = as.integer(july), tr23 = tr * (year == 2023))
fit_es <- feols(y ~ i(bin, tr, ref = -8) + i(bin, tr23, ref = -8) + rain_bin + gust_bin | code^year + date,
                data = es_d, weights = ~w, cluster = ~county)
idx <- grep(":tr23$", names(coef(fit_es)))
bin_of <- as.integer(str_match(names(coef(fit_es))[idx], "bin::(-?\\d+):tr23")[, 2])
ord <- order(bin_of); idx <- idx[ord]; bin_of <- bin_of[ord]
beta <- coef(fit_es)[idx]; sigma <- vcov(fit_es)[idx, idx]
pre <- bin_of < 0; post <- bin_of >= 0
n_pre <- sum(pre); n_post <- sum(post)
tibble(bin = bin_of, b = beta, se = sqrt(diag(sigma))) |>
  bind_rows(tibble(bin = -8L, b = 0, se = 0)) |>
  arrange(bin) |>
  mutate(pct = pct(b), lo = pct(b - 1.96 * se), hi = pct(b + 1.96 * se)) |>
  write_csv(file.path(paths$tab, "event_study_ddd.csv"))
# The average effect over weeks 0-12, each bin weighted by its number of weeks
l_avg <- c(2, 2, 2, 2, 2, 3) / 13
avg_post <- sum(l_avg * beta[post]); se_avg <- sqrt(drop(t(l_avg) %*% sigma[post, post] %*% l_avg))
pre_wald <- wald(fit_es, keep = "^bin::-[0-9]+:tr23$", print = FALSE)
es_inf <- "event study in two-week bins, SEs clustered by county"
add("H1", estimands[["weighted"]], "Event study: average of weeks 0-12", avg_post, avg_post - 1.96 * se_avg,
    avg_post + 1.96 * se_avg, 2 * pnorm(-abs(avg_post / se_avg)), es_inf, nobs(fit_es), n_distinct(es_d$code))
add("H1", estimands[["weighted"]], sprintf("Event study: joint test that the %d two-week bins before July 1 are zero", n_pre),
    NA, NA, NA, pre_wald$p, sprintf("Wald F = %.2f, SEs clustered by county", pre_wald$stat))

# Power of the pre-test (Roth 2022): the linear pre-trend, in log points per two weeks, that the
# joint test would detect with 50% and 80% probability (chi-square approximation), and the bias
# such a trend would put into the average of weeks 0-12 if it continued.
steps_pre <- (bin_of[pre] + 8) / 2; steps_post <- (bin_of[post] + 8) / 2
power_at <- \(g) { d <- g * steps_pre; ncp <- drop(t(d) %*% solve(sigma[pre, pre]) %*% d)
  1 - pchisq(qchisq(0.95, n_pre), n_pre, ncp = ncp) }
slope_for <- \(target) uniroot(\(g) power_at(g) - target, c(0, 1))$root
pretest <- tibble(power = c(0.5, 0.8), slope = map_dbl(power, slope_for)) |>
  mutate(slope_pct_per_two_weeks = pct(slope), bias_in_average_pct = pct(slope * sum(l_avg * steps_post)),
         wald_F = pre_wald$stat, wald_p = pre_wald$p)
write_csv(pretest, file.path(paths$tab, "event_study_pretest.csv"))
print(pretest)


# 7. Randomization inference with station means ---------------------------------------------------------
# For each station: the change in mean log entries from May-June to July-September in 2023, minus
# the average of the same change in 2017-2019. Long weekends are left out because they fall on
# different dates each year. Then every way to pick 11 of the 19 counties as the July counties.
station_dd <- main_d |>
  filter(!long_weekend) |>
  group_by(code, county, july, w, year, after) |>
  summarise(m = mean(y), .groups = "drop") |>
  pivot_wider(names_from = after, values_from = m, names_prefix = "after_") |>
  mutate(change = after_TRUE - after_FALSE) |>
  group_by(code, county, july, w) |>
  summarise(dd = change[year == 2023] - mean(change[year != 2023]), .groups = "drop")
cty <- station_dd |> group_by(county, july) |>
  summarise(S1 = sum(dd), N1 = n(), Sw = sum(w * dd), Nw = sum(w), .groups = "drop")
combos <- combn(nrow(cty), sum(cty$july))
M <- matrix(0, nrow(cty), ncol(combos))
M[cbind(as.vector(combos), rep(seq_len(ncol(combos)), each = nrow(combos)))] <- 1
ri <- function(S, N) {
  s_t <- drop(crossprod(M, S)); n_t <- drop(crossprod(M, N))
  perm <- s_t / n_t - (sum(S) - s_t) / (sum(N) - n_t)
  real <- sum(S[cty$july]) / sum(N[cty$july]) - sum(S[!cty$july]) / sum(N[!cty$july])
  c(real = real, p = mean(abs(perm) >= abs(real) - 1e-12),
    lo = real - quantile(perm, 0.975, names = FALSE), hi = real - quantile(perm, 0.025, names = FALSE))
}
ri_inf <- sprintf("randomization inference, %s assignments of 11 of 19 counties", format(ncol(combos), big.mark = ","))
r <- ri(cty$Sw, cty$Nw)
add("H1", estimands[["weighted"]], "Station means, every county assignment", r[["real"]], r[["lo"]], r[["hi"]],
    r[["p"]], ri_inf, NA, nrow(station_dd))
r <- ri(cty$S1, cty$N1)
add("H1", estimands[["typical"]], "Station means, every county assignment", r[["real"]], r[["lo"]], r[["hi"]],
    r[["p"]], ri_inf, NA, nrow(station_dd))

# 8. Save every estimate --------------------------------------------------------------------------------
results <- bind_rows(res) |>
  mutate(estimate = round(estimate, 4), across(c(pct, lo_pct, hi_pct), \(v) round(v, 1)), p = signif(p, 3))
print(results |> select(estimand, spec, pct, lo_pct, hi_pct, p), n = Inf, width = Inf)
write_csv(results, file.path(paths$tab, "results.csv"))
