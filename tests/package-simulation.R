# CRAN's check farm allows a package ten minutes of checking, so this file runs
# only when NOT_CRAN=true, which the repository's validation gates set
# (tests/README.md). At CRAN size it announces the skip and stops.
if (!identical(Sys.getenv("NOT_CRAN"), "true")) {
  cat("SKIP: every check in this file (runs with NOT_CRAN=true)\n")
  quit(save = "no", status = 0L)
}
library(Gtheory4LLM)
# Exercise exported functions from the installed package with a small actual fit.
set.seed(199)
panel <- expand.grid(item = 1:24, rater = 1:4, KEEP.OUT.ATTRS = FALSE)
panel$score <- rep(rnorm(24, sd = 2), 4) + rep(rnorm(4, sd = .5), each = 24) + rnorm(96)
fit <- gt_fit(panel, "score", gt_design("item", "rater"))
stopifnot(isTRUE(fit$numerically_accepted))
previous <- .Random.seed
simulation <- gt_simulate(fit, 16, c(rater = 3), seed = 3)
stopifnot(nrow(simulation) == 48L, identical(previous, .Random.seed))
plan <- gt_pilot_plan(fit, data.frame(n_items = 16), nsim = 1, seed = 3,
  target_counts = c(rater = 2), width_target = .5)
stopifnot(nrow(plan$replicates) == 1L, plan$summary$attempted == 1L,
  is.character(plan$replicates$acceptance_failures), is.character(plan$replicates$selected_attempt),
  is.na(plan$replicates$acceptance_failures), !is.na(plan$replicates$selected_attempt),
  plan$scenario$target_counts[["rater"]] == 2L, identical(previous, .Random.seed))
flat <- as.data.frame(plan)
stopifnot(inherits(plan, "gt_pilot_plan"),
  any(grepl("Pilot precision study", capture.output(print(plan)), fixed = TRUE)),
  identical(names(flat)[1:2], c("design_id", "n_items")),
  identical(flat$attempted, plan$summary$attempted), nrow(flat) == nrow(plan$allocations))
replay_control <- plan$scenario$control
replay_control$gaussian$retry_seed <- plan$replicates$retry_seed
replayed <- gt_fit(gt_simulate(fit, 16, seed = plan$replicates$seed), "score", fit$design,
  estimator = fit$estimator, covariance = fit$covariance_types[fit$design$terms],
  residual = fit$covariance_types[["Residual"]], control = replay_control)
stopifnot(identical(plan$replicates$selected_attempt, gt_diagnostics(replayed)$selected_attempt))

# Box-Muller stores a spare normal outside .Random.seed. Check the public
# seeded result and the state R exposes with both an empty and a pending spare.
old_kind <- RNGkind()
RNGkind(normal.kind = "Box-Muller")
for (consumed in 1:2) {
  set.seed(346L)
  invisible(rnorm(consumed))
  caller_seed <- .Random.seed
  caller_kind <- RNGkind()
  expected_next <- rnorm(3)
  set.seed(346L)
  invisible(rnorm(consumed))
  replay <- gt_simulate(fit, 16, c(rater = 3), seed = 3)
  stopifnot(identical(simulation, replay), identical(RNGkind(), caller_kind),
            identical(.Random.seed, caller_seed))
  stopifnot(identical(rnorm(3), expected_next))
}
# The fit and seeded refits of a pilot must not clear the spare in nested scopes.
set.seed(346L)
invisible(rnorm(1))
expected_next <- rnorm(3)
set.seed(346L)
invisible(rnorm(1))
candidate <- gt_pilot_plan(fit, data.frame(n_items = 16), nsim = 1, seed = 3,
  target_counts = c(rater = 2), width_target = .5)
stopifnot(identical(candidate$replicates$estimate, plan$replicates$estimate),
          identical(rnorm(3), expected_next))
# Failure inside nested scopes restores the caller's stream on both exits.
scoped <- getFromNamespace(".gt_sim_rng", "Gtheory4LLM")
set.seed(346L)
invisible(rnorm(1))
caller_seed <- .Random.seed
failed <- tryCatch(scoped(10L, scoped(20L, stop("seeded failure"))), error = conditionMessage)
stopifnot(identical(failed, "seeded failure"), identical(.Random.seed, caller_seed),
          identical(rnorm(3), expected_next))
do.call(RNGkind, as.list(old_kind))

# Setting the legacy "Rounding" sampler warns. A caller who turns warnings into
# errors must still get the sampler, the seed and the stream back.
suppressWarnings(RNGkind(sample.kind = "Rounding"))
old_warn <- options(warn = 2)
set.seed(346L)
caller_seed <- .Random.seed
caller_kind <- RNGkind()
expected_next <- sample(10)
assign(".Random.seed", caller_seed, envir = .GlobalEnv)
replay <- gt_simulate(fit, 16, c(rater = 3), seed = 3)
stopifnot(identical(simulation, replay), identical(RNGkind(), caller_kind),
          identical(.Random.seed, caller_seed), identical(sample(10), expected_next))
rm(".Random.seed", envir = .GlobalEnv)
invisible(gt_simulate(fit, 16, c(rater = 3), seed = 3))
stopifnot(!exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE),
          identical(RNGkind(), caller_kind))
options(old_warn)
do.call(RNGkind, as.list(old_kind))

rm(".Random.seed", envir = .GlobalEnv)
invisible(gt_simulate(fit, 16, c(rater = 3), seed = 3))
stopifnot(!exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE))
