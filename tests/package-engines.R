# Installed-package checks for the lme4 Gaussian engine.
#
# The engine fits the same random sources as random intercepts through lme4,
# so every check here is a comparison: against the exact balanced engine on
# the same data, against lme4's own criteria, and against the refusals the
# exact engine's settings and multivariate models must meet on this path.
library(Gtheory4LLM)

expect <- function(condition, label) if (!isTRUE(condition)) stop("FAILED: ", label)
outcome <- function(expr) tryCatch({ force(expr); "accepted" }, error = conditionMessage)
near <- function(a, b, tolerance, label)
  expect(isTRUE(all.equal(unname(a), unname(b), tolerance = tolerance, check.attributes = FALSE)), label)

run <- function() {
  set.seed(3)
  d <- expand.grid(item = 1:12, rater = 1:3)
  d$score <- rnorm(12, sd = 1.2)[d$item] + rnorm(3, sd = .5)[d$rater] + rnorm(nrow(d), sd = .8)
  d$second <- d$score + rnorm(nrow(d))
  design <- gt_design("item", "rater")
  lme4_control <- gt_control(gaussian = list(engine = "lme4"))
  exact <- gt_fit(d, "score", design, control = gt_control(gaussian = list(retry_seed = 42)))
  lme <- gt_fit(d, "score", design, control = lme4_control)

  # --- One likelihood, two engines ------------------------------------------
  expect(identical(class(lme), c("gt_gaussian_fit", "gt_fit")), "an lme4 fit has the Gaussian class vector")
  expect(identical(lme$engine, "lme4_gaussian_mixed_model") && identical(exact$engine, "exact_balanced_gaussian"),
         "the engines are labelled")
  expect(isTRUE(lme$numerically_accepted), "the lme4 fit is accepted")
  near(unlist(gt_components(lme)), unlist(gt_components(exact)), 1e-4, "REML components agree with the exact engine")
  near(lme$minus2loglik, exact$minus2loglik, 1e-7, "REML criteria agree")
  expect(isTRUE(lme$diagnostics$independent_likelihood_matches), "the exact deviance at lme4's estimates matches")
  stages <- gt_diagnostics(lme)$stages
  expect(all(vapply(stages[c("optimizer", "stationarity", "restart_stability", "numerical_acceptance",
                              "approximation_assessment")], function(s) identical(s$status, "passed"), logical(1))),
         "every applicable stage passed")
  diagnostics <- gt_diagnostics(lme)
  expect(grepl("^None", diagnostics$approximation) && grepl("lme4", diagnostics$optimizer),
         "engine, optimizer and approximation are recorded separately")
  expect(is.finite(diagnostics$likelihood_agreement$difference) &&
           identical(diagnostics$stationarity, lme$diagnostics$covariance_stationarity) &&
           is.null(gt_diagnostics(exact)$likelihood_agreement) &&
           is.list(gt_diagnostics(exact)$stationarity),
         "the stationarity and likelihood-agreement records are public")
  expect(any(grepl("approximation:", capture.output(print(diagnostics)), fixed = TRUE)), "and printed")

  # --- lme4's own criteria -----------------------------------------------------
  ml <- gt_fit(d, "score", design, estimator = "ML", control = lme4_control)
  reference <- lme4::lmer(score ~ 1 + (1 | item) + (1 | rater), d, REML = FALSE)
  near(as.numeric(logLik(ml)), as.numeric(logLik(reference)), 1e-8, "ML log likelihood equals lme4's")
  near(AIC(ml), AIC(reference), 1e-8, "AIC equals lme4's")
  near(BIC(ml), BIC(reference), 1e-8, "BIC equals lme4's")
  expect(identical(deviance(ml), ml$minus2loglik), "deviance is the retained criterion")

  # --- Downstream objects work; intervals are honestly unavailable ------------
  reliability <- gt_reliability(lme)
  expect(is.finite(reliability$per_trait$Erho2[1]) && is.na(reliability$per_trait$Erho2_lower[1]),
         "reliability is computed without intervals")
  near(reliability$per_trait$Erho2, gt_reliability(exact)$per_trait$Erho2, 1e-4, "G agrees")
  expect(nrow(gt_dstudy(lme, data.frame(rater = c(2, 6)))$results) == 2L, "D study works")
  expect(inherits(summary(lme)$reliability, "gt_reliability"), "summary carries the reliability")
  report <- gt_report(lme)
  expect(inherits(report, "gt_report"), "a report can be built")
  fitted_packages <- report$provenance$fitting_session$packages
  runtime_packages <- report$provenance$report_runtime$packages
  expect(identical(fitted_packages$version[fitted_packages$package == "lme4"],
                   utils::packageDescription("lme4", fields = "Version")) &&
           identical(runtime_packages$version[runtime_packages$package == "lme4"],
                     as.character(utils::packageVersion("lme4"))),
         "the lme4 version is recorded for both the fit and report runtime")
  expect(identical(update(lme, estimator = "ML")$engine, "lme4_gaussian_mixed_model"), "update() keeps the engine")
  dropped <- gt_fit(d, "score", design, control = gt_control(gaussian = list(engine = "lme4"),
                                                               retain = list(data = FALSE)))
  expect(is.null(dropped$model) && is.null(dropped$data), "dropping the data drops the lme4 model")
  expect(identical(gt_diagnostics(dropped)$parameter_map, diagnostics$parameter_map) &&
           is.null(gt_diagnostics(exact)$parameter_map),
         "the public lme4 parameter map survives retention controls and is absent for other engines")
  near(unlist(gt_components(dropped)), unlist(gt_components(lme)), 1e-12, "and changes no estimate")

  # --- Refusals ---------------------------------------------------------------
  expect(grepl("one Gaussian outcome", outcome(gt_fit(d, c("score", "second"), design, control = lme4_control)), fixed = TRUE),
         "a joint multivariate model is refused")
  expect(grepl("apply to the exact engine",
               outcome(gt_fit(d, "score", design, control = gt_control(gaussian = list(engine = "lme4", check_hessian = FALSE)))),
               fixed = TRUE), "exact-engine settings are refused with lme4")
  expect(grepl("engine must be", outcome(gt_fit(d, "score", design, control = gt_control(gaussian = list(engine = "nlme")))), fixed = TRUE),
         "an unknown engine is refused")
  preflight <- gt_preflight(d, "score", design, control = lme4_control)
  expect(identical(preflight$engine, "lme4_gaussian_mixed_model") &&
           all(c("lme4_available", "single_outcome_for_lme4") %in% preflight$checks$check) &&
           isTRUE(preflight$fitting_feasible), "preflight names the engine and its checks")
  expect(!gt_preflight(d, c("score", "second"), design, control = lme4_control)$fitting_feasible,
         "preflight reports a joint lme4 request as infeasible")

  # --- A modelled batch: the call source through lme4 ------------------------
  b <- expand.grid(item = 1:12, rater = 1:3, run = 1:2)
  b$batch <- (b$item - 1) %/% 4 + 1
  b$y <- rnorm(12)[b$item] + rnorm(3, sd = .4)[b$rater] + rnorm(9, sd = .5)[b$batch + 3 * (b$rater - 1)] +
    rnorm(nrow(b), sd = .7)
  batched <- gt_design("item", c("rater", "run"), random = ~ item + rater + item:rater + rater:run,
                       batch = gt_batch(4))
  exact_batch <- gt_fit(b, "y", batched, control = gt_control(gaussian = list(retry_seed = 1, check_hessian = FALSE)))
  lme4_batch <- gt_fit(b, "y", batched, control = lme4_control)
  expect(identical(names(gt_components(lme4_batch)), names(gt_components(exact_batch))) &&
           "Call" %in% names(gt_components(lme4_batch)), "the call source is fitted")
  near(unlist(gt_components(lme4_batch)), unlist(gt_components(exact_batch)), 1e-3, "call-effect components agree")
  near(lme4_batch$minus2loglik, exact_batch$minus2loglik, 1e-6, "call-effect criteria agree")
  expect(isTRUE(lme4_batch$design$batch_model$modelled) && isTRUE(lme4_batch$numerically_accepted),
         "the batch is recorded as modelled and the fit accepted")

  # --- The acceptance logic on constructed inputs ---------------------------------
  # A scalar Hessian of 1e8 with gradient 100: a Newton displacement of 1e-6
  # would pass, but lme4's Cholesky-scaled statistic min(|R^-1 g|, |g|) is 0.01
  # and fails its tolerance of 0.002. The engine must apply the latter.
  scaled <- Gtheory4LLM:::.gt_lme4_scaled_gradient
  verdict <- Gtheory4LLM:::.gt_lme4_stationarity
  accept <- Gtheory4LLM:::.gt_lme4_acceptance
  near(scaled(100, matrix(1e8)), 0.01, 1e-12, "the scaled gradient is lme4's statistic, not a Newton step")
  expect(is.na(scaled(c(1, 1), matrix(c(1, 2, 2, 1), 2))), "an indefinite Hessian gives no statistic")
  expect(is.na(scaled(c(NA, 1), diag(2))) && is.na(scaled(c(1, Inf), diag(2))), "nonfinite derivatives give no statistic")
  derivatives <- function(gradient, hessian, one_sided = rep(NA_real_, length(gradient)))
    list(value = 0, gradient = gradient, hessian = hessian, one_sided = one_sided, step = rep(1e-4, length(gradient)))
  failing <- verdict(derivatives(100, matrix(1e8)), interior = TRUE)
  expect(identical(failing$stationary_within_tolerance, FALSE) && abs(failing$covariance_scaled_norm - 0.01) < 1e-12,
         "the counterexample is refused")
  passing <- verdict(derivatives(1e-4, matrix(1)), interior = TRUE)
  expect(isTRUE(passing$stationary_within_tolerance), "a small scaled gradient passes")
  unusable <- verdict(derivatives(c(1, 1), matrix(c(1, 2, 2, 1), 2)), interior = c(TRUE, TRUE))
  expect(is.na(unusable$stationary_within_tolerance) && grepl("Cholesky", unusable$error, fixed = TRUE),
         "unusable curvature gives an NA verdict with its reason")
  inward <- verdict(derivatives(c(1e-4, NA), matrix(c(1, NA, NA, NA), 2), one_sided = c(NA, -0.5)),
                    interior = c(TRUE, FALSE))
  expect(identical(inward$stationary_within_tolerance, FALSE) && grepl("inward", inward$error, fixed = TRUE),
         "a boundary parameter whose deviance falls off the bound is refused")
  outward <- verdict(derivatives(c(1e-4, NA), matrix(c(1, NA, NA, NA), 2), one_sided = c(NA, 0.5)),
                     interior = c(TRUE, FALSE))
  expect(isTRUE(outward$stationary_within_tolerance), "a constrained optimum on the bound is accepted")
  expect(identical(accept(0L, character(), passing, TRUE, TRUE), character()), "a clean record has no failures")
  expect("lme4_convergence_warning" %in% accept(0L, "Model failed to converge with max|grad| = 0.1", passing, TRUE, TRUE),
         "an lme4 convergence warning refuses the fit")
  expect("stationarity_unavailable" %in% accept(0L, character(), unusable, TRUE, TRUE),
         "an NA stationarity verdict refuses the fit rather than passing it")
  expect(all(c("optimizer_incomplete", "covariance_stationarity_failed", "restart_or_tolerance_stability_failed",
               "independent_likelihood_mismatch") %in% accept(1L, character(), failing, FALSE, FALSE)),
         "every failure is named")

  # --- A boundary fit under the stated policy --------------------------------------
  set.seed(1)
  flat <- d
  flat$score <- rnorm(12)[flat$item] + rnorm(nrow(flat))
  singular <- gt_fit(flat, "score", design, control = lme4_control)
  expect(isTRUE(singular$diagnostics$boundary_components[["rater"]]) &&
           "rater" %in% gt_diagnostics(singular)$boundary_sources,
         "a source at zero variance is recorded as a boundary component")
  expect(!is.na(singular$diagnostics$covariance_stationarity$stationary_within_tolerance) &&
           is.finite(singular$diagnostics$covariance_stationarity$boundary_one_sided_derivatives),
         "the boundary is judged by its one-sided derivative, not left unassessed")
  expect(isTRUE(singular$numerically_accepted) == identical(singular$diagnostics$acceptance_failures, character()),
         "acceptance of the boundary fit follows the recorded failures")

  # Renaming the small grouping factor makes source order disagree with lme4's
  # order by number of levels. Neither its identity nor its boundary may move.
  renamed <- flat
  names(renamed)[names(renamed) == "rater"] <- "evaluator"
  renamed_fit <- gt_fit(score ~ evaluator + item, renamed, measured = "item",
                        control = lme4_control)
  expect(isTRUE(renamed_fit$diagnostics$boundary_components[["evaluator"]]) &&
           isFALSE(renamed_fit$diagnostics$boundary_components[["item"]]) &&
           identical(gt_diagnostics(renamed_fit)$boundary_sources, "evaluator"),
         "boundary source labels survive lme4's grouping-factor reordering")
  renamed_components <- gt_components(renamed_fit)
  original_components <- gt_components(singular)
  near(renamed_components$evaluator, original_components$rater, 1e-6,
       "renaming a facet preserves its boundary variance")
  near(renamed_components$item, original_components$item, 1e-6,
       "renaming a facet preserves the object variance")
  expect(any(grepl("Boundary or nearly singular sources: evaluator",
                   capture.output(summary(renamed_fit)), fixed = TRUE)),
         "the public summary names the correct boundary source")
  mapped <- gt_diagnostics(renamed_fit)
  map <- mapped$parameter_map
  reference_theta <- lme4::getME(renamed_fit$model, "theta")
  expect(identical(names(map), c("index", "source", "engine_parameter")) &&
           identical(map$index, seq_along(reference_theta)) &&
           identical(map$engine_parameter, names(reference_theta)) &&
           identical(map$source, c("item", "evaluator")) &&
           !identical(map$source, renamed_fit$spec),
         "the map identifies engine positions when lme4 and declared source order differ")
  near(renamed_fit$estimates$theta, reference_theta, 0,
       "theta values retain lme4's numerical order")
  expect(identical(mapped$stationarity$boundary,
                   unname(which(reference_theta <= 1e-4))) &&
           identical(map$source[mapped$stationarity$boundary], "evaluator"),
         "existing integer boundary positions select the correct scientific source")
  raw <- mapped$diagnostics$deviance_derivatives
  expect(identical(mapped$stationarity$boundary_one_sided_derivatives,
                   raw$one_sided[mapped$stationarity$boundary]) &&
           is.null(names(renamed_fit$estimates$theta)) &&
           is.null(names(raw$gradient)) && is.null(dimnames(raw$hessian)) &&
           all(vapply(mapped$diagnostics$attempts, function(a)
             is.null(names(a$parameters)) && length(a$parameters) == nrow(map), logical(1))),
         "mapping preserves existing raw derivative, theta and attempt-field semantics")

  # --- Planning refits through the same engine ---------------------------------
  plan <- gt_pilot_plan(lme, data.frame(n_items = 12), nsim = 1, seed = 5)
  expect(plan$summary$accepted == 1L, "a pilot plan refits through lme4")
  cat("PASS: the lme4 engine reproduces the exact engine and lme4's own criteria, with honest refusals.\n")
}

if (requireNamespace("lme4", quietly = TRUE)) run() else
  cat("SKIP: lme4 is not installed, so the lme4 engine was not exercised.\n")
