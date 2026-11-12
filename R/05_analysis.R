# Analysis (spec v1, from the two pilots; the final spec is frozen before Milestone 4).
#
# H1. Did adding TRA to TPASS on Jul 1, 2023 raise TRA station entries?
#     Triple difference (DDD): wave-1 stations vs not-yet-covered stations, Jul-Sep vs May-Jun,
#     2023 minus the same dates in 2019 (a year without TPASS). Station x year and date fixed
#     effects, weather bins. Inference: a wild cluster bootstrap by county (19 counties).
# H2. Did some of the new TRA trips come from the Taipei MRT? Between Nangang, Songshan, Taipei
#     Main and Banqiao, TRA is faster than the MRT, so pass holders could switch.
#
# Needs: data/station_day.csv.gz, data/stations.csv (04_build_panel.R), data/mrt/ (03_download_mrt.R).
#        HonestDiD for the pre-trend sensitivity (skipped with a message if it is not installed).
# Output: output/tables/*.csv (results and the data behind the figures)

source("R/00_setup.R")
set.seed(20230701)

# 1. Data -------------------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE)
ps <- read_csv(file.path(paths$data, "station_day.csv.gz"),
               col_types = cols(code = "c", date = "D", entries = "i", day_off = "l",
                                long_weekend = "l", .default = "d")) |>
  mutate(date = as.IDate(date), year = year(date), y = log(entries + 1),
         rain_bin = cut(rain_mm, c(-Inf, 10, 40, 80, 200, Inf), right = FALSE,
                        labels = c("rain <10", "rain 10-40", "rain 40-80", "rain 80-200", "rain 200+")),
         gust_bin = cut(gust_kmh, c(-Inf, 60, 90, Inf), right = FALSE,
                        labels = c("gust <60", "gust 60-90", "gust 90+"))) |>
  inner_join(stations |> select(code, name_en, name_zh, county, region, cohort, savings), by = "code")
holidays <- ps |> filter(long_weekend) |> distinct(date) |> pull(date)
cat("Stations:", n_distinct(ps$code), "| counties:", n_distinct(ps$county), "\n")

# 2. Helpers --------------------------------------------------------------------------------------
dd_data <- function(dat, treat, ctrl, start, end, post) {
  dat |>
    filter(cohort %in% c(treat, ctrl), date >= as.IDate(start), date <= as.IDate(end)) |>
    mutate(D = as.integer(cohort == treat & date >= as.IDate(post)))
}
stack_years <- function(d23, dbase) {
  bind_rows(d23 |> mutate(yr = 2023), dbase |> mutate(yr = year(min(dbase$date)))) |>
    mutate(D23 = D * (yr == 2023))
}
ddd_fit <- function(d23, dbase, cl = ~code, weather = TRUE) {
  f <- if (weather) y ~ D + D23 + rain_bin + gust_bin | code^yr + date else y ~ D + D23 | code^yr + date
  feols(f, data = stack_years(d23, dbase), cluster = cl)
}
w1 <- function(dat, yr, end = "-09-30") dd_data(dat, "Wave 1", c("Wave 2", "Later"),
                                                 paste0(yr, "-05-01"), paste0(yr, end), paste0(yr, "-07-01"))
n_st <- \(d) n_distinct(d$code)

res <- list()
add <- function(part, spec, b, se = NA_real_, lo = b - 1.96 * se, hi = b + 1.96 * se, p = NA_real_,
                inference = "", n_obs = NA_integer_, units = NA_integer_) {
  res[[length(res) + 1]] <<- tibble(part = part, spec = spec, estimate = b, se = se,
                                    pct = pct(b), lo_pct = pct(lo), hi_pct = pct(hi), p = p,
                                    inference = inference, n_obs = n_obs, units = units)
}
add_fit <- function(part, spec, fit, term, units, inference = "SEs clustered by station") {
  ct <- coeftable(fit)
  add(part, spec, ct[term, 1], ct[term, 2], p = ct[term, 4], inference = inference,
      n_obs = nobs(fit), units = units)
}

# 3. H1: the main estimate ------------------------------------------------------------------------
d23 <- w1(ps, 2023); d19 <- w1(ps, 2019)
fit_main <- ddd_fit(d23, d19)
add_fit("H1", "Main: DDD, 2023 minus 2019, weather", fit_main, "D23", n_st(d23))
add_fit("H1", "Main, SEs clustered by county", ddd_fit(d23, d19, cl = ~county), "D23", n_st(d23),
        "SEs clustered by county")

# Wild cluster bootstrap by county. With 19 counties, ordinary clustered SEs are unreliable
# (MacKinnon, Nielsen & Webb 2023). Fixed effects are partialled out once; each draw multiplies a
# whole county's residuals by a random Webb weight. p-value: restricted bootstrap (no effect);
# 95% CI: unrestricted percentile-t. Written by hand because fwildclusterboot left CRAN.
wild_boot <- function(dat, rhs, term, fe, cluster, B = 1999) {
  dat <- as.data.frame(dat)
  dat <- dat[complete.cases(dat[, c("y", all.vars(reformulate(rhs)), fe, cluster)]), ]
  X <- model.matrix(reformulate(rhs), dat)[, -1, drop = FALSE]
  f <- dat[fe]
  Xd <- demean(X, f = f, as.matrix = TRUE)
  yd <- demean(dat$y, f = f, as.matrix = TRUE)[, 1]
  Xd <- Xd[, colSums(abs(Xd)) > 1e-8, drop = FALSE]        # drop dummies absorbed by the FE
  j <- which(colnames(Xd) == term)
  XtXi <- solve(crossprod(Xd))
  g <- match(dat[[cluster]], unique(dat[[cluster]]))
  se_j <- function(u) sqrt((XtXi %*% crossprod(rowsum(Xd * u, g)) %*% XtXi)[j, j])
  b_hat <- drop(XtXi %*% crossprod(Xd, yd))
  fit_u <- drop(Xd %*% b_hat); u_hat <- yd - fit_u
  se_hat <- se_j(u_hat)
  Xr <- Xd[, -j, drop = FALSE]
  fit_r <- drop(Xr %*% solve(crossprod(Xr), crossprod(Xr, yd))); u_r <- yd - fit_r
  webb <- c(-sqrt(1.5), -1, -sqrt(0.5), sqrt(0.5), 1, sqrt(1.5))
  t_r <- t_u <- numeric(B)
  for (b in seq_len(B)) {
    v <- sample(webb, max(g), replace = TRUE)[g]
    ys <- fit_r + demean(v * u_r, f = f, as.matrix = TRUE)[, 1]   # re-demean: date FE cross counties
    bs <- drop(XtXi %*% crossprod(Xd, ys))
    t_r[b] <- bs[j] / se_j(ys - drop(Xd %*% bs))
    ys <- fit_u + demean(v * u_hat, f = f, as.matrix = TRUE)[, 1]
    bs <- drop(XtXi %*% crossprod(Xd, ys))
    t_u[b] <- (bs[j] - b_hat[j]) / se_j(ys - drop(Xd %*% bs))
  }
  q <- quantile(t_u, c(0.975, 0.025), names = FALSE)
  list(b = b_hat[j], p = mean(abs(t_r) >= abs(b_hat[j] / se_hat)),
       lo = b_hat[j] - q[1] * se_hat, hi = b_hat[j] - q[2] * se_hat, G = max(g), n = nrow(dat))
}
main_dat <- stack_years(d23, d19) |> mutate(code_yr = paste(code, yr), date_f = as.character(date))
t0 <- Sys.time()
wb <- wild_boot(main_dat, "D + D23 + rain_bin + gust_bin", "D23", c("code_yr", "date_f"), "county")
cat(sprintf("Wild bootstrap: b = %.4f (fixest %.4f), %d counties, %.0f s\n", wb$b, coef(fit_main)[["D23"]],
            wb$G, as.numeric(difftime(Sys.time(), t0, units = "secs"))))
add("H1", "Main, wild cluster bootstrap by county (headline)", wb$b, lo = wb$lo, hi = wb$hi, p = wb$p,
    inference = "wild cluster bootstrap by county (Webb weights, 1,999 draws)", n_obs = wb$n, units = n_st(d23))

# Precision: the smallest effect the design would detect 80% of the time with a 5% test
se_station <- coeftable(fit_main)["D23", 2]
se_boot <- (wb$hi - wb$lo) / (2 * 1.96)
tibble(inference = c("SEs clustered by station", "wild cluster bootstrap by county"),
       se = c(se_station, se_boot), mde_pct = pct(2.8 * c(se_station, se_boot)),
       largest_effect_ruled_out_pct = c(pct(coef(fit_main)[["D23"]] + 1.96 * se_station), pct(wb$hi))) |>
  write_csv(file.path(paths$tab, "precision.csv"))

# Checks on the comparison and the timing
nok <- \(d) d |> filter(county != "Kaohsiung City")
add_fit("H1", "Without Kaohsiung (city pass from Apr 27, 2023)", ddd_fit(nok(d23), nok(d19)), "D23", n_st(nok(d23)))
noy <- \(d) d |> filter(county != "Yilan County")
add_fit("H1", "Without Yilan (bus-only pass from Aug 28, 2023)", ddd_fit(noy(d23), noy(d19)), "D23", n_st(noy(d23)))
a <- w1(ps, 2023, "-08-27"); b <- w1(ps, 2019, "-08-27")
add_fit("H1", "Post period Jul 1 - Aug 27 (before Yilan's bus pass and the 1280 expiry)", ddd_fit(a, b), "D23", n_st(a))
a <- d23 |> filter(!date %in% holidays); b <- d19 |> filter(!date %in% holidays)
add_fit("H1", "No holiday long weekends", ddd_fit(a, b), "D23", n_st(a))
wk <- \(d) d |> filter(!wday(date) %in% c(1, 7), !day_off)
add_fit("H1", "Workdays only (commuters)", ddd_fit(wk(d23), wk(d19)), "D23", n_st(d23))
we <- \(d) d |> filter(day_off)
add_fit("H1", "Days off only (leisure)", ddd_fit(we(d23), we(d19)), "D23", n_st(d23))

# 4. Comparisons from naive to causal (the "ladder" figure) ------------------------------------------
lad <- list()
lad_add <- function(step, label, fit, term) {
  ct <- coeftable(fit)
  lad[[length(lad) + 1]] <<- tibble(step = step, label = label, b = ct[term, 1], se = ct[term, 2])
}
w1_st <- ps |> filter(cohort == "Wave 1")
yoy <- w1_st |> filter(year %in% c(2022, 2023), month(date) %in% 7:9) |> mutate(post = as.integer(year == 2023))
lad_add(1, "Before-after: Jul-Sep 2023 vs. Jul-Sep 2022", feols(y ~ post | code, yoy, cluster = ~code), "post")
pp <- w1_st |> filter(year == 2023, month(date) %in% 5:9) |> mutate(post = as.integer(month(date) >= 7))
lad_add(2, "Before-after: Jul-Sep vs. May-Jun 2023", feols(y ~ post | code, pp, cluster = ~code), "post")
lad_add(3, "Difference-in-differences, 2023", feols(y ~ D | code + date, d23, cluster = ~code), "D")
lad_add(4, "Same comparison in 2019 (no TPASS)", feols(y ~ D | code + date, d19, cluster = ~code), "D")
lad_add(5, "Triple difference: 2023 minus 2019, weather", fit_main, "D23")
bind_rows(lad) |>
  mutate(pct = pct(b), lo = pct(b - 1.96 * se), hi = pct(b + 1.96 * se)) |>
  bind_rows(tibble(step = 6, label = "Triple difference, county wild bootstrap", b = wb$b, se = NA,
                   pct = pct(wb$b), lo = pct(wb$lo), hi = pct(wb$hi))) |>
  write_csv(file.path(paths$tab, "ladder.csv"))

# 5. Weekly event study of the triple difference + HonestDiD --------------------------------------
es_ddd <- function(dat, before = 8, after = 12) {
  mk <- function(yr) {
    L <- as.IDate(paste0(yr, "-07-01"))
    dat |>
      filter(date >= L - 7 * before, date <= L + 7 * (after + 1) - 1, !date %in% holidays) |>
      mutate(ew = as.integer(date - L) %/% 7, tr = as.integer(cohort == "Wave 1"), yr = yr)
  }
  d <- bind_rows(mk(2023), mk(2019)) |> mutate(tr23 = tr * (yr == 2023))
  feols(y ~ i(ew, tr, ref = -1) + i(ew, tr23, ref = -1) + rain_bin + gust_bin | code^yr + date,
        data = d, cluster = ~code)
}
fit_es <- es_ddd(ps)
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
pre_wald <- wald(fit_es, keep = "^ew::-[0-9]+:tr23$", print = FALSE)   # the pre-launch weeks only
avg_post <- mean(beta[ew_of >= 0]); se_avg <- sqrt(sum(sigma[ew_of >= 0, ew_of >= 0])) / n_post
add("H1", "Event-study average, weeks 0-12", avg_post, se_avg, n_obs = nobs(fit_es))
add("H1", sprintf("Joint test: the %d pre-launch weeks are all zero", n_pre), NA_real_, p = pre_wald$p,
    inference = sprintf("Wald F = %.2f", pre_wald$stat))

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
      paste0("HonestDiD: pre-trend may bend ", 100 * honest$M[i], " pp per week")
    add("H1", paste0(lab, " (weeks 0-12)"), avg_post, lo = honest$lb[i], hi = honest$ub[i],
        inference = "Rambachan & Roth (2023)")
  }
} else message("HonestDiD is not installed: the sensitivity check is skipped (install.packages(\"HonestDiD\")).")

# 6. Station-level changes: randomization inference and the savings dose -------------------------
# For each station: (mean log entries Jul-Sep minus May-Jun) in 2023, minus the same in 2019.
# The difference between wave-1 and comparison stations is a simple version of the triple difference
# (equal weight per station, no weather). Long weekends are dropped because they fall on different
# dates in the two years.
station_dd <- bind_rows(d23, d19) |>
  filter(!date %in% holidays) |>
  mutate(post = month(date) >= 7) |>
  group_by(code, county, cohort, savings, year, post) |>
  summarise(m = mean(y), .groups = "drop") |>
  pivot_wider(names_from = c(year, post), values_from = m, names_prefix = "m_") |>
  mutate(dd = (m_2023_TRUE - m_2023_FALSE) - (m_2019_TRUE - m_2019_FALSE)) |>
  filter(!is.na(dd))
write_csv(station_dd |> left_join(stations |> select(code, name_en, region), by = "code"),
          file.path(paths$tab, "station_dd.csv"))

# Randomization inference: every way to pick 11 of the 19 counties as "wave 1" (75,582 ways)
cty <- station_dd |> group_by(county, cohort) |> summarise(S = sum(dd), N = n(), .groups = "drop")
real_ri <- with(station_dd, mean(dd[cohort == "Wave 1"]) - mean(dd[cohort != "Wave 1"]))
combos <- combn(nrow(cty), sum(cty$cohort == "Wave 1"))
M <- matrix(0, nrow(cty), ncol(combos)); M[cbind(as.vector(combos), rep(seq_len(ncol(combos)), each = nrow(combos)))] <- 1
s_t <- drop(crossprod(M, cty$S)); n_t <- drop(crossprod(M, cty$N))
perm <- s_t / n_t - (sum(cty$S) - s_t) / (sum(cty$N) - n_t)
write_csv(tibble(estimate = round(perm, 6), pct = round(pct(perm), 4)), file.path(paths$tab, "randomization_inference.csv"))
add("H1", "Station means, every county assignment (randomization inference)", real_ri,
    p = mean(abs(perm) >= abs(real_ri) - 1e-12),
    inference = sprintf("%s assignments of 11 of 19 counties", format(length(perm), big.mark = ",")),
    units = nrow(station_dd))

# Savings dose within wave 1: same region and day, Jul-Dec (no untreated stations needed)
w1_only <- function(yr) ps |>
  filter(cohort == "Wave 1", date >= as.IDate(paste0(yr, "-05-01")), date <= as.IDate(paste0(yr, "-12-22"))) |>
  mutate(D = as.integer(date >= as.IDate(paste0(yr, "-07-01"))))
dw <- stack_years(w1_only(2023), w1_only(2019)) |>
  mutate(sav = savings / 1000, D_sav = D * sav, D23_sav = D23 * sav)
fit_dose <- feols(y ~ D_sav + D23_sav + rain_bin + gust_bin | code^yr + region^date, data = dw, cluster = ~code)
add_fit("H1", "Dose within wave 1: per NT$1,000/month saved (region x date FE, Jul-Dec)", fit_dose, "D23_sav",
        n_distinct(dw$code))

# 7. H2: Taipei MRT trips between the four stations TRA also serves ---------------------------------
od <- as.data.table(readRDS(file.path(paths$data, "mrt", "mrt_od_daily.rds")))
# Banqiao is "BL板橋" (Bannan line); "Y板橋" (Circular line, opened 2020) drops out with every
# other station that has no 2019 data.
clean_name <- \(x) str_replace_all(if_else(x == "BL板橋", "板橋", x), "臺", "台")
od[, `:=`(o = clean_name(o), d = clean_name(d))]
od <- od[o != d & ((date >= as.IDate("2019-05-01") & date <= as.IDate("2019-09-30")) |
                   (date >= as.IDate("2023-05-01") & date <= as.IDate("2023-09-30")))]
od <- od[, .(trips = sum(trips), peak = sum(peak)), by = .(date, o, d)]
od[, `:=`(yr = year(date), post = date >= as.IDate(paste0(year(date), "-07-01")), pair = paste(o, d, sep = ">"))]
four_mrt <- c(Nangang = "南港", Songshan = "松山", `Taipei Main` = "台北車站", Banqiao = "板橋")
days_needed <- uniqueN(od$date)
full <- od[, .N, by = pair][N == days_needed, pair]
vol <- od[yr == 2019 & !post, .(vol19 = mean(trips)), by = .(pair, o, d)]
pairs <- vol[pair %in% full & vol19 >= 20]                  # pairs with >= 20 trips/day in May-Jun 2019
pairs[, type := fcase(o %in% four_mrt & d %in% four_mrt, "corridor",
                      o %in% four_mrt | d %in% four_mrt, "touching", default = "other")]
od <- od[pair %in% pairs$pair][pairs[, .(pair, type)], on = "pair"]
od[, ly := log(trips + 1)]
n_corr <- sum(pairs$type == "corridor")
mb <- od[type != "touching"][, tr := as.integer(type == "corridor")][, `:=`(D = tr * post, D23 = tr * post * (yr == 2023))]
add_fit("H2", "MRT corridor pairs vs other pairs, 2023 minus 2019",
        feols(ly ~ D + D23 | pair^yr + date, data = mb, cluster = ~pair), "D23", n_corr, "SEs clustered by pair")

# Placebo corridors: the same calculation for 2,000 random sets of four busy MRT stations
pair_change <- function(v) {
  pc <- od[, .(m = mean(log(get(v) + 1)), s = sum(get(v))), by = .(pair, o, d, type, yr, post)]
  pc <- dcast(pc, pair + o + d + type ~ yr + post, value.var = c("m", "s"))
  pc[, dd := (m_2023_TRUE - m_2023_FALSE) - (m_2019_TRUE - m_2019_FALSE)]
}
pc <- pair_change("trips")
set_est <- function(tab, in_set, ctrl) {
  w <- \(rows, a, b) log(sum(tab[[a]][rows]) / sum(tab[[b]][rows]))
  sw <- \(rows) (w(rows, "s_2023_TRUE", "s_2023_FALSE") - w(rows, "s_2019_TRUE", "s_2019_FALSE"))
  c(equal = mean(tab$dd[in_set]) - mean(tab$dd[ctrl]), weighted = sw(in_set) - sw(ctrl))
}
touch <- \(st) pc$o %in% st | pc$d %in% st
inside <- \(st) pc$o %in% st & pc$d %in% st
busy <- od[yr == 2019 & !post, .(entries = sum(trips)), by = o][order(-entries)]
cand <- setdiff(head(busy$o, 44), four_mrt)[1:40]
plac_sets <- replicate(2000, sample(cand, 4), simplify = FALSE)
real_mrt <- set_est(pc, inside(four_mrt), !touch(four_mrt))
plac_mrt <- t(sapply(plac_sets, \(st) set_est(pc, inside(st), !touch(c(st, four_mrt)))))
add("H2", "MRT corridor, total trips: placebo-corridor inference", real_mrt[["weighted"]],
    lo = real_mrt[["weighted"]] - quantile(plac_mrt[, "weighted"], 0.975, names = FALSE),
    hi = real_mrt[["weighted"]] - quantile(plac_mrt[, "weighted"], 0.025, names = FALSE),
    p = mean(abs(plac_mrt[, "weighted"]) >= abs(real_mrt[["weighted"]])),
    inference = "2,000 placebo corridors (4 of 40 busy stations)", units = n_corr)

# Weekly gap between the corridor and the other pairs, 2023 minus 2019, with the placebo band
week_matrix <- function(dt, id) {
  dt <- dt[!date %in% holidays]
  dt[, ew := as.integer(date - as.IDate(paste0(yr, "-07-01"))) %/% 7]
  dt <- dt[ew >= -8 & ew <= 12]
  m <- map(c(`2019` = 2019, `2023` = 2023), \(y) {
    w <- dcast(dt[yr == y], as.formula(paste(id, "~ ew")), value.var = "n", fun.aggregate = sum)
    m <- as.matrix(w[, -1]); rownames(m) <- w[[id]]; m
  })
  m[["2023"]] <- m[["2023"]][rownames(m[["2019"]]), ]
  m
}
weekly_gap <- function(wk, set_rows, ctrl_rows) {
  g <- \(yr) {
    a <- log(colSums(wk[[yr]][set_rows, , drop = FALSE])) - log(colSums(wk[[yr]][ctrl_rows, , drop = FALSE]))
    a - mean(a[as.integer(names(a)) < 0])
  }
  g("2023") - g("2019")
}
mw <- week_matrix(od[, .(pair, date, yr, n = trips)], "pair")
pair_ids <- rownames(mw[["2019"]])
po <- pc$o[match(pair_ids, pc$pair)]; pd <- pc$d[match(pair_ids, pc$pair)]
in_w <- \(st) po %in% st & pd %in% st
touch_w <- \(st) po %in% st | pd %in% st
mrt_gap <- weekly_gap(mw, in_w(four_mrt), !touch_w(four_mrt))
mrt_band <- sapply(plac_sets, \(st) weekly_gap(mw, in_w(st), !touch_w(c(st, four_mrt))))
tibble(ew = as.integer(names(mrt_gap)), gap = pct(mrt_gap),
       lo = pct(apply(mrt_band, 1, quantile, 0.025)), hi = pct(apply(mrt_band, 1, quantile, 0.975))) |>
  write_csv(file.path(paths$tab, "mrt_weekly_gap.csv"))
corridor_per_day <- od[type == "corridor" & yr == 2023 & post, sum(trips)] / od[yr == 2023 & post, uniqueN(date)]
cat(sprintf("MRT corridor: %d pairs, %.0f trips/day in Jul-Sep 2023\n", n_corr, corridor_per_day))

# 8. Save the results table -----------------------------------------------------------------------------
results <- bind_rows(res) |>
  mutate(across(c(estimate, se), \(v) round(v, 4)), across(c(pct, lo_pct, hi_pct), \(v) round(v, 1)),
         p = signif(p, 3))
print(results, n = Inf, width = Inf)
write_csv(results, file.path(paths$tab, "results.csv"))
