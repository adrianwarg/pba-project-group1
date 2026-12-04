# Estimates, as written in analysis_plan.md (spec v2, November 16, 2026).
#
# Did TPASS coverage of TRA trains from July 1, 2023 raise the number of TRA trips?
# Triple difference: July-county stations vs. later-county stations, July-September vs. May-June,
# 2023 minus 2017-2019. Estimates: the change with stations weighted by their entries before TPASS
# (the headline), the change at a typical station (every station counts the same), and the change
# in total entries (Poisson). Inference: wild cluster bootstrap by county; the 95% interval inverts
# the same restricted test that gives the p-value (changed December 4, 2026; analysis_plan.md).
#
# Needs: data/station_day.csv.gz and data/stations.csv (03_build_panel.R).
#        HonestDiD for the pre-trend check (skipped with a message if it is not installed).
# Output: output/tables/results.csv (every estimate), precision.csv, ladder.csv,
#         event_study_ddd.csv, honestdid.csv
# Takes about 8 minutes, most of it in the bootstrap.

source("R/00_setup.R")
library(fixest)
set.seed(20230701)
base_years <- c(2017, 2018, 2019)     # years without TPASS
B_main <- 9999                        # bootstrap draws for the two main estimates
B_check <- 999                        # and for each check

# 1. Data -------------------------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                long_weekend = "l", .default = "d")) |>
  filter(!is.na(entries)) |>
  mutate(date = as.IDate(date), year = year(date), md = format(date, "%m-%d"), y = log(entries + 1),
         rain_bin = cut(rain_mm, c(-Inf, 10, 40, 80, 200, Inf), right = FALSE,
                        labels = c("rain <10", "rain 10-40", "rain 40-80", "rain 80-200", "rain 200+")),
         gust_bin = cut(gust_kmh, c(-Inf, 60, 90, Inf), right = FALSE,
                        labels = c("gust <60", "gust 60-90", "gust 90+"))) |>
  inner_join(stations |> select(code, name_en, county, region, cohort, savings, balanced), by = "code") |>
  mutate(july = cohort == "Wave 1")

# Weight for the total-entries estimate: mean daily entries in May-June of 2017-2019
weights <- ps |>
  filter(year %in% base_years, month(date) %in% 5:6) |>
  group_by(code) |>
  summarise(w = mean(entries))
ps <- ps |> left_join(weights, by = "code")

# Storm days: county-days when a sample station had gusts of 88 km/h or more (Beaufort 10, the
# gust level in the rules for typhoon days off)
storms <- ps |> filter(gust_kmh >= 88) |> distinct(county, date) |> mutate(storm = TRUE)
ps <- ps |> left_join(storms, by = c("county", "date")) |> mutate(storm = coalesce(storm, FALSE))

# Border stations: within 10 km (straight line) of any station in the other group
xy <- stations |> filter(!is.na(lat))
rad <- pi / 180
km <- 6371 * acos(pmin(1, outer(sin(xy$lat * rad), sin(xy$lat * rad)) +
                           outer(cos(xy$lat * rad), cos(xy$lat * rad)) * cos(outer(xy$lon * rad, xy$lon * rad, "-"))))
other_group <- outer(xy$cohort == "Wave 1", xy$cohort == "Wave 1", "!=")
border <- xy$code[apply(ifelse(other_group, km, Inf), 1, min) < 10]

holidays <- ps |> filter(long_weekend) |> distinct(date) |> pull(date)
bal <- ps |> filter(balanced)
cat("Stations:", n_distinct(bal$code), "(", n_distinct(bal$code[bal$july]), "in July counties ) | counties:",
    n_distinct(bal$county), "| border stations in the sample:", sum(unique(bal$code) %in% border),
    "| storm county-days in the windows:", nrow(distinct(filter(bal, storm, month(date) %in% 5:9), county, date)), "\n")

# 2. Helpers -----------------------------------------------------------------------------------------
# Station-days in the before window (May-June) and an after window, with the treatment terms
ddd_data <- function(dat = bal, years = c(base_years, 2023), window = c("07-01", "09-30")) {
  dat |>
    filter(year %in% years,
           (md >= "05-01" & md <= "06-30") | (md >= window[1] & md <= window[2])) |>
    mutate(after = md >= window[1], D = as.integer(july & after), D23 = D * (year == 2023))
}

# Wild cluster bootstrap by county for the D23 coefficient, weighted or not, with the null imposed
# (WCR; MacKinnon, Nielsen and Webb 2023). The fixed effects are partialled out once. Each draw
# multiplies a whole county's residuals by a random Webb weight and re-demeans them (the date effects
# cross counties). Draws run in blocks of columns, so one demean() call handles many draws.
# The bootstrap sample under the null "effect = d0" is Y0 + d0 * Y1, so one set of draws gives the
# p-value for any d0 (Roodman et al. 2019). The 95% interval is every d0 with p > 0.05. The smallest
# detectable effect is the true effect at which the 5% test rejects in 80% of the no-effect bootstrap
# samples shifted by that effect: about (bootstrap critical value + 0.84) standard errors (Bloom 1995).
# Written by hand because fwildclusterboot is no longer on CRAN.
wild_boot <- function(d, weighted, weather = TRUE, B = B_check, block = 100) {
  rhs <- c("D", "D23", if (weather) c("rain_bin", "gust_bin"))
  d <- as.data.frame(d)
  d <- d[complete.cases(d[, c("y", rhs)]), ]
  X <- model.matrix(reformulate(rhs), d)[, -1, drop = FALSE]
  fe <- data.frame(code_yr = paste(d$code, d$year), date = as.character(d$date))
  om <- if (weighted) d$w else rep(1, nrow(d))
  Xd <- demean(X, f = fe, weights = om, as.matrix = TRUE)
  yd <- demean(d$y, f = fe, weights = om, as.matrix = TRUE)[, 1]
  Xd <- Xd[, colSums(abs(Xd)) > 1e-8, drop = FALSE]        # drop bins absorbed by the fixed effects
  j <- which(colnames(Xd) == "D23")
  A <- solve(crossprod(Xd * om, Xd))
  a <- om * drop(Xd %*% A[, j])                            # the D23 estimate is sum(a * y)
  g <- match(d$county, unique(d$county))
  se_of <- \(U) sqrt(colSums(rowsum(a * U, g)^2))          # clustered SE for each column of residuals
  b_hat <- drop(A %*% crossprod(Xd * om, yd))
  fit_u <- drop(Xd %*% b_hat)
  u_u <- yd - fit_u
  se_hat <- se_of(matrix(u_u))
  Xr <- Xd[, -j, drop = FALSE]
  fit_r <- drop(Xr %*% solve(crossprod(Xr * om, Xr), crossprod(Xr * om, yd)))
  u_r <- yd - fit_r
  m <- Xd[, j] - drop(Xr %*% solve(crossprod(Xr * om, Xr), crossprod(Xr * om, Xd[, j])))
  webb <- c(-sqrt(1.5), -1, -sqrt(0.5), sqrt(0.5), 1, sqrt(1.5))
  b0 <- b1 <- c(); S0 <- S1 <- NULL
  for (k in split(seq_len(B), ceiling(seq_len(B) / block))) {
    V <- matrix(sample(webb, max(g) * length(k), replace = TRUE), max(g))[g, , drop = FALSE]
    Y0 <- fit_r + demean(V * u_r, f = fe, weights = om, as.matrix = TRUE)
    Y1 <- m - demean(V * m, f = fe, weights = om, as.matrix = TRUE)
    B0 <- A %*% crossprod(Xd * om, Y0); B1 <- A %*% crossprod(Xd * om, Y1)
    b0 <- c(b0, B0[j, ]); b1 <- c(b1, B1[j, ])
    S0 <- cbind(S0, rowsum(a * (Y0 - Xd %*% B0), g)); S1 <- cbind(S1, rowsum(a * (Y1 - Xd %*% B1), g))
  }
  b <- b_hat[j]
  t_star <- \(d0, center = d0) (b0 + d0 * b1 - center) / sqrt(colSums((S0 + d0 * S1)^2))
  p_at <- \(d0) mean(abs(t_star(d0)) >= abs((b - d0) / se_hat))
  crit <- quantile(abs(t_star(0)), 0.95, names = FALSE)
  power_at <- \(d1) mean(abs((b0 + d1) / sqrt(colSums(S0^2))) >= crit)   # no-effect draws shifted by d1
  bisect <- function(f, inside, outside) {      # f(inside) is TRUE, f(outside) is FALSE
    for (i in 1:40) { mid <- (inside + outside) / 2; if (f(mid)) inside <- mid else outside <- mid }
    inside
  }
  list(b = b, p = p_at(0),
       lo = bisect(\(d0) p_at(d0) > 0.05, b, b - 20 * se_hat),
       hi = bisect(\(d0) p_at(d0) > 0.05, b, b + 20 * se_hat),
       mde = bisect(\(d1) power_at(d1) < 0.8, 0, 20 * se_hat),
       se = se_hat, n = nrow(d), G = max(g))
}

res <- list()
add <- function(part, estimand, spec, b, lo, hi, p, inference, n_obs = NA, stations = NA) {
  res[[length(res) + 1]] <<- tibble(part, estimand, spec, estimate = b, pct = pct(b), lo_pct = pct(lo),
                                    hi_pct = pct(hi), p, inference, n_obs, stations)
}
estimands <- c(weighted = "Weighted by station size", typical = "Typical station")
run <- function(spec, d, weather = TRUE, B = B_check) {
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

# 3. H1: main estimates ------------------------------------------------------------------------------
main_d <- ddd_data()
t0 <- Sys.time()
main_wb <- run("Main: 2023 minus 2017-2019, rain and wind controls", main_d, B = B_main)
cat(sprintf("Main estimates: %.0f s\n", as.numeric(difftime(Sys.time(), t0, units = "secs"))))
fit_w <- feols(y ~ D + D23 + rain_bin + gust_bin | code^year + date, main_d, weights = ~w, cluster = ~county)
cat("Check: fixest gives the same weighted estimate:", round(coef(fit_w)[["D23"]], 6), "\n")

# Change in total entries: Poisson regression on entries (Santos Silva and Tenreyro 2006), with a
# jackknife by county (CV3) and t critical values with 18 degrees of freedom.
pois <- \(d) fepois(entries ~ D + D23 + rain_bin + gust_bin | code^year + date, d)
fit_pois <- pois(main_d)
b_pois <- coef(fit_pois)[["D23"]]
county_list <- unique(main_d$county)
b_jack <- map_dbl(county_list, \(cn) coef(pois(filter(main_d, county != cn)))[["D23"]])
G <- length(county_list)
se_pois <- sqrt((G - 1) / G * sum((b_jack - b_pois)^2))
t_crit <- qt(0.975, G - 1)
add("H1", "Total entries", "Main: 2023 minus 2017-2019, rain and wind controls (Poisson)", b_pois,
    b_pois - t_crit * se_pois, b_pois + t_crit * se_pois, 2 * pt(-abs(b_pois / se_pois), G - 1),
    sprintf("Poisson; jackknife by county (CV3), t with %d df", G - 1), nobs(fit_pois), n_distinct(main_d$code))
tibble(county = county_list, pct_without = pct(b_jack)) |>
  write_csv(file.path(paths$tab, "poisson_leave_one_county_out.csv"))

main <- bind_rows(res)
hi_total <- main$hi_pct[main$estimand == "Total entries"]
tibble(estimand = main$estimand,
       se = c(map_dbl(main_wb, "se"), se_pois),
       mde_pct = c(pct(map_dbl(main_wb, "mde")), pct((t_crit + qnorm(0.8)) * se_pois)),
       largest_effect_allowed_pct = main$hi_pct,
       # If TPASS added at most this share of total entries, and 25% of TRA trips were made with a pass
       # (IOT 2026, Table 6.1: September 2023), at least this share of pass trips would have happened anyway.
       pass_trips_anyway_min = 1 - (hi_total / (100 + hi_total)) / 0.25) |>
  write_csv(file.path(paths$tab, "precision.csv"))

# 4. H1: checks (analysis_plan.md, checks 1-12) ---------------------------------------------------------
for (yr in base_years) run(paste("Only", yr, "as the year without TPASS"), ddd_data(years = c(yr, 2023)))
run("Without rain and wind controls", main_d, weather = FALSE)
run("Without holiday long weekends", main_d |> filter(!long_weekend))
run("Workdays only", main_d |> filter(!day_off))
run("Days off only", main_d |> filter(day_off))
run("After window Jul 1 - Aug 27 (1280 pass still valid)", ddd_data(window = c("07-01", "08-27")))
run("After window Aug 28 - Sep 30, without Yilan", ddd_data(window = c("08-28", "09-30")) |> filter(county != "Yilan County"))
for (r in c("North", "Central", "South")) {
  run(paste("July counties in the", r, "region only"), main_d |> filter(!july | region == r))
}
run("Without Kaohsiung (city pass from Apr 27, 2023)", main_d |> filter(county != "Kaohsiung City"))
run("Without Yilan (bus-only pass from Aug 28, 2023)", main_d |> filter(county != "Yilan County"))
run("Without the east coast (Yilan, Hualien, Taitung)",
    main_d |> filter(!county %in% c("Yilan County", "Hualien County", "Taitung County")))
run("Without stations within 10 km of the other group", main_d |> filter(!code %in% border))
run("Without storm days (gusts of 88 km/h or more in the county)", main_d |> filter(!storm))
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

# 6. Weekly event study for the headline, and HonestDiD (check 13) -----------------------------------------
es_d <- bal |>
  filter(year %in% c(base_years, 2023), !long_weekend) |>
  mutate(ew = as.integer(date - as.IDate(paste0(year, "-07-01"))) %/% 7) |>
  filter(ew >= -8, ew <= 12) |>
  mutate(tr = as.integer(july), tr23 = tr * (year == 2023))
fit_es <- feols(y ~ i(ew, tr, ref = -1) + i(ew, tr23, ref = -1) + rain_bin + gust_bin | code^year + date,
                data = es_d, weights = ~w, cluster = ~code)
idx <- grep(":tr23$", names(coef(fit_es)))
ew_of <- as.integer(str_match(names(coef(fit_es))[idx], "ew::(-?\\d+):tr23")[, 2])
ord <- order(ew_of); idx <- idx[ord]; ew_of <- ew_of[ord]
beta <- coef(fit_es)[idx]; sigma <- vcov(fit_es)[idx, idx]
n_pre <- sum(ew_of < 0); n_post <- sum(ew_of >= 0)
tibble(ew = ew_of, b = beta, se = sqrt(diag(sigma))) |>
  bind_rows(tibble(ew = -1L, b = 0, se = 0)) |>
  arrange(ew) |>
  mutate(pct = pct(b), lo = pct(b - 1.96 * se), hi = pct(b + 1.96 * se)) |>
  write_csv(file.path(paths$tab, "event_study_ddd.csv"))
pre_wald <- wald(fit_es, keep = "^ew::-[0-9]+:tr23$", print = FALSE)
avg_post <- mean(beta[ew_of >= 0]); se_avg <- sqrt(sum(sigma[ew_of >= 0, ew_of >= 0])) / n_post
es_inf <- "event study, SEs clustered by station"
add("H1", estimands[["weighted"]], "Event study: average of weeks 0-12", avg_post, avg_post - 1.96 * se_avg,
    avg_post + 1.96 * se_avg, NA, es_inf, nobs(fit_es), n_distinct(es_d$code))
add("H1", estimands[["weighted"]], sprintf("Event study: joint test that the %d weeks before July 1 are zero", n_pre),
    NA, NA, NA, pre_wald$p, sprintf("Wald F = %.2f", pre_wald$stat))

if (requireNamespace("HonestDiD", quietly = TRUE)) {
  l_avg <- rep(1 / n_post, n_post)
  orig <- HonestDiD::constructOriginalCS(betahat = beta, sigma = sigma, numPrePeriods = n_pre,
                                         numPostPeriods = n_post, l_vec = l_avg)
  sd_res <- HonestDiD::createSensitivityResults(betahat = beta, sigma = sigma, numPrePeriods = n_pre,
                                                numPostPeriods = n_post, Mvec = c(0, 0.0005, 0.001), l_vec = l_avg)
  honest <- bind_rows(tibble(M = NA_real_, lb = orig$lb, ub = orig$ub, restriction = "parallel trends hold"),
                      tibble(M = sd_res$M, lb = sd_res$lb, ub = sd_res$ub, restriction = "smoothness")) |>
    mutate(across(c(M, lb, ub), as.numeric), lo_pct = pct(lb), hi_pct = pct(ub))
  write_csv(honest, file.path(paths$tab, "honestdid.csv"))
  for (i in seq_len(nrow(honest))) {
    lab <- if (is.na(honest$M[i])) "HonestDiD: parallel trends hold" else
      paste0("HonestDiD: the pre-trend may bend ", 100 * honest$M[i], " pp per week")
    add("H1", estimands[["weighted"]], paste0(lab, " (weeks 0-12)"), avg_post, honest$lb[i], honest$ub[i], NA,
        "Rambachan & Roth (2023)")
  }
} else message("HonestDiD is not installed: the sensitivity check is skipped (install.packages(\"HonestDiD\")).")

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

# 8. Savings dose among July-county stations (check 14) ----------------------------------------------------
dose_d <- bal |>
  filter(july, year %in% c(base_years, 2023), md >= "05-01", md <= "12-22") |>
  mutate(D = as.integer(md >= "07-01"), D23 = D * (year == 2023), sav = savings / 1000,
         D_sav = D * sav, D23_sav = D23 * sav)
fit_dose <- feols(y ~ D_sav + D23_sav + rain_bin + gust_bin | code^year + region^date, data = dose_d, cluster = ~code)
ct <- coeftable(fit_dose)["D23_sav", ]
add("H1", estimands[["typical"]], "Savings dose: per NT$1,000 a month saved (July counties, May-Dec)",
    ct[[1]], ct[[1]] - 1.96 * ct[[2]], ct[[1]] + 1.96 * ct[[2]], ct[[4]], "SEs clustered by station",
    nobs(fit_dose), n_distinct(dose_d$code))

# 9. Save every estimate --------------------------------------------------------------------------------
results <- bind_rows(res) |>
  mutate(estimate = round(estimate, 4), across(c(pct, lo_pct, hi_pct), \(v) round(v, 1)), p = signif(p, 3))
print(results |> select(estimand, spec, pct, lo_pct, hi_pct, p), n = Inf, width = Inf)
write_csv(results, file.path(paths$tab, "results.csv"))
