# The object bootstrap, run from sources and from an installed archive. A
# replicate must be the fit of a resample built independently here from its
# recorded seed; coefficient intervals must be the percentiles of closed-form
# coefficients of the replicate components; BCa must match a hand calculation
# and reduce to the percentile interval without bias or skew. Replicates must
# not depend on the number of cores or the attempt budget, the caller's random
# state must be untouched, refused and failed refits must be recorded and never
# counted, the records must give the retry seed each refit used, a fit whose
# objects do not share one instrumentation layout must be refused, and every
# guard must refuse with its reason.
if (identical(Sys.getenv("GT_BOOTSTRAP_TEST_SOURCE"), "true")) {
  source("load_functions.R")
  internal <- function(name) get(name, envir = .GlobalEnv, inherits = FALSE)
} else {
  library(Gtheory4LLM)
  internal <- function(name) get(name, envir = asNamespace("Gtheory4LLM"), inherits = FALSE)
}
check <- function(condition, label) if (!isTRUE(condition)) stop("FAILED: ", label, call. = FALSE)
expect_error <- function(expr, text, label) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  check(inherits(error, "error") && grepl(text, conditionMessage(error), fixed = TRUE),
        paste0(label, " (", if (inherits(error, "error")) conditionMessage(error) else "no error", ")"))
}
seeded <- function(seed) {
  suppressWarnings(RNGkind("Mersenne-Twister", "Inversion", "Rejection"))
  set.seed(seed)
}
# Forked workers stay off under valgrind: at each forked child's exit valgrind
# runs glibc's __libc_freeres, whose stream cleanup rewinds the file offset
# the child shares with the parent on the script R CMD BATCH is reading, and
# the parent then parses spliced text. Valgrind announces itself to the
# process it runs through LD_PRELOAD.
forks <- !identical(.Platform$OS.type, "windows") &&
  !grepl("vgpreload", Sys.getenv("LD_PRELOAD"), fixed = TRUE)
# CRAN's check farm allows a package ten minutes of checking, so the long
# comparisons below run only when NOT_CRAN=true, which the repository's
# validation gates set (tests/README.md). Every skipped comparison says so.
full <- identical(Sys.getenv("NOT_CRAN"), "true")
skip <- function(what) cat("SKIP:", what, "(runs with NOT_CRAN=true)\n")

# --- a Gaussian item-by-rater fit and its bootstrap ------------------------------
seeded(2L)
d <- expand.grid(rater = factor(1:4), item = factor(sprintf("t%02d", 1:30)))
d$score <- rnorm(30)[d$item] + rnorm(4, sd = .5)[d$rater] + rnorm(nrow(d), sd = .7)
fit <- gt_fit(d, "score", gt_design("item", "rater"))
# At CRAN size the file runs one five-replicate bootstrap of this fit and its
# repeat from the same seed, then stops; the 60-replicate bootstrap and every
# comparison built on it run with NOT_CRAN=true.
if (!full) {
  skip("the 60-replicate bootstrap and every comparison built on it")
  seeded(77L)
  before <- .Random.seed
  small <- gt_bootstrap(fit, replicates = 5, seed = 11)
  check(identical(.Random.seed, before), "the caller's random state is untouched")
  check(inherits(small, "gt_bootstrap") && small$accepted == 5L && small$attempts == 5L &&
          identical(small$unit, "item") && small$objects == 30L && length(small$components) == 5L &&
          all(small$records$status == "accepted"),
        "five replicates are fitted, accepted and recorded")
  check(identical(gt_bootstrap(fit, replicates = 5, seed = 11)$components, small$components),
        "the same seed gives the same replicates")
  cat("PASS: a five-replicate bootstrap and its repeat\n")
  quit(save = "no", status = 0L)
}
seeded(77L)
before <- .Random.seed
boot <- gt_bootstrap(fit, replicates = 60, seed = 11, jackknife = TRUE)
check(identical(.Random.seed, before), "the caller's random state is untouched")
check(inherits(boot, "gt_bootstrap") && boot$accepted == 60L && boot$attempts == 60L &&
        identical(boot$unit, "item") && boot$objects == 30L && length(boot$components) == 60L &&
        all(boot$records$status == "accepted") && isTRUE(boot$jackknife$complete) &&
        identical(boot$jackknife$records$left_out, levels(d$item)),
      "the bootstrap records every attempt and the leave-one-out refits")

# A replicate is the fit of a resample built here from its recorded seed:
# the drawn items' complete panels, each draw a distinct item.
for (b in c(1L, 37L)) {
  record <- boot$records[b, ]
  draw <- local({ seeded(record$seed); sample.int(30L, 30L, replace = TRUE) })
  labels <- levels(d$item)
  pieces <- lapply(seq_along(draw), function(k) {
    rows <- d[d$item == labels[[draw[[k]]]], ]
    rows$item <- k
    rows
  })
  sample <- do.call(rbind, pieces)
  sample$item <- factor(sample$item, levels = seq_along(draw))
  check(nrow(sample) == nrow(d) && all(table(sample$item) == 4L), "a resample keeps every drawn item's full panel")
  direct <- gt_fit(sample, "score", gt_design("item", "rater"),
                   control = gt_control(gaussian = list(retry_seed = record$retry_seed)))
  difference <- max(abs(unlist(direct$covariance_components) - unlist(boot$components[[b]])))
  check(difference < 1e-8, sprintf("replicate %d equals the direct fit of its resample (%.2e)", b, difference))
}
cat("PASS: resamples and replicates\n")

# --- determinism ----------------------------------------------------------------------
if (full) {
  again <- gt_bootstrap(fit, replicates = 60, seed = 11)
  check(identical(again$components, boot$components) && is.null(again$jackknife),
        "the same seed gives the same replicates")
} else skip("the 60-replicate repeat of the bootstrap")
longer <- gt_bootstrap(fit, replicates = if (full) 20 else 5, seed = 11, max_attempts = 500)
check(identical(longer$components, boot$components[seq_along(longer$components)]),
      "the same seed gives the same replicates whatever the attempt budget")
other <- gt_bootstrap(fit, replicates = if (full) 20 else 5, seed = 12)
check(!identical(other$components, boot$components[seq_along(other$components)]), "another seed gives other replicates")
if (forks && !full) skip("the two-core replicate comparison")
if (forks && full) {
  forked <- gt_bootstrap(fit, replicates = 60, seed = 11, jackknife = TRUE, cores = 2)
  same <- setdiff(names(boot$records), "seconds")
  check(identical(forked$components, boot$components) && identical(forked$records[same], boot$records[same]) &&
          identical(forked$jackknife$components, boot$jackknife$components),
        "two cores give the same replicates and records as one")
}
cat("PASS: determinism\n")

# --- the retry seed a refit uses ------------------------------------------------------
# Without an explicit Gaussian retry seed each refit takes its own from the
# stream fixed by seed: the leave-one-out refits' first, then one resampling
# and one retry seed per attempt. An explicit one, in the fit's controls or in
# control =, governs every refit's restarts, and the records must show it.
if (full) {
  seeded(5L)
  small <- expand.grid(rater = factor(1:3), item = factor(sprintf("s%02d", 1:12)))
  small$score <- rnorm(12)[small$item] + rnorm(3, sd = .4)[small$rater] + rnorm(nrow(small), sd = .6)
  small_fit <- gt_fit(small, "score", gt_design("item", "rater"))
  stream <- local({ seeded(9L); sample.int(.Machine$integer.max, 12L + 2L * 6L) })
  drawn <- gt_bootstrap(small_fit, replicates = 3, seed = 9, jackknife = TRUE)
  check(identical(drawn$records$retry_seed, stream[12L + 2L * seq_len(drawn$attempts)]) &&
          identical(drawn$jackknife$records$retry_seed, stream[1:12]),
        "without an explicit retry seed, each refit records the seed it drew from the stream")
  own_fit <- gt_fit(small, "score", gt_design("item", "rater"), control = gt_control(gaussian = list(retry_seed = 123L)))
  own <- gt_bootstrap(own_fit, replicates = 3, seed = 9, jackknife = TRUE)
  override <- gt_bootstrap(small_fit, replicates = 3, seed = 9, jackknife = TRUE,
                           control = gt_control(gaussian = list(retry_seed = 77L)))
  check(all(own$records$retry_seed == 123L) && all(own$jackknife$records$retry_seed == 123L) &&
          all(override$records$retry_seed == 77L) && all(override$jackknife$records$retry_seed == 77L),
        "an explicit retry seed, the fit's own or in control =, is the one recorded for every refit")
  # One iteration per trial from a far start makes every refit restart, and each
  # restart perturbs its start with the retry seed. The restart history of the
  # refit inside the bootstrap must be the one a direct fit of its resample gives
  # with the recorded seed, and not the one the stream's seed would give.
  far <- setNames(lapply(c("item", "rater", "Residual"), function(x) matrix(1e3, 1, 1)), c("item", "rater", "Residual"))
  restarting <- function(retry_seed) gt_control(gaussian = list(check_hessian = FALSE, initialization = "none",
    start = far, max_iterations = 1L, extra_tries = 3L, retry_seed = retry_seed))
  .bootstrap_restarts <- new.env()
  .bootstrap_restarts$histories <- list()
  home <- environment(gt_bootstrap)
  invisible(suppressMessages(trace("gt_fit", where = home, print = FALSE, exit = quote(assign("histories",
    c(.bootstrap_restarts$histories, list(returnValue()$retry_attempts)), envir = .bootstrap_restarts)))))
  restarted <- suppressWarnings(gt_bootstrap(small_fit, replicates = 1, max_attempts = 1, seed = 4,
                                             control = restarting(123L)))
  suppressMessages(untrace("gt_fit", where = home))
  inside <- .bootstrap_restarts$histories
  record <- restarted$records[1, ]
  draw <- local({ seeded(record$seed); sample.int(12L, 12L, replace = TRUE) })
  resample <- do.call(rbind, lapply(seq_along(draw), function(k) {
    rows <- small[small$item == levels(small$item)[[draw[[k]]]], ]
    rows$item <- k
    rows
  }))
  resample$item <- factor(resample$item, levels = seq_along(draw))
  replay <- function(retry_seed) suppressWarnings(gt_fit(resample, "score", gt_design("item", "rater"),
    control = restarting(retry_seed)))$retry_attempts$minus2loglik
  streamed <- local({ seeded(4L); sample.int(.Machine$integer.max, 12L + 2L) })[[14L]]
  check(length(inside) == 1L && nrow(inside[[1L]]) == 4L && identical(record$retry_seed, 123L) &&
          identical(replay(record$retry_seed), inside[[1L]]$minus2loglik) &&
          !identical(replay(streamed), inside[[1L]]$minus2loglik),
        "a refit's restarts are replayed by its recorded retry seed and not by the stream's")
  cat("PASS: retry seeds\n")
} else skip("the retry-seed replay checks")

# --- coefficient intervals against closed forms ---------------------------------
# Item-by-rater with four raters: Erho2 = item / (item + residual / 4) and
# Phi = item / (item + (rater + residual) / 4).
closed <- function(components) {
  item <- components$item[1, 1]
  rater <- components$rater[1, 1]
  residual <- components$Residual[1, 1]
  c(Erho2 = item / (item + residual / 4), Phi = item / (item + (rater + residual) / 4))
}
values <- t(vapply(boot$components, closed, numeric(2)))
jack <- t(vapply(boot$jackknife$components, closed, numeric(2)))
original <- closed(fit$covariance_components)
table <- as.data.frame(gt_reliability(fit, bootstrap = boot))
for (coefficient in c("Erho2", "Phi")) {
  expected <- quantile(values[, coefficient], c(0.025, 0.975), type = 6, names = FALSE)
  check(abs(table[[coefficient]] - original[[coefficient]]) < 1e-12 &&
          max(abs(c(table[[paste0(coefficient, "_lower")]], table[[paste0(coefficient, "_upper")]]) - expected)) < 1e-12 &&
          abs(table[[paste0(coefficient, "_se")]] - sd(values[, coefficient])) < 1e-12,
        paste(coefficient, "percentile interval and standard error match the closed form"))
}
check(identical(table$uncertainty_method, "object_bootstrap_percentile") && isTRUE(table$uncertainty_available) &&
        !isTRUE(table$uncertainty_conditional),
      "the table names the bootstrap")
wald <- as.data.frame(gt_reliability(fit))
check(identical(wald$Erho2, table$Erho2) && wald$Erho2_lower != table$Erho2_lower &&
        identical(wald$uncertainty_method, fit$uncertainty$method),
      "without a bootstrap the delta-method intervals are unchanged")

# BCa by hand: bias from the share of replicates below the estimate, and
# acceleration from the leave-one-out skewness. An adjusted percentile beyond
# [1 / (B + 1), B / (B + 1)] has no replicate support; here Phi's upper one is.
bca <- as.data.frame(gt_reliability(fit, bootstrap = boot, interval_type = "bca"))
supported <- c(Erho2 = TRUE, Phi = FALSE)
for (coefficient in c("Erho2", "Phi")) {
  v <- values[, coefficient]
  theta <- original[[coefficient]]
  z0 <- qnorm(mean(v < theta) + 0.5 * mean(v == theta))
  u <- mean(jack[, coefficient]) - jack[, coefficient]
  a <- sum(u^3) / (6 * sum(u^2)^1.5)
  z <- qnorm(c(0.025, 0.975))
  p <- pnorm(z0 + (z0 + z) / (1 - a * (z0 + z)))
  check(identical(all(p >= 1 / 61 & p <= 60 / 61), supported[[coefficient]]),
        paste(coefficient, "BCa percentiles fall where this fixture expects"))
  bounds <- c(bca[[paste0(coefficient, "_lower")]], bca[[paste0(coefficient, "_upper")]])
  check(if (supported[[coefficient]]) max(abs(bounds - quantile(v, p, type = 6, names = FALSE))) < 1e-12 else
          all(is.na(bounds)) && is.finite(bca[[paste0(coefficient, "_se")]]),
        paste(coefficient, "BCa interval matches the hand calculation and its tail rule"))
}
check(identical(bca$uncertainty_method, "object_bootstrap_bca"), "the BCa table names its method")
interval <- internal(".gt_bootstrap_interval")
symmetric <- c(seq(-1, 1, length.out = 201))
check(max(abs(interval(0, symmetric, rep(1, 10), 0.9, "bca") - interval(0, symmetric, NULL, 0.9, "percentile"))) < 1e-12,
      "without bias or acceleration BCa is the percentile interval")
check(all(is.na(interval(0, symmetric[1:49], NULL, 0.95, "percentile")[c("lower", "upper")])) &&
        all(is.na(interval(NA_real_, symmetric, NULL, 0.95, "percentile")[c("lower", "upper")])) &&
        all(is.na(interval(0, symmetric[1:60], NULL, 0.99, "percentile")[c("lower", "upper")])) &&
        all(is.na(interval(0, symmetric, c(1, NA), 0.95, "bca")[c("lower", "upper")])),
      "too few replicates, a missing estimate, an unsupported tail or a missing leave-one-out estimate give no interval")

# Variance components and D studies.
components <- summary(boot)
item_values <- vapply(boot$components, function(x) x$item[1, 1], numeric(1))
row <- components[components$source == "item", ]
check(nrow(components) == 3L && abs(row$estimate - fit$covariance_components$item[1, 1]) < 1e-12 &&
        max(abs(c(row$lower, row$upper) - quantile(item_values, c(.025, .975), type = 6, names = FALSE))) < 1e-12 &&
        row$finite == 60L,
      "component intervals are the percentiles of the replicate components")
study <- as.data.frame(gt_dstudy(fit, data.frame(rater = c(4, 8)), bootstrap = boot))
eight <- t(vapply(boot$components, function(x) {
  item <- x$item[1, 1]
  c(item / (item + x$Residual[1, 1] / 8), item / (item + (x$rater[1, 1] + x$Residual[1, 1]) / 8))
}, numeric(2)))
check(abs(study$Erho2_lower[1] - table$Erho2_lower) < 1e-12 &&
        max(abs(c(study$Erho2_lower[2], study$Erho2_upper[2]) -
                quantile(eight[, 1], c(.025, .975), type = 6, names = FALSE))) < 1e-12 &&
        max(abs(c(study$Phi_lower[2], study$Phi_upper[2]) -
                quantile(eight[, 2], c(.025, .975), type = 6, names = FALSE))) < 1e-12 &&
        all(study$uncertainty_method == "object_bootstrap_percentile"),
      "D-study intervals are the percentiles of each replicate's projection")
printed <- paste(capture.output(print(gt_reliability(fit, bootstrap = boot))), collapse = "\n")
check(grepl("percentile, item bootstrap with 60 accepted refits of 60 attempts", printed, fixed = TRUE) &&
        grepl("facet sampling is not reflected", printed, fixed = TRUE), "the print names the bootstrap")
cat("PASS: coefficient, component and D-study intervals\n")

# --- a joint composite --------------------------------------------------------------
seeded(3L)
joint <- expand.grid(rater = factor(1:3), item = factor(1:25))
shared <- rnorm(25)
joint$a <- shared[joint$item] + rnorm(nrow(joint), sd = .6)
joint$b <- .7 * shared[joint$item] + rnorm(25, sd = .5)[joint$item] + rnorm(nrow(joint), sd = .6)
joint_fit <- gt_fit(joint, c("a", "b"), gt_design("item", "rater"))
# Outside the full run one replicate is enough for the guards below, which
# refuse this bootstrap as another fit's.
joint_boot <- gt_bootstrap(joint_fit, replicates = if (full) 50 else 1, seed = 4)
if (full) {
  weights <- c(a = 0.5, b = 0.5)
  composite <- vapply(joint_boot$components, function(x) {
    universe <- drop(crossprod(weights, x$item %*% weights))
    universe / (universe + drop(crossprod(weights, x$Residual %*% weights)) / 3)
  }, numeric(1))
  joint_table <- as.data.frame(gt_reliability(joint_fit, score = gt_score(weights), bootstrap = joint_boot))
  row <- joint_table[joint_table$kind == "composite", ]
  check(joint_boot$accepted == 50L &&
          max(abs(c(row$Erho2_lower, row$Erho2_upper) - quantile(composite, c(.025, .975), type = 6, names = FALSE))) < 1e-12,
        "a composite's interval is the percentile interval of the replicate composites")
  cat("PASS: joint composite\n")
} else skip("the joint composite interval from 50 replicates")

# The lme4 route takes no retry seed or Hessian setting; its refits run with
# the fit's own controls.
if (requireNamespace("lme4", quietly = TRUE)) {
  lme4_fit <- gt_fit(d, "score", gt_design("item", "rater"), control = gt_control(gaussian = list(engine = "lme4")))
  lme4_boot <- gt_bootstrap(lme4_fit, replicates = 5, seed = 11)
  check(lme4_boot$accepted == 5L && all(lme4_boot$records$status == "accepted") &&
          max(abs(unlist(lme4_boot$components) - unlist(boot$components[1:5]))) < 1e-3,
        "an lme4 fit is bootstrapped from the same resamples as the exact engine")
  cat("PASS: lme4 route\n")
}

# --- discrete fits: warm starts, refusals and errors ---------------------------------
seeded(9001L)
binary <- expand.grid(rater = factor(1:6), item = factor(1:18))
binary$label <- rbinom(nrow(binary), 1L, plogis(.3 + rnorm(18, sd = .9)[binary$item] + rnorm(6, sd = .5)[binary$rater]))
binary_fit <- suppressWarnings(gt_fit(binary, "label", gt_design("item", "rater", full_cell = FALSE), gt_family("binary")))
check(identical(binary_fit$diagnostics$boundary_sources, "rater"), "the binary fit's rater variance is on its boundary")
start <- internal(".gt_bootstrap_start")(binary_fit)
check(identical(start[["rater::variance[label]"]], binary_fit$starting_parameters[["rater::variance[label]"]]) &&
        identical(start[c(1L, 2L)], binary_fit$parameters[c(1L, 2L)]),
      "a warm start keeps the estimates except at the boundary source")
binary_boot <- gt_bootstrap(binary_fit, replicates = 50, seed = 8)
binary_table <- as.data.frame(gt_reliability(binary_fit, scale = "latent", bootstrap = binary_boot))
check(binary_boot$accepted == 50L && is.finite(binary_table$Erho2_lower),
      "a binary bootstrap from warm starts gives a latent interval")
if (full) {
  cold <- gt_bootstrap(binary_fit, replicates = 50, seed = 8, warm_start = FALSE)
  cold_table <- as.data.frame(gt_reliability(binary_fit, scale = "latent", bootstrap = cold))
  check(abs(binary_table$Erho2_upper - cold_table$Erho2_upper) < 1e-4,
        "a binary bootstrap from warm and cold starts reaches the same interval")
} else skip("the cold-start repeat of the binary bootstrap")
# A one-iteration optimizer cannot be accepted: every attempt is refused,
# recorded, never counted, and no interval is reported.
refusing <- gt_bootstrap(binary_fit, replicates = 3, seed = 8, max_attempts = 5,
  control = gt_control(discrete = list(maxit = 1L)))
refused_table <- as.data.frame(gt_reliability(binary_fit, scale = "latent", bootstrap = refusing))
check(refusing$accepted == 0L && refusing$attempts == 5L && all(refusing$records$status == "refused") &&
        all(grepl("optimizer_incomplete", refusing$records$reason, fixed = TRUE)) &&
        !isTRUE(refused_table$uncertainty_available) && is.na(refused_table$Erho2_lower) &&
        grepl("at least 50", refused_table$uncertainty_reason, fixed = TRUE),
      "refused refits are recorded, never counted, and leave no interval")
# An ordinal category seen in one item only is missing from some resamples;
# those refits fail with the fit's own error and are recorded.
seeded(5L)
rare <- expand.grid(rater = factor(1:4), item = factor(1:12))
rare$grade <- ordered(ifelse(rnorm(nrow(rare)) + rnorm(12)[rare$item] > 0, "high", "low"), levels = c("low", "mid", "high"))
rare$grade[rare$item == "3" & rare$rater == "1"] <- "mid"
rare_fit <- suppressWarnings(gt_fit(rare, "grade", gt_design("item", "rater", full_cell = FALSE), gt_family("ordinal")))
check(isTRUE(rare_fit$numerically_accepted), "the rare-category fit is accepted")
failing <- gt_bootstrap(rare_fit, replicates = 4, seed = 2, max_attempts = 12)
errors <- failing$records[failing$records$status == "error", ]
accepted <- which(failing$records$status == "accepted")
check(nrow(errors) > 0L && all(grepl("Every declared category must occur", errors$reason, fixed = TRUE)) &&
        failing$accepted == 4L && length(failing$components) == 4L && length(accepted) == 4L &&
        failing$attempts == max(accepted) && nrow(failing$records) == failing$attempts && failing$attempts > 4L,
      "failed refits are recorded as errors and never counted; attempts run to the last accepted replicate")
cat("PASS: discrete warm starts, refusals and errors\n")

# --- fixed covariance is part of the refitted statistical model ------------------
# A custom numerical control may adjust fitting checks but must not turn known
# source covariances into estimated ones, replace their values, or add fixed
# components to a model that estimated them. Named axes are semantic labels.
seeded(9001L)
fixed_data <- expand.grid(rater = factor(1:4), item = factor(1:12))
fixed_data$a <- rbinom(nrow(fixed_data), 1L, plogis(.3 + rnorm(12)[fixed_data$item] +
  rnorm(4, sd = .5)[fixed_data$rater]))
fixed_data$b <- rbinom(nrow(fixed_data), 1L, plogis(-.2 + rnorm(12)[fixed_data$item] +
  rnorm(4, sd = .5)[fixed_data$rater]))
fixed_matrices <- list(item = matrix(c(1, .2, .2, .7), 2),
                       rater = matrix(c(.1, .03, .03, .2), 2))
fixed_fit <- suppressWarnings(gt_fit(fixed_data, c("a", "b"),
  gt_design("item", "rater", full_cell = FALSE), gt_family("binary"),
  control = gt_control(discrete = list(fixed_covariance = fixed_matrices))))
check(isTRUE(fixed_fit$numerically_accepted), "the fixed joint model is numerically accepted")
fixed_boot <- gt_bootstrap(fixed_fit, replicates = 1, max_attempts = 1, seed = 8)
check(fixed_boot$accepted == 1L &&
        max(abs(unlist(fixed_boot$components[[1L]]) - unlist(fixed_matrices))) < 1e-12,
      "default refit controls preserve fixed covariance values")
for (changed in list(gt_control(), gt_control(discrete = list(fixed_covariance = NULL)),
                     gt_control(discrete = list(fixed_covariance = lapply(fixed_matrices, function(x) 2 * x)))))
  expect_error(gt_bootstrap(fixed_fit, replicates = 1, seed = 8, control = changed, warm_start = FALSE),
    "must preserve the fit's fixed_covariance specification", "custom controls cannot remove or change fixed source matrices")
expect_error(gt_bootstrap(binary_fit, replicates = 1, seed = 8,
  control = gt_control(discrete = list(fixed_covariance = list(item = matrix(1), rater = matrix(.1))))),
  "must preserve the fit's fixed_covariance specification", "custom controls cannot fix previously estimated source matrices")
equivalent <- lapply(fixed_matrices[c("rater", "item")], function(x) {
  dimnames(x) <- list(c("a", "b"), c("a", "b"))
  x[c("b", "a"), c("a", "b"), drop = FALSE]
})
custom_control <- gt_control(discrete = list(fixed_covariance = equivalent, stationarity_tol = 2e-3))
custom_fixed <- gt_bootstrap(fixed_fit, replicates = 1, max_attempts = 1, seed = 8,
  control = custom_control, warm_start = FALSE)
check(identical(custom_fixed$components, fixed_boot$components) &&
        identical(custom_fixed$settings$requested_control, custom_control) &&
        identical(custom_fixed$settings$refit_control$discrete$stationarity_tol, 2e-3) &&
        identical(custom_fixed$settings$refit_control$discrete$fixed_covariance, equivalent) &&
        identical(custom_fixed$settings$refit_control$discrete$check_hessian, FALSE),
      "equivalent fixed models allow reordered labels and preserve explicit numerical controls in provenance")
cat("PASS: fixed covariance model preservation and explicit controls\n")

# --- warm starts in the refit's covariance coordinates ------------------------------
# Refit controls may name other covariance coordinates than the fit used, or
# leave them at "auto" where the fit named them. The warm start is the fit's
# estimate written in the coordinates the refit uses, so the refit begins at
# the covariance the fit ended at. Left in the fit's coordinates, the start is
# refused before optimization or denotes another covariance.
# The panel's variances are large enough that no resample below puts one near
# zero. There the log-Cholesky coordinates have no finite optimum, and where an
# optimizer stops along that flat direction depends on its start.
seeded(9003L)
crossed <- expand.grid(rater = factor(1:8), item = factor(1:24))
crossed$label <- rbinom(nrow(crossed), 1L, plogis(.3 + rnorm(24, sd = 1.3)[crossed$item] + rnorm(8, sd = 1.1)[crossed$rater]))
crossed$second <- rbinom(nrow(crossed), 1L, plogis(-.2 + rnorm(24, sd = 1.3)[crossed$item] + rnorm(8, sd = 1.1)[crossed$rater]))
panel_design <- gt_design("item", "rater", full_cell = FALSE)
systems <- c("variance", "cholesky", "log_cholesky")
in_system <- function(system) gt_control(discrete = list(covariance_parameterization = system))
system_fits <- lapply(setNames(systems, systems), function(system)
  suppressWarnings(gt_fit(crossed, "label", panel_design, gt_family("binary"), control = in_system(system))))
check(all(vapply(system_fits, function(f) isTRUE(f$numerically_accepted) && !length(f$diagnostics$boundary_sources),
                 logical(1))) &&
        identical(unname(vapply(system_fits, function(f) f$diagnostics$covariance_parameterization, character(1))), systems),
      "one panel is fitted in each coordinate system, away from the boundary")
warm <- internal(".gt_bootstrap_start")
refit_start <- function(origin, control) internal(".gt_bootstrap_refit_control")(origin, control, NULL, TRUE)$discrete$start
entry <- function(system, source) if (identical(system, "variance")) paste0(source, "::variance[label]") else
  paste0(source, "::chol[label,label]")
for (from in systems) for (to in systems) {
  origin <- system_fits[[from]]
  written <- refit_start(origin, in_system(to))
  denoted <- vapply(names(origin$covariance_components), function(source) {
    x <- written[[entry(to, source)]]
    switch(to, variance = x, cholesky = x^2, log_cholesky = exp(2 * x))
  }, numeric(1))
  estimate <- vapply(origin$covariance_components, function(S) S[1L, 1L], numeric(1))
  check(setequal(names(written), names(system_fits[[to]]$parameters)) &&
          identical(written[["label::intercept"]], origin$parameters[["label::intercept"]]) &&
          max(abs(denoted - estimate)) < 1e-12,
        paste0("a ", from, " fit's warm start in ", to, " coordinates names them and denotes its estimate"))
  if (identical(from, to))
    check(identical(written, warm(origin)), paste0("a warm start that stays in ", from, " coordinates is the fit's own"))
}
for (pair in list(c("variance", "cholesky"), c("variance", "log_cholesky"), c("cholesky", "variance"),
                  c("cholesky", "log_cholesky"), c("log_cholesky", "variance"), c("log_cholesky", "cholesky"))) {
  warmed <- gt_bootstrap(system_fits[[pair[[1L]]]], replicates = 5, seed = 8, control = in_system(pair[[2L]]))
  cold_started <- gt_bootstrap(system_fits[[pair[[1L]]]], replicates = 5, seed = 8, control = in_system(pair[[2L]]),
                       warm_start = FALSE)
  check(warmed$accepted == 5L && warmed$attempts == 5L && all(warmed$records$status == "accepted") &&
          cold_started$accepted == 5L && cold_started$attempts == 5L &&
          !any(nzchar(c(warmed$records$boundary_sources, cold_started$records$boundary_sources))) &&
          max(abs(unlist(warmed$components) - unlist(cold_started$components))) < 1e-3,
        paste0("a ", pair[[1L]], " fit is bootstrapped in ", pair[[2L]], " coordinates from warm starts as from cold starts"))
}
# Controls that do not name the coordinates leave them at "auto", which is
# variance coordinates for one outcome.
for (from in c("cholesky", "log_cholesky")) {
  budget <- gt_bootstrap(system_fits[[from]], replicates = 5, seed = 8, control = gt_control(discrete = list(maxit = 300L)))
  check(budget$accepted == 5L && budget$attempts == 5L &&
          setequal(names(budget$settings$refit_control$discrete$start), names(system_fits$variance$parameters)) &&
          identical(budget$settings$refit_control$discrete$maxit, 300L),
        paste0("a ", from, " fit is bootstrapped under controls that leave the coordinates automatic"))
}
jackknifed <- gt_bootstrap(system_fits$variance, replicates = 5, seed = 8, control = in_system("cholesky"), jackknife = TRUE)
check(jackknifed$accepted == 5L && isTRUE(jackknifed$jackknife$complete) &&
        all(jackknifed$jackknife$records$status == "accepted"),
      "the leave-one-out refits take the start in the refit's coordinates")
# A source on its boundary starts from the fit's starting value, in the
# refit's coordinates; a zero factor diagonal starts at the log-Cholesky bound.
held <- binary_fit$starting_parameters[["rater::variance[label]"]]
check(identical(binary_fit$diagnostics$covariance_parameterization, "variance") && held > 0 &&
        abs(refit_start(binary_fit, in_system("cholesky"))[["rater::chol[label,label]"]] - sqrt(held)) < 1e-14 &&
        abs(refit_start(binary_fit, in_system("log_cholesky"))[["rater::chol[label,label]"]] - log(held) / 2) < 1e-14,
      "a boundary source's starting value is written in the refit's coordinates")
boundary_boot <- gt_bootstrap(binary_fit, replicates = 5, seed = 8, control = in_system("cholesky"))
check(boundary_boot$accepted == 5L && !any(boundary_boot$records$status == "error"),
      "a fit with a boundary source is bootstrapped in other coordinates")
floored <- internal(".gt_bootstrap_start_coordinates")(
  c("label::intercept" = 0.1, "item::chol[label,label]" = 0.5, "rater::chol[label,label]" = 0),
  system_fits$cholesky, in_system("log_cholesky"))
check(identical(floored[["label::intercept"]], 0.1) && identical(floored[["item::chol[label,label]"]], log(0.5)) &&
        identical(floored[["rater::chol[label,label]"]], -10),
      "a zero factor diagonal starts at the log-Cholesky lower bound")
# The bound is the one the refit controls declare for the coordinate, or else
# the default. A logarithm inside the declared domain is kept, and a declared
# upper bound moves no start.
bounded <- function(lower, upper = NULL) gt_control(discrete = list(covariance_parameterization = "log_cholesky",
  parameter_bounds = c(list(lower = lower), if (length(upper)) list(upper = upper))))
shrunk <- c("label::intercept" = 0.1, "item::chol[label,label]" = 0, "rater::chol[label,label]" = exp(-12))
to_logs <- function(control) internal(".gt_bootstrap_start_coordinates")(shrunk, system_fits$cholesky, control)
widened <- to_logs(bounded(c("item::chol[label,label]" = -20, "rater::chol[label,label]" = -20)))
tightened <- to_logs(bounded(c("rater::chol[label,label]" = -20), c("rater::chol[label,label]" = -11)))
raised <- to_logs(bounded(c("item::chol[label,label]" = -5, "label::intercept" = -30)))
check(identical(widened[["item::chol[label,label]"]], -20) && abs(widened[["rater::chol[label,label]"]] + 12) < 1e-12 &&
        abs(tightened[["rater::chol[label,label]"]] + 12) < 1e-12 &&
        identical(tightened[["item::chol[label,label]"]], -10) &&
        identical(raised[["item::chol[label,label]"]], -5) && identical(raised[["rater::chol[label,label]"]], -10) &&
        identical(raised[["label::intercept"]], 0.1),
      "a log-Cholesky start is held at the bound the refit controls declare for its coordinate")
# A boundary source whose own start was an explicit zero: under a raised bound
# the start lies in the refit's domain, and every refit is optimized.
zero_started <- suppressWarnings(gt_fit(binary, "label", gt_design("item", "rater", full_cell = FALSE),
  gt_family("binary"), control = gt_control(discrete = list(start = c("rater::variance[label]" = 0)))))
zero_boot <- gt_bootstrap(zero_started, replicates = 5, seed = 8, control = bounded(c("rater::chol[label,label]" = -5)))
check(isTRUE(zero_started$numerically_accepted) && identical(zero_started$diagnostics$boundary_sources, "rater") &&
        identical(zero_boot$settings$refit_control$discrete$start[["rater::chol[label,label]"]], -5) &&
        !any(zero_boot$records$status == "error"),
      "a zero start under a raised log-Cholesky bound is optimized, not refused on its start")
# Joint unstructured models: the factor's diagonal changes scale and its
# off-diagonal entries are the same in both factor coordinates. Variance
# coordinates cannot hold such a model, so that request keeps the start and the
# refit refuses it with its own message.
joint_binary <- suppressWarnings(gt_fit(crossed, c("label", "second"), panel_design, gt_family("binary")))
check(isTRUE(joint_binary$numerically_accepted) &&
        identical(joint_binary$diagnostics$covariance_parameterization, "cholesky"),
      "the joint binary fit is accepted in Cholesky coordinates")
joint_start <- warm(joint_binary)
logged <- refit_start(joint_binary, in_system("log_cholesky"))
on_diagonal <- grepl("::chol\\[(label,label|second,second)\\]$", names(joint_start))
off_diagonal <- grepl("::chol\\[second,label\\]$", names(joint_start))
check(sum(on_diagonal) == 4L && sum(off_diagonal) == 2L && setequal(names(logged), names(joint_start)) &&
        all(joint_start[on_diagonal] > 0) &&
        max(abs(logged[names(joint_start)[on_diagonal]] - log(joint_start[on_diagonal]))) < 1e-14 &&
        identical(logged[names(joint_start)[off_diagonal]], joint_start[off_diagonal]) &&
        identical(logged[names(joint_start)[!on_diagonal & !off_diagonal]], joint_start[!on_diagonal & !off_diagonal]),
      "a joint Cholesky start is logged on the factor diagonal only")
joint_floor <- internal(".gt_bootstrap_start_coordinates")(
  replace(joint_start, c("rater::chol[label,label]", "rater::chol[second,second]"), 0), joint_binary,
  bounded(c("rater::chol[second,second]" = -4, "rater::chol[second,label]" = -7)))
check(identical(joint_floor[["rater::chol[second,second]"]], -4) &&
        identical(joint_floor[["rater::chol[label,label]"]], -10) &&
        identical(joint_floor[names(joint_start)[off_diagonal]], joint_start[off_diagonal]),
      "a joint start takes a declared bound on its own diagonal coordinate only")
log_control <- joint_binary$control
log_control$discrete$covariance_parameterization <- "log_cholesky"
logged_boot <- gt_bootstrap(joint_binary, replicates = 3, seed = 8, control = log_control)
check(logged_boot$accepted == 3L && !any(logged_boot$records$status == "error"),
      "a joint fit is bootstrapped in log-Cholesky coordinates from warm starts")
check(identical(refit_start(joint_binary, in_system("variance")), joint_start),
      "a coordinate request the model cannot take leaves the start as it is")
unfit <- gt_bootstrap(joint_binary, replicates = 1, seed = 8, max_attempts = 2, control = in_system("variance"))
check(unfit$accepted == 0L && all(unfit$records$status == "error") &&
        all(grepl("variance parameterization requires a univariate or diagonal covariance model",
                  unfit$records$reason, fixed = TRUE)),
      "variance coordinates for a joint unstructured model are refused with the fit's own message")
# A diagonal joint model is fitted in variance coordinates; its factor
# coordinates hold one diagonal entry per latent dimension.
diagonal_binary <- suppressWarnings(gt_fit(crossed, c("label", "second"), panel_design, gt_family("binary"),
                                           covariance = "diagonal"))
diagonal_start <- warm(diagonal_binary)
variances <- grep("::variance[", names(diagonal_start), fixed = TRUE, value = TRUE)
rooted <- refit_start(diagonal_binary, in_system("cholesky"))
check(isTRUE(diagonal_binary$numerically_accepted) && length(variances) == 4L &&
        setequal(names(rooted), c(setdiff(names(diagonal_start), variances),
                                  sub("::variance\\[(.*)\\]$", "::chol[\\1,\\1]", variances))) &&
        max(abs(rooted[sub("::variance\\[(.*)\\]$", "::chol[\\1,\\1]", variances)] - sqrt(diagonal_start[variances]))) < 1e-14,
      "a diagonal joint start in Cholesky coordinates is the root of each variance")
rooted_boot <- gt_bootstrap(diagonal_binary, replicates = 3, seed = 8, control = in_system("cholesky"))
check(rooted_boot$accepted == 3L && rooted_boot$attempts == 3L,
      "a diagonal joint fit is bootstrapped in Cholesky coordinates from warm starts")
# A fixed covariance model has no covariance coordinates to change.
recoordinated <- fixed_fit$control
recoordinated$discrete$covariance_parameterization <- "log_cholesky"
check(identical(refit_start(fixed_fit, recoordinated), warm(fixed_fit)),
      "a fixed covariance model's start is left as it is")
cat("PASS: warm starts in the refit's covariance coordinates\n")

# --- instrumentation layouts ------------------------------------------------------
# The intervals hold the observed facet levels fixed, so every object must share
# one instrumentation layout. Here rater 5 rated item 1 only: a draw without
# item 1 would lose rater 5, so an accepted observed-row fit of this panel is
# refused. So is a discrete panel with one missing cell, and a complete
# observed-row panel is still bootstrapped.
if (requireNamespace("lme4", quietly = TRUE)) {
  seeded(11L)
  sparse <- expand.grid(item = factor(1:24), rater = factor(1:5))
  sparse$score <- rnorm(24)[sparse$item] + rnorm(5, sd = .5)[sparse$rater] + rnorm(nrow(sparse), sd = .7)
  sparse <- sparse[sparse$rater != "5" | sparse$item == "1", ]
  observed <- gt_control(gaussian = list(engine = "lme4", panel = "observed"))
  sparse_fit <- gt_fit(sparse, "score", gt_design("item", "rater"), control = observed)
  check(isTRUE(sparse_fit$numerically_accepted) && nrow(sparse) == 97L, "the incomplete observed-row fit is accepted")
  kept <- internal(".gt_bootstrap_data")(sparse_fit, NULL)
  rows <- split(seq_len(nrow(kept)), factor(kept$item, levels = unique(kept$item)))
  without <- internal(".gt_bootstrap_sample")(kept, "item", rows, c(2:24, 2L))
  check(length(unique(without$rater)) == 4L, "a draw without item 1 loses rater 5")
  expect_error(gt_bootstrap(sparse_fit, replicates = 50, seed = 3), "do not share one instrumentation layout",
               "an incomplete observed-row panel is refused")
  complete_fit <- gt_fit(d, "score", gt_design("item", "rater"), control = observed)
  check(gt_bootstrap(complete_fit, replicates = 2, seed = 11)$accepted == 2L,
        "a complete observed-row panel is still bootstrapped")
}
holed <- binary[-1L, ]
holed_fit <- suppressWarnings(gt_fit(holed, "label", gt_design("item", "rater", full_cell = FALSE), gt_family("binary")))
check(isTRUE(holed_fit$numerically_accepted), "the discrete fit with one missing cell is accepted")
expect_error(gt_bootstrap(holed_fit, replicates = 50, seed = 8), "do not share one instrumentation layout",
             "an incomplete discrete panel is refused")
# Objects that share one partial layout keep it in every resample, so the same
# cell missing for every object passes the check, and one more missing cell
# does not.
layout_shared <- internal(".gt_bootstrap_common_layout")
by_item <- function(frame) split(seq_len(nrow(frame)), frame$item)
partial <- expand.grid(item = 1:5, rater = 1:3, occasion = 1:2)
partial <- partial[!(partial$rater == 2 & partial$occasion == 1), ]
partial$score <- seq_len(nrow(partial))
check(isTRUE(layout_shared(partial, c("rater", "occasion"), "score", by_item(partial))) &&
        identical(layout_shared(partial[-1, ], c("rater", "occasion"), "score", by_item(partial[-1, ])), FALSE),
      "a partial layout shared by every object passes, and a differing one does not")
# Outcomes may be named like paste()'s own arguments. Each name passes a shared
# layout and refuses a differing one, and a fit of it is bootstrapped from the
# retained and from supplied data, with the replicates of the same outcome
# under another name.
for (name in c("sep", "collapse", "recycle0")) {
  grid <- expand.grid(item = 1:3, rater = 1:2)
  grid[[name]] <- seq_len(nrow(grid))
  check(isTRUE(layout_shared(grid, "rater", name, by_item(grid))) &&
          identical(layout_shared(grid[-1, ], "rater", name, by_item(grid[-1, ])), FALSE),
        paste0("an outcome named ", name, " passes a shared layout and refuses a differing one"))
  renamed <- d
  names(renamed)[names(renamed) == "score"] <- name
  named_fit <- gt_fit(renamed, name, gt_design("item", "rater"))
  retained <- gt_bootstrap(named_fit, replicates = 2, seed = 11)
  supplied <- gt_bootstrap(named_fit, replicates = 2, seed = 11, data = renamed)
  check(retained$accepted == 2L && identical(supplied$components, retained$components) &&
          max(abs(unlist(retained$components, use.names = FALSE) -
                    unlist(boot$components[1:2], use.names = FALSE))) < 1e-12,
        paste0("a fit of an outcome named ", name, " is bootstrapped from retained and supplied data"))
}
cat("PASS: instrumentation layouts\n")

# --- guards ----------------------------------------------------------------------------
expect_error(gt_bootstrap(fit, replicates = 5), "seed is required", "a seed is required")
for (bad in list(0, 1.5, NA, "10", c(5, 6))) expect_error(gt_bootstrap(fit, replicates = bad, seed = 1),
  "replicates must be one whole number", "a malformed replicate count is refused")
expect_error(gt_bootstrap(fit, replicates = 10, max_attempts = 5, seed = 1), "max_attempts must be one whole number of at least 10",
             "the attempt budget cannot be below the replicate count")
expect_error(gt_bootstrap(fit, replicates = 5, seed = 1, jackknife = NA), "jackknife must be TRUE or FALSE", "jackknife is a flag")
expect_error(gt_bootstrap(fit, replicates = 5, seed = 1, cores = 0), "cores must be one whole number", "cores is a count")
expect_error(gt_bootstrap(fit, replicates = 5, seed = 1, control = list()), "control must be created by gt_control()",
             "control is a gt_control")
unaccepted <- fit
unaccepted$numerically_accepted <- FALSE
expect_error(gt_bootstrap(unaccepted, replicates = 5, seed = 1), "numerically accepted fit", "an unaccepted fit is refused")
dropped <- gt_fit(d, "score", gt_design("item", "rater"), control = gt_control(retain = list(data = FALSE)))
expect_error(gt_bootstrap(dropped, replicates = 5, seed = 1), "stored without its data", "a fit without data needs data =")
check(is.null(dropped$data) && is.null(dropped[["data"]]),
      "a retained observation identity never partially matches the removed data field")
from_data <- gt_bootstrap(dropped, replicates = 5, seed = 11, data = d)
check(identical(from_data$components, boot$components[1:5]), "supplied data reproduces the retained-data replicates")
check(is.list(dropped$observation_identity) && identical(dropped$observation_identity$algorithm, "sha256") &&
        grepl("^[[:xdigit:]]{64}$", dropped$observation_identity$sha256),
      "a fit without retained observations keeps a compact data identity")
identity_frame <- d
identity_frame$score[1L] <- -0
negative_zero <- internal(".gt_model_data_canonical")(identity_frame, fit$design, fit$outcomes, fit$families)
identity_frame$score[1L] <- 0
positive_zero <- internal(".gt_model_data_canonical")(identity_frame, fit$design, fit$outcomes, fit$families)
check(identical(internal(".gt_model_data_identity")(negative_zero),
                internal(".gt_model_data_identity")(positive_zero)),
      "canonical byte identity and exact comparison agree for signed numeric zero")
changed_outcome <- d
changed_outcome$score <- 100 * changed_outcome$score
changed_id <- d
changed_id$rater <- factor(paste0("different-", changed_id$rater))
permuted_rows <- d[rev(seq_len(nrow(d))), ]
for (original in list(fit, dropped)) {
  for (wrong in list(changed_outcome, changed_id, permuted_rows))
    expect_error(gt_bootstrap(original, replicates = 1, max_attempts = 1, seed = 11, data = wrong),
      "does not match the fitted observations and design IDs in their original row order",
      "same-shape changed outcomes, identifiers and reordered rows are refused before refitting")
}
copied <- d[rev(names(d))]
copied$item <- as.character(copied$item)
copied$unused <- seq_len(nrow(copied))
rownames(copied) <- paste0("row-", seq_len(nrow(copied)))
for (original in list(fit, dropped)) {
  copy_boot <- gt_bootstrap(original, replicates = 1, max_attempts = 1, seed = 11, data = copied)
  check(identical(copy_boot$components, boot$components[1L]),
        "a copy with unchanged modeled observations ignores row names, storage and unused columns")
}
legacy <- dropped
legacy$observation_identity <- NULL
expect_error(gt_bootstrap(legacy, replicates = 1, seed = 11, data = d),
  "no verifiable data identity", "a legacy fit without observations or an identity cannot authenticate supplied data")
legacy <- fit
legacy$observation_identity <- NULL
check(identical(gt_bootstrap(legacy, replicates = 1, max_attempts = 1, seed = 11, data = d)$components,
                boot$components[1L]), "legacy retained observations still support an exact data comparison")
check(isTRUE(boot$settings$jackknife) && identical(boot$settings$requested_control, fit$control) &&
        identical(boot$settings$refit_control$gaussian$check_hessian, FALSE) &&
        is.character(boot$settings$retry_seed_policy),
      "bootstrap records the requested controls, refit template, jackknife and retry-seed policy")
expect_error(gt_bootstrap(dropped, replicates = 5, seed = 1, data = d[-1, ]), "does not describe the panel",
             "data from another panel is refused")
batched <- fit
batched$design$batch <- list(size = 5L)
expect_error(gt_bootstrap(batched, replicates = 5, seed = 1), "Declared batches", "a batched design is refused")
expect_error(gt_reliability(fit, bootstrap = joint_boot), "not made from this fit", "a bootstrap of another fit is refused")
# Relabeling the objects leaves Gaussian sufficient statistics and point
# estimates unchanged, but it is a different recorded data set. Attachment
# must use the new identity as well as the original estimate checks.
renamed <- d
renamed$item <- factor(paste0("different-", renamed$item))
renamed_fit <- gt_fit(renamed, "score", gt_design("item", "rater"))
check(identical(renamed_fit$minus2loglik, fit$minus2loglik) &&
        identical(renamed_fit$covariance_components, fit$covariance_components),
      "different recorded identifiers can have exactly the same likelihood and components")
expect_error(gt_reliability(renamed_fit, bootstrap = boot), "not made from this fit",
             "matching point estimates cannot attach a new bootstrap to different fitted data")
expect_error(gt_report(renamed_fit, bootstrap = boot), "not made from this fit",
             "a report also refuses a bootstrap with another fitted data identity")
legacy_boot <- boot
legacy_boot$original$observation_identity <- NULL
check(identical(as.data.frame(gt_reliability(fit, bootstrap = legacy_boot)),
                as.data.frame(gt_reliability(fit, bootstrap = boot))),
      "legacy bootstrap objects keep their previous estimate-based attachment behavior")
check(identical(gt_bootstrap(legacy, replicates = 1, max_attempts = 1, seed = 11)$original$observation_identity,
                fit$observation_identity), "new bootstraps authenticate legacy fits that retained their observations")
expect_error(gt_reliability(fit, interval_type = "percentile"), "need bootstrap", "a percentile interval needs a bootstrap")
expect_error(gt_reliability(fit, bootstrap = boot, interval_type = "wald"), "A bootstrap was supplied", "wald with a bootstrap is refused")
expect_error(gt_reliability(fit, bootstrap = boot, interval_type = "normal"), "interval_type must be", "an unknown interval is refused")
if (full) {
  no_jack <- as.data.frame(gt_reliability(fit, bootstrap = again, interval_type = "bca"))
  check(!isTRUE(no_jack$uncertainty_available) && grepl("jackknife = TRUE", no_jack$uncertainty_reason, fixed = TRUE) &&
          is.na(no_jack$Erho2_lower), "BCa without the leave-one-out refits is unavailable with its reason")
} else skip("BCa on the repeat without leave-one-out refits")
printed <- paste(capture.output(print(boot)), collapse = "\n")
check(grepl("Object bootstrap of 30 items | 60 accepted of 60 requested | 60 attempts", printed, fixed = TRUE) &&
        grepl("BCa acceleration available", printed, fixed = TRUE) && identical(as.data.frame(boot), boot$records),
      "the bootstrap prints its counts and returns its records")
cat("PASS: guards\n")

# --- labeled binary outcomes from the retained data ------------------------------
# The fit retains binary outcomes as 0/1 codes over their recorded labels. The
# retained-data route must give exactly the replicates of the original labeled
# data, preserving which label is coded 1, for the leave-one-out refits and for
# joint outcomes too.
seeded(9001L)
bd <- expand.grid(rater = factor(1:6), item = factor(1:18))
eta <- .3 + rnorm(18, sd = .9)[bd$item] + rnorm(6, sd = .5)[bd$rater]
coded <- rbinom(nrow(bd), 1L, plogis(eta))
grade <- ordered(c("low", "mid", "high")[1L + (eta + rnorm(nrow(bd)) > -.2) + (eta + rnorm(nrow(bd)) > 1)],
                 levels = c("low", "mid", "high"))
binary_design <- gt_design("item", "rater", full_cell = FALSE)
expect_error(gt_fit(transform(bd, label = coded), "label", binary_design,
  gt_family("binary", levels = c("1", "0"))), "Numeric/logical binary input uses levels c('0','1')",
  "numeric binary outcomes cannot declare reversed labels; a labeled factor is required")
labeled <- list(numeric = transform(bd, label = coded),
  labels = transform(bd, label = factor(ifelse(coded == 1L, "yes", "no"), levels = c("no", "yes"))),
  reversed = transform(bd, label = factor(as.character(coded), levels = c("1", "0"))))
# Outside the full run the reversed labels, the encoding most easily coded
# backwards, are checked without the leave-one-out refits.
if (!full) skip("two of the three label encodings and the leave-one-out refits")
for (name in if (full) names(labeled) else "reversed") {
  frame <- labeled[[name]]
  binary_fit <- gt_fit(frame, "label", binary_design, gt_family("binary"))
  check(isTRUE(gt_diagnostics(binary_fit)$numerically_accepted), paste("the", name, "binary fit is accepted"))
  retained <- gt_bootstrap(binary_fit, replicates = 3, max_attempts = 3, seed = 8, jackknife = full)
  supplied <- gt_bootstrap(binary_fit, replicates = 3, max_attempts = 3, seed = 8, jackknife = full,
                           data = frame)
  check(retained$accepted == 3L && retained$attempts == 3L && (!full || isTRUE(retained$jackknife$complete)) &&
          identical(retained$components, supplied$components) &&
          identical(retained$jackknife$components, supplied$jackknife$components),
        paste("the retained", name, "binary data gives the replicates", if (full) "and leave-one-out refits",
              "of the original data"))
  without_data <- binary_fit
  without_data$data <- NULL
  recovered <- gt_bootstrap(without_data, replicates = 1, max_attempts = 1, seed = 8, data = frame)
  encoded <- gt_bootstrap(without_data, replicates = 1, max_attempts = 1, seed = 8, data = binary_fit$data)
  check(identical(recovered$components, retained$components[1L]) &&
          identical(encoded$components, retained$components[1L]),
        paste("the identity accepts original labels and retained codes for", name, "binary data"))
}
if (full) {
  mixed <- transform(labeled$labels, grade = grade)
  mixed_fit <- gt_fit(mixed, c("label", "grade"), binary_design,
    list(label = gt_family("binary"), grade = gt_family("ordinal")))
  mixed_retained <- gt_bootstrap(mixed_fit, replicates = 1, max_attempts = 1, seed = 8)
  mixed_supplied <- gt_bootstrap(mixed_fit, replicates = 1, max_attempts = 1, seed = 8, data = mixed)
  check(mixed_retained$accepted == 1L && identical(mixed_retained$components, mixed_supplied$components),
        "joint labeled-binary and ordinal refits match the original data")
  mixed_dropped <- mixed_fit
  mixed_dropped$data <- NULL
  mixed_verified <- gt_bootstrap(mixed_dropped, replicates = 1, max_attempts = 1, seed = 8, data = mixed)
  check(identical(mixed_verified$components, mixed_retained$components),
        "the identity accepts original joint binary and ordinal observations without retained data")
} else skip("the joint labeled-binary and ordinal refits")
cat("PASS: labeled binary outcomes\n")

# --- exact design identifiers and versioned observation identities --------------
local({
  canonical <- internal(".gt_model_data_canonical")
  identity <- internal(".gt_model_data_identity")
  authenticate <- internal(".gt_bootstrap_data")
  fit_identity <- internal(".gt_bootstrap_fit_identity")
  design <- gt_design("item", "rater", full_cell = FALSE)
  gaussian <- list(score = gt_family("gaussian"))
  panel <- expand.grid(item = c(1, 1 + 2^-52, 2, 3), rater = c(1.25, 2.5, 3.75),
                       KEEP.OUT.ATTRS = FALSE)
  panel$score <- seq_len(nrow(panel))
  changed <- panel
  rows <- which(panel$rater == 1.25 & panel$item %in% c(1, 1 + 2^-52))
  changed$item[rows] <- rev(changed$item[rows])
  kernel <- function(x) outer(x, x, `==`)
  check(sum(kernel(panel$item) != kernel(changed$item)) == 16L,
        "the numeric-collision fixture changes 16 item covariance-kernel entries")
  before <- canonical(panel, design, "score", gaussian)
  after <- canonical(changed, design, "score", gaussian)
  check(!identical(before, after) && !identical(identity(before), identity(after)),
        "distinct doubles that print alike retain distinct identities")
  recorded <- list(design = design, outcomes = "score", families = gaussian,
    panel = internal(".gt_panel_summary")(panel, design), data = panel,
    observation_identity = identity(before))
  check(identical(recorded$observation_identity$version, 2L),
        "the exact identifier representation has a new identity version")
  for (keep in c(TRUE, FALSE)) {
    specimen <- recorded
    if (!keep) specimen$data <- NULL
    check(identical(authenticate(specimen, panel), panel), "original exact numeric IDs authenticate")
    expect_error(authenticate(specimen, changed), "does not match the fitted observations",
                 "within-rater reassignment is refused with and without retained data")
  }
  equivalent <- panel
  equivalent$item <- rep(1:4, 3)
  numeric_copy <- equivalent
  numeric_copy$item <- as.double(numeric_copy$item)
  check(identical(identity(canonical(equivalent, design, "score", gaussian)),
                  identity(canonical(numeric_copy, design, "score", gaussian))),
        "integer and double design storage have the same identity")
  labeled <- numeric_copy
  labeled$item <- as.character(labeled$item)
  factored <- labeled
  factored$item <- factor(factored$item, levels = c("unused", "4", "2", "1", "3"))
  check(identical(identity(canonical(labeled, design, "score", gaussian)),
                  identity(canonical(factored, design, "score", gaussian))) &&
          !identical(identity(canonical(labeled, design, "score", gaussian)),
                     identity(canonical(numeric_copy, design, "score", gaussian))),
        "factor/character labels agree and remain distinct from numeric IDs")
  zero <- panel
  zero$item[1L] <- 0
  minus_zero <- zero
  minus_zero$item[1L] <- -0
  check(identical(identity(canonical(zero, design, "score", gaussian)),
                  identity(canonical(minus_zero, design, "score", gaussian))),
        "signed zero design identifiers have one exact identity")
  old_fit <- recorded
  old_fit$observation_identity$version <- 1L
  check(identical(fit_identity(old_fit), recorded$observation_identity) &&
          identical(authenticate(old_fit, panel), panel),
        "retained observations upgrade a format-1 identity")
  old_bootstrap <- structure(list(original = list(
    observation_identity = old_fit$observation_identity, outcomes = "score")),
    class = "gt_bootstrap")
  expect_error(internal(".gt_bootstrap_match")(old_fit, old_bootstrap), "not made from this fit",
               "format-1 bootstrap identities cannot authenticate attached intervals")
  old_fit$data <- NULL
  expect_error(authenticate(old_fit, panel), "version 1 identities cannot recover exact numeric IDs",
               "format-1 digests without observations require a refit")
  check(is.null(fit_identity(old_fit)), "an old digest alone cannot authenticate new inference")

  # Public API regression: only display settings change after an accepted fit
  # that retains neither its observations nor its model.
  original_options <- options(c("scipen", "OutDec"))
  on.exit(options(original_options), add = TRUE)
  options(scipen = 0, OutDec = ".")
  numeric_panel <- expand.grid(item = seq_len(6) * 1e20, rater = c(1.25, 2.5, 3.75))
  numeric_panel$label <- rep(c(0L, 1L, 0L, 1L, 1L, 0L), 3)
  numeric_fit <- gt_fit(numeric_panel, "label", design, gt_family("binary", link = "logit"),
    control = gt_control(discrete = list(fixed_covariance = list(item = matrix(.3), rater = matrix(.2))),
                         retain = list(data = FALSE, model = FALSE)))
  check(isTRUE(gt_diagnostics(numeric_fit)$numerically_accepted),
        "the numeric-ID public binary fixture is accepted")
  reference <- gt_bootstrap(numeric_fit, data = numeric_panel, replicates = 1,
                            max_attempts = 1, seed = 11)
  check(reference$accepted == 1L, "the numeric-ID reference bootstrap accepts one refit")
  for (settings in list(list(scipen = 999, OutDec = "."), list(scipen = 0, OutDec = ","))) {
    options(settings)
    replay <- gt_bootstrap(numeric_fit, data = numeric_panel, replicates = 1,
                           max_attempts = 1, seed = 11)
    check(replay$accepted == 1L && identical(replay$components, reference$components),
          "scipen and OutDec changes preserve the original data and public bootstrap")
  }
})
cat("PASS: exact design identifiers and versioned observation identities\n")

# --- reports with bootstrap intervals --------------------------------------------
# A report recalculates bootstrap intervals with the bootstrap that made them,
# refuses tables without it, edited tables and unrelated bootstraps, and keeps
# only the bootstrap's aggregate counts.
boot_rel <- gt_reliability(fit, bootstrap = boot)
boot_ds <- gt_dstudy(fit, data.frame(rater = c(4, 8)), bootstrap = boot)
report <- gt_report(fit, reliability = boot_rel, dstudy = boot_ds, bootstrap = boot)
check(all(report$reliability$uncertainty_method == "object_bootstrap_percentile") &&
        all(report$dstudy$uncertainty_method == "object_bootstrap_percentile") &&
        identical(report$bootstrap$methods, "object_bootstrap_percentile") &&
        identical(report$bootstrap$unit, "item") && report$bootstrap$accepted == 60 &&
        report$bootstrap$attempts == 60 && report$bootstrap$requested == 60 &&
        isTRUE(all.equal(report$reliability$Erho2_lower, as.data.frame(boot_rel)$Erho2_lower)),
      "a report carries the bootstrap intervals and the bootstrap's counts")
bca_report <- gt_report(fit, reliability = gt_reliability(fit, bootstrap = boot, interval_type = "bca"),
                        bootstrap = boot)
check(identical(bca_report$bootstrap$methods, "object_bootstrap_bca"), "BCa intervals are reported as BCa")
page <- tempfile(fileext = ".html")
gt_export_report(report, page)
html <- paste(readLines(page, warn = FALSE), collapse = "\n")
check(grepl("Object-bootstrap intervals", html, fixed = TRUE) && grepl("60 accepted refits of 60 attempts", html, fixed = TRUE) &&
        !grepl("seed", html, ignore.case = TRUE), "the exported report states the bootstrap without its seeds")
check(is.null(gt_report(fit, reliability = gt_reliability(fit), bootstrap = boot)$bootstrap),
      "a delta-method table is checked as before when a matching bootstrap is supplied")
expect_error(gt_report(fit, reliability = boot_rel), "supply that gt_bootstrap() result",
             "a bootstrap reliability table needs its bootstrap")
expect_error(gt_report(fit, dstudy = boot_ds), "supply that gt_bootstrap() result",
             "a bootstrap D-study table needs its bootstrap")
other <- gt_bootstrap(fit, replicates = 60, seed = 12)
expect_error(gt_report(fit, reliability = boot_rel, bootstrap = other), "does not agree",
             "another bootstrap of the same fit is refused")
expect_error(gt_report(fit, reliability = boot_rel, bootstrap = joint_boot), "not made from this fit",
             "a bootstrap of another fit is refused")
expect_error(gt_report(fit, reliability = gt_reliability(fit), bootstrap = joint_boot), "not made from this fit",
             "a bootstrap of another fit is refused beside a delta-method table")
edited <- boot_rel
edited$per_trait$Erho2_upper <- edited$per_trait$Erho2_upper + .01
expect_error(gt_report(fit, reliability = edited, bootstrap = boot), "does not agree", "an edited interval is refused")
recounted <- boot_rel
recounted$uncertainty$bootstrap$accepted <- 59L
expect_error(gt_report(fit, reliability = recounted, bootstrap = boot), "does not agree",
             "an edited replicate count is refused")
relabeled <- boot_rel
relabeled$uncertainty$method <- "object_bootstrap_bca"
expect_error(gt_report(fit, reliability = relabeled, bootstrap = boot), "does not agree",
             "a relabeled interval method is refused")
cat("PASS: reports with bootstrap intervals\n")
