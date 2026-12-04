# These tests run against the installed package, not a source-loaded copy.
library(Gtheory4LLM)
ns <- asNamespace("Gtheory4LLM")
internal <- function(name) get(name, envir = ns, inherits = FALSE)
near <- function(a, b, tolerance = 1e-6) {
  stopifnot(isTRUE(all.equal(unname(a), unname(b), tolerance = tolerance,
                            check.attributes = FALSE)))
}
expect_error <- function(expr, text) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error"), grepl(text, conditionMessage(error), fixed = TRUE))
}

# The reported probabilities use the stable interval calculation, including
# single-row output. Log probabilities remain available below underflow.
probability <- internal(".gt_d_ordinal_probabilities")
for (link in c("probit", "logit")) {
  eta <- c(-40, -9, 0, 9, 40)
  p <- probability(eta, c(0, 1), link)
  lp <- probability(eta, c(0, 1), link, log = TRUE)
  stopifnot(identical(dim(p), c(5L, 3L)), all(is.finite(lp)),
            all(p >= 0), all(p <= 1), all(abs(rowSums(p) - 1) < 1e-12))
  near(exp(lp), p, 1e-12)
  stopifnot(identical(dim(probability(-9, c(0, 1), link)), c(1L, 3L)))
}
tail <- probability(-9, c(0, 1), "probit")
expected <- pnorm(9, lower.tail = FALSE) - pnorm(10, lower.tail = FALSE)
stopifnot(tail[1, 2] > 0, abs(tail[1, 2] / expected - 1) < 1e-12)
expect_error(probability(0, c(1, 0), "probit"), "Invalid ordinal")
expect_error(probability(0, c(0, 1), "unknown"), "Invalid ordinal")
cat("PASS: stable ordinal output, both links, single rows, and extreme tails.\n")

# Unit tests inject optimizer failures without modifying the package namespace.
optimize <- internal(".gt_d_optimize")
quadratic <- function(x) sum((x - 1)^2)
broken <- function(...) stop("injected optimizer error")
attempt <- optimize(c(a = 0), quadratic, -2, 2, list(maxit = 20), "injected", broken)
stopifnot(!attempt$result_available, attempt$convergence == 100L,
          identical(attempt$attempt$error, "injected optimizer error"),
          identical(attempt$attempt$label, "injected"),
          identical(attempt$attempt$start, c(a = 0)))
warning_optimizer <- function(...) {
  warning("injected optimizer warning")
  list(par = c(a = 1), value = 0, convergence = 0L, message = NULL)
}
warned <- optimize(c(a = 0), quadratic, -2, 2, list(maxit = 20),
                   "warning", warning_optimizer)
stopifnot(warned$result_available,
          identical(warned$attempt$warnings, "injected optimizer warning"))
raw_invalid <- list(par = c(a = NA_real_), value = 23, convergence = 52L,
                    message = "original optimizer diagnostic", counts = setNames(7L, "function"))
invalid <- optimize(c(a = 0), quadratic, -2, 2, list(maxit = 20), "invalid",
  function(...) raw_invalid)
stopifnot(!invalid$result_available, is.infinite(invalid$value),
          identical(invalid$attempt$raw_result, raw_invalid),
          identical(invalid$attempt$raw_result$message, "original optimizer diagnostic"),
          identical(invalid$par, c(a = 0)), invalid$convergence == 100L,
          identical(invalid$attempt$parameters, invalid$par))
# An invalid non-list return and a thrown error also retain their distinct
# originals; normalized sentinels are solely for downstream computations.
malformed <- optimize(c(a = 0), quadratic, -2, 2, list(), "malformed", function(...) "bad return")
stopifnot(identical(malformed$attempt$raw_result, "bad return"),
          is.null(attempt$attempt$raw_result))

# Use a well-supported one-source model so the boundary is the issue being
# tested, not sparse categories, confounded kernels, or too few dimensions.
d <- expand.grid(occasion = seq_len(12), item = seq_len(8))
d$y <- as.integer(d$occasion <= 6L)
design <- gt_design("item", "occasion", random = ~ item)
control <- gt_control(discrete = list(maxit = 300L, alternative_starts = 2L))
for (link in c("logit", "probit")) {
  boundary <- gt_fit(d, "y", design, gt_family("binary", link), control = control)
  stopifnot(boundary$numerically_accepted,
            identical(boundary$covariance_components$item[[1L]], 0),
            identical(boundary$diagnostics$covariance_parameterization, "variance"),
            identical(boundary$diagnostics$covariance_parameterization_requested, "auto"),
            length(boundary$diagnostics$zero_variance_parameters) == 1L,
            !length(boundary$diagnostics$parameter_bounds),
            boundary$diagnostics$outer_stationarity$stationary_within_tolerance,
            boundary$diagnostics$stability$stable)
  stationarity <- boundary$diagnostics$outer_stationarity
  # Independent analytic Laplace objective at the balanced binary boundary:
  # f(v) = n log(2) + (8/2) log(1 + 12 w v), with w=1/4 or 2/pi.
  expected_derivative <- nrow(d) * if (link == "logit") 1 / 8 else 1 / pi
  near(stationarity$covariance_gradients$item[[1L]], expected_derivative, 1e-6)
  stopifnot(stationarity$tolerance == 1e-3,
            stationarity$finite_difference_disagreement <= stationarity$tolerance / 2)
  if (link == "probit") stopifnot(
    stationarity$finite_difference_refinement$covariance_refinements[["item"]] >= 1L)
  near(boundary$minus2loglik, 2 * nrow(d) * log(2), 1e-7)
  near(gt_reliability(boundary, scale = "latent")$per_trait$Erho2, 0, 1e-12)
}
cat("PASS: both binary links admit an exact-zero variance optimum with unchanged acceptance tolerances.\n")

# Known zero-variance ordinal and nominal boundaries have an independent
# multinomial likelihood and a positive one-sided covariance score. Test the
# numerical boundary check itself, separately from optimizer/restart behavior.
endpoint_data <- d
endpoint_data$y <- ordered(rep(c("low", "middle", "high"), length.out = nrow(d)),
                           levels = c("low", "middle", "high"))
endpoint_groups <- list(item = internal(".gt_d_group")(endpoint_data, "item"))
endpoint_control <- internal(".gt_d_control")(list(covariance_parameterization = "variance"))
for (specification in list(
    list(family = "ordinal", link = "logit", levels = levels(endpoint_data$y)),
    list(family = "ordinal", link = "probit", levels = levels(endpoint_data$y)),
    list(family = "categorical", link = "softmax", levels = levels(endpoint_data$y), reference = "low"))) {
  endpoint_prep <- internal(".gt_d_prepare")(endpoint_data, "y", list(specification))
  endpoint_setup <- internal(".gt_d_covariance_setup")(endpoint_groups, endpoint_prep$q,
    "diagonal", endpoint_control, endpoint_prep$dimensions)
  endpoint_parameters <- c(endpoint_prep$start, rep(0, length(endpoint_setup$start)))
  endpoint_final <- internal(".gt_d_laplace")(endpoint_parameters, endpoint_prep,
    endpoint_groups, endpoint_setup, endpoint_control, details = TRUE)
  endpoint_score <- internal(".gt_d_stationarity")(endpoint_parameters, endpoint_prep,
    endpoint_groups, endpoint_setup, endpoint_control, endpoint_final)
  stopifnot(endpoint_final$valid, endpoint_score$stationary_within_tolerance,
            endpoint_score$tolerance == 1e-3,
            endpoint_score$finite_difference_disagreement <= 5e-4)
  near(endpoint_final$nll, nrow(d) * log(3), 1e-10)
  if (specification$family == "ordinal") {
    thresholds <- internal(".gt_d_thresholds")(endpoint_prep$start)
    density <- if (specification$link == "logit") dlogis(thresholds) else dnorm(thresholds)
    information <- sum(diff(c(0, density, 0))^2 / (1 / 3))
  } else information <- 2 / 9
  near(diag(endpoint_score$covariance_gradients$item),
       rep(nrow(d) * information / 2, endpoint_prep$q), 1e-6)
}
cat("PASS: analytic ordinal logit/probit and diagonal nominal boundary likelihoods and covariance scores.\n")

# Explicit log-Cholesky retains its artificial-floor rejection.
legacy <- suppressWarnings(gt_fit(d, "y", design, gt_family("binary", "logit"),
  control = gt_control(discrete = list(covariance_parameterization = "log_cholesky",
    start_sd = exp(-10), maxit = 50L))))
stopifnot(!legacy$numerically_accepted,
          identical(legacy$diagnostics$covariance_parameterization, "log_cholesky"),
          "artificial_parameter_bound_contact" %in% legacy$diagnostics$acceptance_failures)

# An interior free-variance fit must also work; exact zero is not hard-coded.
d$y <- as.integer(d$occasion <= c(2L, 3L, 4L, 5L, 7L, 8L, 9L, 10L)[d$item])
interior <- gt_fit(d, "y", design, gt_family("binary", "logit"), control = control)
reference <- suppressWarnings(gt_fit(d, "y", design, gt_family("binary", "logit"),
  control = gt_control(discrete = list(covariance_parameterization = "log_cholesky",
    maxit = 300L, alternative_starts = 2L))))
stopifnot(interior$numerically_accepted, interior$covariance_components$item[[1L]] > .01,
          !length(interior$diagnostics$zero_variance_parameters))
near(interior$minus2loglik, reference$minus2loglik, 1e-5)
near(interior$covariance_components$item, reference$covariance_components$item, 1e-3)
escape <- gt_fit(d, "y", design, gt_family("binary", "logit"),
  control = gt_control(discrete = list(covariance_parameterization = "variance",
    start_sd = exp(-10), maxit = 300L, alternative_starts = 2L)))
stopifnot(escape$numerically_accepted, escape$covariance_components$item[[1L]] > .01)
near(escape$minus2loglik, interior$minus2loglik, 1e-5)

# Boundary stationarity must still reject an improving inward variance direction.
ctl <- internal(".gt_d_control")(list(covariance_parameterization = "variance"))
prep <- internal(".gt_d_prepare")(d, "y", list(list(family = "binary", link = "logit", levels = c("0", "1"))))
groups <- list(item = internal(".gt_d_group")(d, "item"))
setup <- internal(".gt_d_covariance_setup")(groups, 1L, "diagonal", ctl, "y")
par <- c(prep$start, 0)
final <- internal(".gt_d_laplace")(par, prep, groups, setup, ctl, details = TRUE)
score <- internal(".gt_d_stationarity")(par, prep, groups, setup, ctl, final)
stopifnot(!score$stationary_within_tolerance, score$covariance_gradients$item[[1L]] < 0)

# An intentionally nonsmooth objective has no stable finite right derivative.
# Exhausting the bounded refinements must reject it, even when its positive
# one-sided scores would otherwise satisfy the zero-variance cone projection.
rough_env <- new.env(parent = ns)
rough_env$.gt_d_laplace <- function(parameters, prep, groups, setup, control,
                                  details = FALSE, factors_override) {
  value <- 1 + parameters[[1L]]^2 + sqrt(sum(factors_override$item^2))
  if (details) list(valid = TRUE, inner_converged = TRUE, nll = value) else value
}
rough_score <- internal(".gt_d_stationarity")
environment(rough_score) <- rough_env
rough <- rough_score(c(0, 0), prep, groups, setup, ctl, final)
stopifnot(!rough$stationary_within_tolerance, rough$covariance_scaled_norm == 0,
          rough$finite_difference_disagreement > rough$tolerance / 2,
          rough$finite_difference_refinement$covariance_refinements[["item"]] == 6L)

# Independent latent dimensions in a diagonal joint model factor into the
# separate univariate likelihoods. An unstructured request must not be coerced.
d$z <- as.integer(d$occasion <= 6L)
joint <- gt_fit(d, c("y", "z"), design, gt_family("binary", "logit"),
                covariance = "diagonal", control = control)
stopifnot(joint$numerically_accepted, joint$covariance_components$item[2, 2] == 0,
          all(joint$covariance_components$item[row(diag(2)) != col(diag(2))] == 0))
near(joint$minus2loglik, interior$minus2loglik + 2 * nrow(d) * log(2), 1e-5)
expect_error(gt_fit(d, c("y", "z"), design, gt_family("binary", "logit"),
  covariance = "unstructured", control = gt_control(discrete = list(
    covariance_parameterization = "variance", maxit = 300L, alternative_starts = 2L))),
  "univariate or diagonal")
# The resolved default must not silently convert that unstructured request:
# 'auto' selects Cholesky coordinates and keeps every covariance parameter.
auto_joint <- gt_fit(d, c("y", "z"), design, gt_family("binary", "logit"),
                     covariance = "unstructured", control = control)
stopifnot(identical(auto_joint$diagnostics$covariance_parameterization, "cholesky"),
          identical(auto_joint$diagnostics$covariance_parameterization_requested, "auto"),
          length(auto_joint$diagnostics$starting_parameters) == 5L)
expect_error(gt_fit(d, "y", design, gt_family("binary"),
  control = gt_control(discrete = list(covariance_parameterization = "typo"))),
  "covariance_parameterization")
cat("PASS: nonzero free variance, boundary derivative, diagonal joint identity, and unsupported-mode rejection.\n")

# Local function copies isolate injected failures: no assignInNamespace(),
# source(), mutation of a package namespace, or external source tree is used.
make_local_fit <- function() {
  env <- new.env(parent = ns)
  env$.gt_fit_discrete <- internal(".gt_fit_discrete")
  environment(env$.gt_fit_discrete) <- env
  env$gt_fit <- gt_fit
  environment(env$gt_fit) <- env
  env
}

# A failed coarse optimizer must not be relabeled as a collapsed finite first
# step and replaced by an apparently clean scaled rerun. First create one
# invalid inner evaluation, then fail the optimizer; later attempts may still
# complete, but the original failure must keep the whole fit unaccepted.
for (failure_kind in c("exception", "unusable_result")) {
  local <- make_local_fit()
  local$first_optimizer <- TRUE
  local$force_invalid <- FALSE
  honest_laplace <- internal(".gt_d_laplace")
  local$.gt_d_laplace <- function(parameters, prep, groups, setup, control,
                                 details = FALSE, ...) {
    if (local$force_invalid) {
      local$force_invalid <- FALSE
      return(list(valid = FALSE, inner_converged = FALSE))
    }
    honest_laplace(parameters, prep, groups, setup, control, details = details, ...)
  }
  local$.gt_d_optimize <- function(at, objective, lower, upper, optimizer_control,
                                   label, optimizer = "L-BFGS-B", gradient = NULL) {
    if (local$first_optimizer) {
      local$first_optimizer <- FALSE
      local$force_invalid <- TRUE
      invisible(objective(at))
      failed_optimizer <- if (failure_kind == "exception") broken else
        function(...) list(par = at, value = Inf, convergence = 0L)
      return(optimize(at, objective, lower, upper, optimizer_control, label, failed_optimizer))
    }
    optimize(at, objective, lower, upper, optimizer_control, label, optimizer, gradient)
  }
  refused <- suppressWarnings(local$gt_fit(d, "y", design, gt_family("binary", "logit"),
    control = gt_control(discrete = list(fixed_covariance = list(item = matrix(0.3))))))
  original <- refused$diagnostics$attempts[[1L]]
  stopifnot(!refused$numerically_accepted, is.finite(refused$minus2loglik),
    !original$result_available, !is.null(original$error),
    is.null(original$first_step_rescue),
    "validation_computation_failed" %in% refused$diagnostics$acceptance_failures,
    refused$diagnostics$evaluations$invalid >= 1L)
  expect_error(gt_reliability(refused, scale = "latent"), "numerically converged")
}
local <- make_local_fit()
local$.gt_d_optimize <- function(at, objective, lower, upper, optimizer_control, label, optimizer = "L-BFGS-B",
                                 gradient = NULL) {
  optimizer <- if (grepl("alternative", label)) broken else stats::optim
  optimize(at, objective, lower, upper, optimizer_control, label, optimizer, gradient = gradient)
}
failed_restart <- suppressWarnings(local$gt_fit(d, "y", design,
  gt_family("binary", "logit"), control = control))
stopifnot(inherits(failed_restart, "gt_fit"), !failed_restart$numerically_accepted,
          is.finite(failed_restart$minus2loglik),
          length(failed_restart$covariance_components) == 1L,
          any(vapply(failed_restart$diagnostics$attempts,
                     function(x) identical(x$error, "injected optimizer error"), logical(1))),
          "validation_computation_failed" %in% failed_restart$diagnostics$acceptance_failures)
expect_error(gt_reliability(failed_restart, scale = "latent"), "numerically converged")
expect_error(gt_dstudy(failed_restart, data.frame(occasion = 12), scale = "latent"), "numerically converged")

local <- make_local_fit()
local$.gt_d_optimize <- function(at, objective, lower, upper, optimizer_control, label, optimizer = "L-BFGS-B",
                                 gradient = NULL) {
  optimizer <- if (grepl("tight", label)) broken else stats::optim
  optimize(at, objective, lower, upper, optimizer_control, label, optimizer, gradient = gradient)
}
primary_retained <- suppressWarnings(local$gt_fit(d, "y", design,
  gt_family("binary", "logit"), control = control))
stopifnot(!primary_retained$numerically_accepted, is.finite(primary_retained$minus2loglik))

# A successful coarse alternative is still usable when the original primary
# and every tight optimizer attempt fail. Both alternatives are re-evaluated;
# neither an inspectable estimate nor a tight conditional mode licenses G/Phi.
local <- make_local_fit()
local$.gt_d_optimize <- function(at, objective, lower, upper, optimizer_control, label, optimizer = "L-BFGS-B",
                                 gradient = NULL) {
  optimizer <- if (label == "primary" || grepl("tight", label)) broken else stats::optim
  optimize(at, objective, lower, upper, optimizer_control, label, optimizer, gradient = gradient)
}
alternative_retained <- suppressWarnings(local$gt_fit(d, "y", design,
  gt_family("binary", "logit"), control = control))
stopifnot(inherits(alternative_retained, "gt_fit"),
          !alternative_retained$numerically_accepted,
          is.finite(alternative_retained$minus2loglik),
          grepl("^alternative_[12]$", alternative_retained$diagnostics$selected_attempt),
          alternative_retained$diagnostics$tight_final_mode,
          !alternative_retained$diagnostics$stability$stable,
          "validation_computation_failed" %in% alternative_retained$diagnostics$acceptance_failures)
checks <- alternative_retained$diagnostics$final_checks
stopifnot(all(c("alternative_1_fallback_tight", "alternative_2_fallback_tight") %in%
                vapply(checks, `[[`, character(1), "label")),
          all(vapply(checks, `[[`, logical(1), "valid")))
near(alternative_retained$minus2loglik, interior$minus2loglik, 1e-5)
expect_error(gt_reliability(alternative_retained, scale = "latent"), "numerically converged")
expect_error(gt_dstudy(alternative_retained, data.frame(occasion = 12), scale = "latent"),
             "numerically converged")

local <- make_local_fit()
local$.gt_d_stationarity <- function(...) stop("injected stationarity error")
failed_diagnostic <- suppressWarnings(local$gt_fit(d, "y", design,
  gt_family("binary", "logit"), control = control))
stopifnot(!failed_diagnostic$numerically_accepted, is.finite(failed_diagnostic$minus2loglik),
          identical(failed_diagnostic$diagnostics$outer_stationarity$error,
                    "injected stationarity error"))
expect_error(gt_reliability(failed_diagnostic, scale = "latent"), "numerically converged")

local <- make_local_fit()
local$.gt_d_optimize <- function(at, objective, lower, upper, optimizer_control, label, optimizer = "L-BFGS-B",
                                 gradient = NULL)
  optimize(at, objective, lower, upper, optimizer_control, label, broken, gradient = gradient)
no_fit <- tryCatch(local$gt_fit(d, "y", design, gt_family("binary", "logit"), control = control),
                   error = identity)
stopifnot(inherits(no_fit, "gt_discrete_numerical_failure"), length(no_fit$attempts) > 0L)
cat("PASS: restart/refinement/diagnostic exceptions preserve inspectable fits and block coefficients; total failure retains attempt records.\n")

# The line-search stall rule (R/discrete.R). L-BFGS-B's status 52 from a tight
# attempt counts as complete only when the attempt ended where it began, made
# no unusable evaluation and was given no objective value below its first by
# more than its relative-reduction tolerance. Each condition is varied alone,
# and the optimizer's status is never rewritten.
stall <- internal(".gt_d_line_search_stall")
completed <- internal(".gt_d_attempt_completed")
stall_at <- c(a = -0.43, b = -0.15)
stall_result <- function(code = 52L, par = stall_at, error = NULL, available = TRUE,
                         message = "ERROR: ABNORMAL_TERMINATION_IN_LNSRCH", evaluations = 21L)
  list(par = par, value = 52.7, convergence = code, result_available = available,
       attempt = list(error = error, optimizer_message = message,
                      raw_result = list(counts = c(`function` = evaluations))))
stall_seen <- function(first = 52.7, lowest = 52.7, evaluations = 21L)
  list(first = first, lowest = lowest, evaluations = evaluations)
stall_case <- function(expected, result = stall_result(), seen = stall_seen(), invalid = 0L,
                       optimizer = "L-BFGS-B") {
  judged <- stall(result, stall_at, seen, invalid, 1e-10, optimizer)
  record <- judged$attempt$line_search_stall
  stopifnot(identical(completed(judged), expected),
            identical(judged$convergence, result$convergence),
            identical(record$recognized, expected && result$convergence == 52L),
            identical(record$invalid_evaluations, as.integer(invalid)),
            identical(record$objective_evaluations, seen$evaluations),
            identical(record$optimizer_function_evaluations,
                      unname(result$attempt$raw_result$counts["function"])))
  record
}
stopifnot(!completed(stall_result(52L)), completed(stall_result(0L)))
stall_case(TRUE, stall_result(0L))
ended_at_start <- stall_case(TRUE)
stopifnot(ended_at_start$largest_trial_reduction == 0, ended_at_start$relative_parameter_change == 0)
near(ended_at_start$allowance, 52.7e-10, 1e-12)
stall_case(TRUE, stall_result(message = "ABNORMAL_TERMINATION_IN_LNSRCH"))
stall_case(FALSE, stall_result(message = "ERROR: INVALID NBD"))
stall_case(FALSE, stall_result(message = NULL))
stall_case(FALSE, stall_result(evaluations = NULL))
stall_case(FALSE, stall_result(evaluations = 1L)) # only gradient probes beyond the start
stall_case(FALSE, seen = stall_seen(evaluations = 1L))
stall_case(TRUE, seen = stall_seen(52.7, 52.7 * (1 - 1e-12)))
stall_case(FALSE, seen = stall_seen(52.7, 52.7 * (1 - 1e-8)))
# An optimizer working in scaled coordinates returns its start to within
# rounding; the first-step rule's 1e-8 relative measure decides what moved.
stall_case(TRUE, stall_result(par = stall_at * (1 + 4 * .Machine$double.eps)))
stall_case(FALSE, stall_result(par = stall_at + c(1e-6, 0)))
stall_case(FALSE, invalid = 1L)
stall_case(FALSE, stall_result(error = "injected optimizer error"))
stall_case(FALSE, stall_result(available = FALSE))
stall_case(FALSE, seen = stall_seen(Inf, Inf))
stall_case(FALSE, seen = list(first = NULL, lowest = Inf, evaluations = 21L))
stall_case(FALSE, stall_result(1L))
stall_case(FALSE, stall_result(51L))
stall_case(FALSE, optimizer = "nlminb")
watch <- internal(".gt_d_objective_watch")(function(par) par)
for (value in c(3, 5, Inf, 2, 4)) stopifnot(identical(watch$objective(value), value))
stopifnot(identical(watch$record(), list(first = 3, lowest = 2, evaluations = 5L)))

# End to end on the interior fit above. Its record supplies each start's tight
# solution. The coarse attempts are replaced by an optimizer that returns that
# solution, displaced by `offset`, and the tight attempts by one that ends as
# a stalled line search does: at its start, with status 52, after `trial`.
tight_solutions <- setNames(interior$diagnostics$stability$tight_parameters,
                            c("primary", "alternative_1", "alternative_2"))
stalled_fit <- function(offset, trial) {
  local <- make_local_fit()
  local$.gt_d_optimize <- function(at, objective, lower, upper, optimizer_control, label,
                                   optimizer = "L-BFGS-B", gradient = NULL) {
    solution <- tight_solutions[[sub("_tight$", "", label)]]
    injected <- if (grepl("_tight$", label)) function(par, fn, ...) {
      value <- fn(par)
      trial(fn, par, solution)
      list(par = par, value = value, counts = c(`function` = 2L, gradient = 1L),
           convergence = 52L, message = "ERROR: ABNORMAL_TERMINATION_IN_LNSRCH")
    } else function(par, fn, ...)
      list(par = solution + offset, value = fn(solution + offset),
           counts = c(`function` = 1L, gradient = 1L), convergence = 0L,
           message = "CONVERGENCE: REL_REDUCTION_OF_F <= FACTR*EPSMCH")
    optimize(at, objective, lower, upper, optimizer_control, label, injected, gradient = gradient)
  }
  local$gt_fit(d, "y", design, gt_family("binary", "logit"), control = control)
}
stall_records <- function(fit) Filter(Negate(is.null),
  lapply(fit$diagnostics$attempts, `[[`, "line_search_stall"))
# No lower objective was on offer: every tight attempt counts as complete and
# the fit is the interior fit, with the optimizer's status kept beside it.
stalled <- stalled_fit(0, function(fn, par, solution) fn(par))
stalled_stage <- gt_diagnostics(stalled)$stages$optimizer
stopifnot(stalled$numerically_accepted, stalled$diagnostics$optimizer_completed,
  identical(stalled$diagnostics$optimizer_code, 52L),
  identical(stalled$diagnostics$stability$optimizer_codes, rep(52L, 3L)),
  identical(stalled$diagnostics$stability$attempts_completed, rep(TRUE, 3L)),
  length(stall_records(stalled)) == 3L,
  all(vapply(stall_records(stalled), `[[`, logical(1), "recognized")),
  identical(stalled$covariance_components, interior$covariance_components),
  identical(stalled_stage$status, "passed"), grepl("line search", stalled_stage$reason, fixed = TRUE),
  grepl("no trial lowered the objective by more than", stalled_stage$reason, fixed = TRUE),
  isTRUE(stalled_stage$measurements$line_search_stall$recognized),
  identical(stalled_stage$measurements$optimizer_code, 52L),
  nrow(gt_diagnostics(stalled)$attempt_failures) == 0L)
near(stalled$minus2loglik, interior$minus2loglik, 1e-12)
near(gt_reliability(stalled, scale = "latent")$per_trait$Erho2,
     gt_reliability(interior, scale = "latent")$per_trait$Erho2, 1e-12)
# A trial point that lowers the objective beyond the tolerance shows a decrease
# was still available: the same status then leaves the fit refused, although
# the returned point passes the stationarity check.
unfinished <- suppressWarnings(stalled_fit(c(3e-4, 0), function(fn, par, solution) fn(solution)))
unfinished_records <- stall_records(unfinished)
stopifnot(!unfinished$numerically_accepted, !unfinished$diagnostics$optimizer_completed,
  setequal(unfinished$diagnostics$acceptance_failures,
           c("optimizer_incomplete", "restart_or_tolerance_stability_failed")),
  unfinished$diagnostics$outer_stationarity$stationary_within_tolerance,
  length(unfinished_records) == 3L,
  !any(vapply(unfinished_records, `[[`, logical(1), "recognized")),
  all(vapply(unfinished_records, function(r) r$largest_trial_reduction > 10 * r$allowance, logical(1))),
  identical(gt_diagnostics(unfinished)$stages$optimizer$status, "failed"),
  nrow(gt_diagnostics(unfinished)$attempt_failures) == 3L,
  all(grepl("Optimizer status 52", gt_diagnostics(unfinished)$attempt_failures$reason, fixed = TRUE)))
expect_error(gt_reliability(unfinished, scale = "latent"), "numerically converged")
cat("PASS: a tight line search that ends at its start with no lower objective counts as complete; any other status-52 ending stays refused.\n")

# A bounded optimizer may evaluate a variance coordinate a few ulps below its
# lower bound of zero while projecting onto it. That is arithmetic, not a model
# failure: it must be projected onto the boundary, never turned into an error
# that rejects the whole fit. A coordinate meaningfully below zero must still stop.
factors <- internal(".gt_d_covariance_factors")
setup_variance <- internal(".gt_d_covariance_setup")(
  list(item = internal(".gt_d_group")(d, "item")), 1L, "diagonal",
  internal(".gt_d_control")(list(covariance_parameterization = "variance")), "y")
stopifnot(identical(setup_variance$parameterization, "variance"),
          identical(setup_variance$lower, 0))
for (noise in c(0, -.Machine$double.eps, -3.357127e-17, -1e-14)) {
  projected <- factors(c(item = noise), setup_variance)
  stopifnot(identical(dim(projected$item), c(1L, 1L)), projected$item[[1L]] == 0)
}
near(factors(c(item = 0.25), setup_variance)$item[[1L]], 0.5, 1e-12)
expect_error(factors(c(item = -0.01), setup_variance),
             "Direct variance parameters must be finite and nonnegative")
expect_error(factors(c(item = NaN), setup_variance), "Direct variance parameters must be finite")

# End-to-end regression for the same defect. On this ordinal panel the optimizer
# visits the rater-variance boundary during its search; before the projection a
# single rounding-noise evaluation there recorded an attempt error, set
# computation_failed, and rejected a fit whose estimates were already correct.
# The asserted estimates are the ones log-Cholesky coordinates reach on the same
# data, so the projection is shown to change acceptance and not the answer.
set.seed(912)
boundary_panel <- expand.grid(item = seq_len(24), rater = seq_len(4), replicate = seq_len(3))
object_effect <- rnorm(24, sd = .9)
rater_effect <- c(-.5, -.1, .1, .5)
boundary_eta <- -.2 + object_effect[boundary_panel$item] + rater_effect[boundary_panel$rater]
boundary_panel$success <- rbinom(nrow(boundary_panel), 1, plogis(boundary_eta))
boundary_panel$rating <- cut(boundary_eta + rnorm(nrow(boundary_panel)),
  c(-Inf, -.4, .7, Inf), labels = c("low", "mid", "high"), ordered_result = TRUE)
boundary_design <- gt_design("item", "rater", random = ~ item + rater, replicates = 3L)
ordinal_boundary <- gt_fit(boundary_panel, "rating", boundary_design,
  family = gt_family("ordinal", link = "probit", levels = c("low", "mid", "high")),
  control = gt_control(discrete = list(maxit = 200L)))
# What the projection guarantees is asserted above, on every platform: no
# evaluation at the boundary becomes an attempt error. Whether the search then
# reaches the optimum is a property of the optimizer, not of the projection,
# and on R built without long double it differs between machines (#59): on
# CRAN's noLD check of 0.2.0 and on one R-hub runner every attempt reported
# completion at its own starting values; on another R-hub runner the search
# moved and still ended away from a stationary point. In both the fit was
# refused, which is the right outcome; the previous version of this test
# required acceptance whenever an attempt had moved, and so stopped on the
# second machine. Where the fit is accepted it has to be at the reference
# estimates; where it is refused, the refusal has to come from the named
# safeguards and from nothing else. Keep this assertion in a helper so its
# refusal branch is exercised even on a platform where the live fit succeeds.
assert_boundary_outcome <- function(fit) {
  attempt_errors <- unlist(lapply(fit$diagnostics$attempts, `[[`, "error"))
  stopifnot(!any(grepl("nonnegative", attempt_errors)),
            identical(fit$diagnostics$covariance_parameterization, "variance"))
  if (isTRUE(fit$numerically_accepted)) {
    stopifnot(!length(fit$diagnostics$acceptance_failures))
    near(fit$minus2loglik, 510.0058, 1e-4)
    near(fit$covariance_components$item[[1L]], 1.020897, 1e-4)
    near(fit$covariance_components$rater[[1L]], 0.2607966, 1e-4)
    return("accepted")
  }
  stopifnot(isFALSE(fit$numerically_accepted))
  refusals <- fit$diagnostics$acceptance_failures
  stopifnot(is.character(refusals), length(refusals) > 0L,
            all(refusals %in% c("outer_stationarity_failed", "restart_or_tolerance_stability_failed")))
  "refused"
}
boundary_outcome <- assert_boundary_outcome(ordinal_boundary)
if (identical(boundary_outcome, "accepted")) {
  stopifnot(is.finite(gt_reliability(ordinal_boundary, scale = "latent")$per_trait$Erho2))
  cat("PASS: variance coordinates project rounding noise onto the zero boundary instead of rejecting the fit.\n")
} else {
  cat("PASS: no boundary evaluation became an attempt error. The fit failed numerical acceptance",
      "on this platform and was refused by",
      paste(ordinal_boundary$diagnostics$acceptance_failures, collapse = " and "), "as it must be.\n")
}

# Constructed records test the assertion contract, without depending on which
# optimizer outcome this machine produces or changing any package threshold.
reference_boundary <- list(numerically_accepted = TRUE, minus2loglik = 510.0058,
  covariance_components = list(item = matrix(1.020897), rater = matrix(0.2607966)),
  diagnostics = list(covariance_parameterization = "variance", attempts = list(),
                     acceptance_failures = character()))
stopifnot(identical(assert_boundary_outcome(reference_boundary), "accepted"))
refused_boundary <- reference_boundary
refused_boundary$numerically_accepted <- FALSE
allowed_refusals <- c("outer_stationarity_failed", "restart_or_tolerance_stability_failed")
for (reasons in c(as.list(allowed_refusals), list(allowed_refusals))) {
  refused_boundary$diagnostics$acceptance_failures <- reasons
  stopifnot(identical(assert_boundary_outcome(refused_boundary), "refused"))
}
for (flag in list(NULL, NA, logical(), c(TRUE, FALSE))) {
  incomplete <- refused_boundary
  incomplete$numerically_accepted <- flag
  expect_error(assert_boundary_outcome(incomplete), "isFALSE")
}
for (reasons in list(NULL, character(), NA_character_, "validation_computation_failed",
                     c(allowed_refusals, "validation_computation_failed"))) {
  unexpected <- refused_boundary
  unexpected$diagnostics$acceptance_failures <- reasons
  expect_error(assert_boundary_outcome(unexpected), "refusals")
}
contradictory <- reference_boundary
contradictory$diagnostics$acceptance_failures <- allowed_refusals
expect_error(assert_boundary_outcome(contradictory), "acceptance_failures")
wrong_reference <- reference_boundary
wrong_reference$minus2loglik <- 511
expect_error(assert_boundary_outcome(wrong_reference), "all.equal")
for (source in c("item", "rater")) {
  wrong_reference <- reference_boundary
  wrong_reference$covariance_components[[source]][[1L]] <- 2
  expect_error(assert_boundary_outcome(wrong_reference), "all.equal")
}
for (record in list(reference_boundary, refused_boundary)) {
  wrong_coordinates <- record
  wrong_coordinates$diagnostics$covariance_parameterization <- "log_cholesky"
  expect_error(assert_boundary_outcome(wrong_coordinates), "covariance_parameterization")
  boundary_error <- record
  boundary_error$diagnostics$attempts <- list(list(error = "Direct variance parameters must be nonnegative"))
  expect_error(assert_boundary_outcome(boundary_error), "nonnegative")
}
cat("PASS: boundary assertions require an explicit outcome, named safeguards and unchanged reference estimates.\n")

# The same rounding noise can appear in the parameter vector a bounded optimizer
# returns, not only in the points it evaluates. A converged result reported a few
# ulps outside its bound was discarded as "no usable finite result", which failed
# the whole fit. Drive that deterministically through the injected-optimizer hook
# rather than hoping a platform's L-BFGS-B reproduces it.
project <- internal(".gt_d_project_bounds")
stopifnot(identical(project(-5.551115e-17, 0, 10), 0),
          identical(project(c(0, 5), c(0, 0), c(10, 10)), c(0, 5)),
          identical(project(10 + 1e-9, 0, 10), 10),
          is.null(project(-0.01, 0, 10)),
          is.null(project(10.5, 0, 10)),
          is.null(project(c(NA_real_, 1), c(0, 0), c(10, 10))),
          is.null(project(c(1, 2), 0, 10)))
# A bound of zero must not inherit a tolerance from some other bound's scale:
# 1e-6 below zero is a real violation even when the upper bound is huge.
stopifnot(is.null(project(-1e-6, 0, exp(10))))

quadratic <- function(p) sum((p - 0.5)^2)
converged_below_bound <- function(par, fn, method, lower, upper, control)
  list(par = -5.551115e-17, value = fn(0), convergence = 0L, message = NULL)
snapped <- optimize(c(v = 0.2), quadratic, 0, 10, list(maxit = 20), "noisy",
                    converged_below_bound)
stopifnot(isTRUE(snapped$result_available), identical(unname(snapped$par), 0),
          identical(names(snapped$par), "v"),
          identical(snapped$convergence, 0L), is.null(snapped$attempt$error))
far_outside <- function(par, fn, method, lower, upper, control)
  list(par = -0.01, value = fn(0), convergence = 0L, message = NULL)
refused <- optimize(c(v = 0.2), quadratic, 0, 10, list(maxit = 20), "outside", far_outside)
stopifnot(isFALSE(refused$result_available),
          identical(refused$attempt$error, "Optimizer returned no usable finite result."))
cat("PASS: a converged parameter vector reported just outside its bound is projected, not discarded.\n")
