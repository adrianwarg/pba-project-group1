# Wild cluster bootstrap for one coefficient, used by 07_income.R and 08_air_quality.R (spec v3).
# The same method as wild_boot() in 04_analysis.R, written for any outcome, regressors, fixed
# effects and clusters.
#
# The null is imposed (WCR; MacKinnon, Nielsen and Webb 2023). The fixed effects are partialled out
# once. Each draw multiplies a whole cluster's residuals by a random Webb weight and re-demeans them.
# The bootstrap sample under the null "coefficient = d0" is Y0 + d0 * Y1, so one set of draws gives
# the p-value for any d0 (Roodman et al. 2019). The 95% interval is every d0 with p > 0.05. The
# smallest detectable effect is the true effect at which the 5% test rejects in 80% of the
# no-effect bootstrap samples shifted by that effect (Bloom 1995).
#
# d        data frame
# y        name of the outcome column
# rhs      regressors (column names; factors become dummies), including target
# target   the coefficient to test
# fe       names of the fixed-effect columns (each is one set of dummies)
# cluster  name of the cluster column
# w        name of a weight column, or NULL for equal weights

library(fixest)

wild_boot_any <- function(d, y, rhs, target, fe, cluster, w = NULL, B = 9999, block = 100) {
  d <- as.data.frame(d)
  d <- d[complete.cases(d[, c(y, rhs, fe, cluster, w)]), ]
  X <- model.matrix(reformulate(rhs), d)[, -1, drop = FALSE]
  f <- as.data.frame(lapply(d[fe], as.character))
  om <- if (is.null(w)) rep(1, nrow(d)) else d[[w]]
  Xd <- demean(X, f = f, weights = om, as.matrix = TRUE)
  yd <- demean(d[[y]], f = f, weights = om, as.matrix = TRUE)[, 1]
  Xd <- Xd[, colSums(abs(Xd)) > 1e-8, drop = FALSE]        # drop dummies absorbed by the fixed effects
  j <- which(colnames(Xd) == target)
  if (length(j) != 1) stop("The target ", target, " is absorbed by the fixed effects")
  A <- solve(crossprod(Xd * om, Xd))
  a <- om * drop(Xd %*% A[, j])                            # the estimate is sum(a * y)
  g <- match(d[[cluster]], unique(d[[cluster]]))
  b_hat <- drop(A %*% crossprod(Xd * om, yd))
  se_hat <- sqrt(sum(rowsum(a * (yd - drop(Xd %*% b_hat)), g)^2))
  Xr <- Xd[, -j, drop = FALSE]
  Ar <- solve(crossprod(Xr * om, Xr))
  fit_r <- drop(Xr %*% (Ar %*% crossprod(Xr * om, yd)))
  u_r <- yd - fit_r
  m <- Xd[, j] - drop(Xr %*% (Ar %*% crossprod(Xr * om, Xd[, j])))
  webb <- c(-sqrt(1.5), -1, -sqrt(0.5), sqrt(0.5), 1, sqrt(1.5))
  b0 <- b1 <- c(); S0 <- S1 <- NULL
  for (k in split(seq_len(B), ceiling(seq_len(B) / block))) {
    V <- matrix(sample(webb, max(g) * length(k), replace = TRUE), max(g))[g, , drop = FALSE]
    Y0 <- fit_r + demean(V * u_r, f = f, weights = om, as.matrix = TRUE)
    Y1 <- m - demean(V * m, f = f, weights = om, as.matrix = TRUE)
    B0 <- A %*% crossprod(Xd * om, Y0); B1 <- A %*% crossprod(Xd * om, Y1)
    b0 <- c(b0, B0[j, ]); b1 <- c(b1, B1[j, ])
    S0 <- cbind(S0, rowsum(a * (Y0 - Xd %*% B0), g)); S1 <- cbind(S1, rowsum(a * (Y1 - Xd %*% B1), g))
  }
  b <- b_hat[j]
  t_star <- \(d0) (b0 + d0 * b1 - d0) / sqrt(colSums((S0 + d0 * S1)^2))
  p_at <- \(d0) mean(abs(t_star(d0)) >= abs((b - d0) / se_hat))
  crit <- quantile(abs(t_star(0)), 0.95, names = FALSE)
  power_at <- \(d1) mean(abs((b0 + d1) / sqrt(colSums(S0^2))) >= crit)   # no-effect draws shifted by d1
  bisect <- function(fn, inside, outside) {     # fn(inside) is TRUE, fn(outside) is FALSE
    for (i in 1:40) { mid <- (inside + outside) / 2; if (fn(mid)) inside <- mid else outside <- mid }
    inside
  }
  list(b = b, p = p_at(0),
       lo = bisect(\(d0) p_at(d0) > 0.05, b, b - 20 * se_hat),
       hi = bisect(\(d0) p_at(d0) > 0.05, b, b + 20 * se_hat),
       mde = bisect(\(d1) power_at(d1) < 0.8, 0, 20 * se_hat),
       se = se_hat, n = nrow(d), G = max(g))
}
