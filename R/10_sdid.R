# Check 18 (analysis_plan.md, spec v4 section 2): synthetic difference-in-differences on the spring
# 2023 path. Is the July counties' summer gain larger than their spring 2023 path predicts?
#
# Panel: the 19 counties by week, from the Monday nearest March 6 for 30 weeks (to October 1, 2023).
# Outcome: log of the week's total entries at the county's sample stations in 2023, minus the mean of
# the same week in 2017, 2018 and 2019. Pre-period: March 6 to June 18, 2023; post-period: July 3 to
# October 1. Left out: the weeks of June 19-25 (2023 Dragon Boat holiday) and June 26-July 2 (July 1-2
# are TPASS days), and every week with a long weekend in any of the four years (spec v4, revised after
# the review). Treated: the 11 July counties; donors: the 8 later counties.
# Estimators (Arkhangelsky, Athey, Hirshberg, Imbens and Wager 2021): synthetic DiD with their
# regularized unit weights and time weights, synthetic control, plain DiD, and DiD with each county's
# linear pre-period trend carried forward; each with the jackknife over counties (their Algorithm 3,
# weights held fixed). The weights are solved with two solvers, which must agree.
# Needs: data/station_day.csv.gz and data/stations.csv (03_build_panel.R), data/controls/calendar.csv (02).
# Output: output/tables/sdid.csv, output/tables/sdid_weights.csv

source("R/00_setup.R")
suppressPackageStartupMessages(library(CVXR))

# 1. County-week panel ---------------------------------------------------------------------------------
stations <- read_csv(file.path(paths$data, "stations.csv"), col_types = cols(code = "c"), show_col_types = FALSE) |>
  filter(balanced)
first_monday <- c("2017" = "2017-03-06", "2018" = "2018-03-05", "2019" = "2019-03-04", "2023" = "2023-03-06")
weekly <- read_csv(file.path(paths$data, "station_day.csv.gz"), col_types = cols(code = "c", date = "D", .default = "d"),
                   col_select = c(code, date, entries)) |>
  filter(code %in% stations$code, year(date) %in% c(2017:2019, 2023), !is.na(entries)) |>
  mutate(year = year(date), week = as.integer(date - as.Date(first_monday[as.character(year)])) %/% 7L) |>
  filter(week >= 0, week < 30) |>
  left_join(stations |> select(code, county, cohort), by = "code") |>
  group_by(county, cohort, year, week) |>
  summarise(y = log(sum(entries)), .groups = "drop")
panel <- weekly |>
  mutate(base = year != 2023) |>
  group_by(county, cohort, week) |>
  summarise(y = y[!base] - mean(y[base]), .groups = "drop") |>
  mutate(treated = cohort == "Wave 1")
# Weeks to use: drop June 19-25 and June 26-July 2 (weeks 15 and 16) and any week with a long weekend
calendar <- read_csv(file.path(paths$data, "controls", "calendar.csv"), show_col_types = FALSE) |>
  filter(year(date) %in% c(2017:2019, 2023), long_weekend) |>
  mutate(week = as.integer(date - as.Date(first_monday[as.character(year(date))])) %/% 7L) |>
  filter(week >= 0, week < 30)
holiday_weeks <- sort(unique(calendar$week))
pre_weeks <- setdiff(0:14, holiday_weeks); post_weeks <- setdiff(17:29, holiday_weeks)
cat("Weeks with a long weekend in some year:", paste(holiday_weeks, collapse = " "), "| pre weeks:", length(pre_weeks),
    "| post weeks:", length(post_weeks), "
")
panel <- panel |> filter(week %in% c(pre_weeks, post_weeks))
Y <- panel |> arrange(treated, county, week) |>
  pivot_wider(id_cols = c(county, treated), names_from = week, values_from = y)
treated <- Y$treated
Ym <- as.matrix(Y[, -(1:2)])
rownames(Ym) <- Y$county
T_pre <- length(pre_weeks); T_post <- length(post_weeks)
stopifnot(ncol(Ym) == T_pre + T_post, !anyNA(Ym))
N_co <- sum(!treated); N_tr <- sum(treated)

# 2. Weights and estimators ------------------------------------------------------------------------------
pre <- 1:T_pre; post <- T_pre + 1:T_post
solve_simplex <- function(A, b, ridge = 0, intercept = TRUE, solver = "OSQP") {
  # min ||w0 + A w - b||^2 + ridge ||w||^2 subject to w >= 0, sum(w) = 1 (w0 = 0 without an intercept)
  w <- Variable(ncol(A))
  fit <- if (intercept) { w0 <- Variable(1); w0 + A %*% w } else A %*% w
  sol <- solve(Problem(Minimize(sum_squares(fit - b) + ridge * sum_squares(w)), list(w >= 0, sum(w) == 1)), solver = solver)
  pmax(as.vector(sol$getValue(w)), 0) |> (\(v) v / sum(v))()
}
simplex_ls <- function(...) {                      # solved twice, with two solvers that must agree
  a <- solve_simplex(..., solver = "OSQP"); b <- solve_simplex(..., solver = "ECOS")
  if (max(abs(a - b)) > 1e-4) stop("The two solvers disagree on the weights: ", signif(max(abs(a - b)), 3))
  a
}
sc_weights <- function(A, b) simplex_ls(A, b, intercept = FALSE)
sigma <- sd(as.vector(apply(Ym[!treated, pre, drop = FALSE], 1, diff)))
zeta <- (N_tr * T_post)^(1 / 4) * sigma
y_tr <- colMeans(Ym[treated, , drop = FALSE])
omega <- simplex_ls(t(Ym[!treated, pre]), y_tr[pre], ridge = zeta^2 * T_pre)
lambda <- simplex_ls(Ym[!treated, pre], rowMeans(Ym[!treated, post, drop = FALSE]), ridge = (1e-6 * sigma)^2 * N_co)
omega_sc <- sc_weights(t(Ym[!treated, pre]), y_tr[pre])

# The estimate for given control weights (om) and pre-period weights (la)
estimate <- function(M, tr, om, la) {
  yt <- colMeans(M[tr, , drop = FALSE]); yc <- M[!tr, , drop = FALSE]
  (mean(yt[post]) - sum(la * yt[pre])) - sum(om * (rowMeans(yc[, post, drop = FALSE]) - yc[, pre, drop = FALSE] %*% la))
}
sc_estimate <- function(M, tr, om) {
  yt <- colMeans(M[tr, , drop = FALSE]); yc <- M[!tr, , drop = FALSE]
  mean(yt[post]) - sum(om * rowMeans(yc[, post, drop = FALSE]))
}
equal_pre <- rep(1 / T_pre, T_pre)
# DiD with each county's linear pre-period trend carried into the post-period
trend_estimate <- function(M, tr, om) {
  wk <- as.numeric(colnames(M))
  gap <- apply(M, 1, \(y) { f <- lm.fit(cbind(1, wk[pre]), y[pre]); mean(y[post] - cbind(1, wk[post]) %*% f$coefficients) })
  mean(gap[tr]) - sum(om * gap[!tr])
}
fits <- list(
  "Synthetic DiD" = list(f = \(M, tr, om) estimate(M, tr, om, lambda), om = omega),
  "Synthetic control" = list(f = \(M, tr, om) sc_estimate(M, tr, om), om = omega_sc),
  "Difference-in-differences" = list(f = \(M, tr, om) estimate(M, tr, om, equal_pre), om = rep(1 / N_co, N_co)),
  "DiD with linear pre-period trends" = list(f = trend_estimate, om = rep(1 / N_co, N_co)))

# Jackknife over counties with the weights held fixed (control weights renormalized when a donor is out)
jackknife <- function(fit) {
  b <- fit$f(Ym, treated, fit$om)
  co_names <- rownames(Ym)[!treated]
  b_jack <- map_dbl(seq_len(nrow(Ym)), \(i) {
    keep <- setdiff(seq_len(nrow(Ym)), i)
    om <- fit$om
    if (!treated[i]) { om <- om[co_names != rownames(Ym)[i]]; if (sum(om) == 0) return(NA_real_); om <- om / sum(om) }
    fit$f(Ym[keep, , drop = FALSE], treated[keep], om)
  })
  n <- sum(!is.na(b_jack))
  c(b = b, se = sqrt((n - 1) / n * sum((b_jack - mean(b_jack, na.rm = TRUE))^2, na.rm = TRUE)))
}
res <- imap_dfr(fits, \(fit, name) {
  jk <- jackknife(fit)
  tibble(estimator = name, estimate = jk[["b"]], se = jk[["se"]], pct = pct(jk[["b"]]),
         lo_pct = pct(jk[["b"]] - 1.96 * jk[["se"]]), hi_pct = pct(jk[["b"]] + 1.96 * jk[["se"]]),
         p = 2 * pnorm(-abs(jk[["b"]] / jk[["se"]])))
}) |>
  mutate(inference = "jackknife over counties, weights fixed (Arkhangelsky et al. 2021, Algorithm 3)",
         counties_treated = N_tr, counties_control = N_co, weeks_pre = T_pre, weeks_post = T_post)
write_csv(res, file.path(paths$tab, "sdid.csv"))
bind_rows(tibble(kind = "unit (synthetic DiD)", name = rownames(Ym)[!treated], weight = omega),
          tibble(kind = "unit (synthetic control)", name = rownames(Ym)[!treated], weight = omega_sc),
          tibble(kind = "pre-period week (synthetic DiD)", name = colnames(Ym)[pre], weight = lambda)) |>
  write_csv(file.path(paths$tab, "sdid_weights.csv"))
print(res, width = Inf)
cat("zeta =", round(zeta, 4), "| largest donor weight:", round(max(omega), 3), "| time weights on the last 4 pre weeks:",
    round(sum(lambda[(T_pre - 3):T_pre]), 3), "\n")
