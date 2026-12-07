# Installed-package checks for the standard R extractors on a fitted model.
#
# The point of these methods is that they agree with the fit's own recorded
# conventions, and that they refuse rather than invent where this
# implementation has no sampling uncertainty to report. Both halves are checked.

# CRAN's check farm allows a package ten minutes of checking, so this file runs
# only when NOT_CRAN=true, which the repository's validation gates set
# (tests/README.md). At CRAN size it announces the skip and stops.
if (!identical(Sys.getenv("NOT_CRAN"), "true")) {
  cat("SKIP: every check in this file (runs with NOT_CRAN=true)\n")
  quit(save = "no", status = 0L)
}
library(Gtheory4LLM)

expect <- function(condition, label) if (!isTRUE(condition)) stop("FAILED: ", label)
near <- function(a, b, label, tolerance = 1e-10)
  expect(isTRUE(all.equal(unname(a), unname(b), tolerance = tolerance)), label)
expect_error <- function(expr, pattern, label) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  expect(inherits(error, "error"), paste(label, "raises an error"))
  expect(grepl(pattern, conditionMessage(error)), paste(label, "explains why"))
  invisible(conditionMessage(error))
}

set.seed(9)
panel <- expand.grid(rater = factor(1:4), item = factor(1:20))
panel$y <- rnorm(20, sd = 1.1)[panel$item] + rnorm(4, sd = .4)[panel$rater] +
  rnorm(nrow(panel), sd = .8)
panel$z <- .6 * rnorm(20, sd = 1.1)[panel$item] + rnorm(nrow(panel), sd = .9)
design <- gt_design("item", "rater")

reml <- gt_fit(panel, "y", design, estimator = "REML")
ml <- gt_fit(panel, "y", design, estimator = "ML")

# --- nobs counts response vectors -------------------------------------------
expect(identical(nobs(reml), nrow(panel)), "nobs counts measurement rows")
expect(is.integer(nobs(reml)), "nobs returns an integer")
joint <- gt_fit(panel, c("y", "z"), design, estimator = "ML", covariance = "unstructured")
expect(identical(nobs(joint), nrow(panel)),
       "a joint fit counts response vectors, not outcome-by-row scalars")

# --- logLik carries the estimator's own parameter count ----------------------
value <- logLik(reml)
expect(inherits(value, "logLik"), "logLik returns a logLik object")
near(as.numeric(value), -reml$minus2loglik / 2, "logLik is minus half the deviance")
expect(identical(attr(value, "df"), as.integer(reml$n_variance_parameters)),
       "a REML fit counts covariance parameters only")
expect(isTRUE(attr(value, "REML")), "a REML fit is labelled as restricted")
expect(identical(attr(value, "likelihood"), "restricted"), "the likelihood kind is labelled")
expect(identical(attr(value, "nobs"), nrow(panel)), "logLik carries the observation count")

# --- deviance is the retained objective, a plain number -----------------------
expect(identical(deviance(reml), reml$minus2loglik), "deviance returns the retained objective")
expect(is.numeric(deviance(ml)) && is.null(attributes(deviance(ml))), "deviance is a plain number")
near(deviance(ml), -2 * as.numeric(logLik(ml)), "ML deviance is minus twice the log likelihood")

ml_value <- logLik(ml)
expect(identical(attr(ml_value, "df"), as.integer(ml$n_model_parameters)),
       "an ML fit counts covariance parameters and profiled means")
expect(isFALSE(attr(ml_value, "REML")), "an ML fit is not labelled restricted")
expect(attr(ml_value, "df") > attr(value, "df"),
       "ML counts more parameters than REML for the same model")

# --- Information criteria reproduce the fit's recorded conventions -----------
near(AIC(ml), ml$ml_AIC, "AIC of an ML fit is the recorded ML AIC")
near(BIC(ml), ml$ml_BIC_response_vectors, "BIC of an ML fit uses N response vectors")
near(AIC(reml), reml$reml_AIC_variance_parameters,
     "AIC of a REML fit is the recorded restricted-likelihood AIC")
near(BIC(reml), reml$minus2loglik + log(nrow(panel)) * reml$n_variance_parameters,
     "BIC of a REML fit uses N response vectors and covariance parameters")
near(BIC(reml), reml$reml_BIC_response_vectors_variance_parameters,
     "the REML BIC convention is recorded under its own name")
# With one outcome N and N * D coincide, so the two REML BIC conventions are
# told apart on a joint fit, where they must differ by log(D) per parameter.
joint_reml <- gt_fit(panel, c("y", "z"), design, estimator = "REML", covariance = "unstructured")
near(BIC(joint_reml), joint_reml$reml_BIC_response_vectors_variance_parameters,
     "a joint REML fit's BIC is the recorded response-vector convention")
near(joint_reml$reml_BIC_scalar_scores_variance_parameters - BIC(joint_reml),
     log(2) * attr(logLik(joint_reml), "df"),
     "the scalar-score REML convention differs from BIC() by log(D) per covariance parameter")
near(BIC(joint), joint$ml_BIC_response_vectors,
     "a joint ML fit's BIC uses response vectors")
expect(!isTRUE(all.equal(BIC(joint), joint$ml_BIC_scalar_scores)),
       "the N * D scalar-score convention stays a separately named alternative")

# --- coef reports location parameters, never variances -----------------------
expect(identical(coef(reml), reml$means), "Gaussian coefficients are the profiled means")
expect(identical(names(coef(joint)), c("y", "z")), "a joint fit reports one mean per outcome")
expect(!any(names(coef(reml)) %in% names(reml$covariance_components)),
       "variance components are not returned as coefficients")

# --- vcov() keeps R's meaning by refusing ------------------------------------
# In R, vcov(fit) is the covariance of coef(fit). This package does not estimate
# that, so vcov() must say so and point at what does exist, rather than return
# a different matrix under a name that promises this one.
message <- expect_error(vcov(reml), "covariance of coef\\(\\) is not available",
                        "vcov on a Gaussian fit")
expect(grepl("no implemented covariance extractor for the profiled outcome means", message, fixed = TRUE),
       "the refusal says why the means have no curvature")
expect(grepl("gt_component_vcov(fit)", message, fixed = TRUE),
       "the refusal names the function that does have a covariance matrix")

# --- gt_component_vcov describes the estimated source covariances -------------
V <- gt_component_vcov(reml)
expect(is.matrix(V) && nrow(V) == ncol(V), "the component covariance is square")
expect(identical(rownames(V), rownames(reml$uncertainty$entry_covariance)),
       "it is labelled by source covariance entry")
expect(isTRUE(all.equal(V, unname(reml$uncertainty$entry_covariance), check.attributes = FALSE)),
       "it is the fit's own delta-method entry covariance")
expect(isTRUE(all.equal(sqrt(diag(V)[paste0("item[y,y]")]),
                        reml$component_standard_errors$std_error[
                          reml$component_standard_errors$component == "item"],
                        check.attributes = FALSE)),
       "its diagonal reproduces the reported component standard errors")
parameters <- gt_component_vcov(reml, "parameters")
expect(is.matrix(parameters), "the parameter covariance matrix is available")
expect(isTRUE(all.equal(parameters, unname(reml$uncertainty$parameter_covariance),
                        check.attributes = FALSE)),
       "the parameter covariance is the fit's own 2 H^-1")
expect_error(gt_component_vcov(reml, "nonsense"), "arg", "an unknown covariance type")

# --- Summary matches source and outcome names as separate fields ------------
# Spaces are supported in both kinds of names. These pairs collide if joined
# with a space: source "p" / outcome "x y", and source "p x" / outcome "y".
set.seed(911)
spaced_panel <- expand.grid(p = 1:40, r = 1:8)
spaced_panel[["x y"]] <- rnorm(40, sd = .7)[spaced_panel$p] +
  rnorm(8, sd = 2)[spaced_panel$r] + rnorm(nrow(spaced_panel), sd = .9)
spaced_panel$y <- rnorm(40, sd = 1.5)[spaced_panel$p] +
  rnorm(8, sd = .8)[spaced_panel$r] + rnorm(nrow(spaced_panel), sd = 1.2)
names(spaced_panel)[2L] <- "p x"
spaced_fit <- gt_fit(spaced_panel, c("x y", "y"), gt_design("p", "p x"),
                     covariance = "diagonal", residual = "diagonal")
expect(isTRUE(spaced_fit$numerically_accepted) && isTRUE(spaced_fit$uncertainty$available),
       "the spaced-name fixture is accepted and has component standard errors")
spaced_errors <- spaced_fit$component_standard_errors
spaced_summary <- summary(spaced_fit)$variances
for (i in seq_len(nrow(spaced_errors))) {
  row <- spaced_summary$source == spaced_errors$component[i] &
    spaced_summary$trait == spaced_errors$trait[i]
  expect(sum(row) == 1L, "each component and outcome has one summary row")
  near(spaced_summary$std_error[row], spaced_errors$std_error[i],
       "summary standard errors match both source and outcome names")
}

# Distinct marker flags and reordered error rows test boundary mapping without
# depending on a numerical optimizer landing on a particular boundary.
boundary_fixture <- spaced_fit
boundary_errors <- spaced_errors[rev(seq_len(nrow(spaced_errors))), ]
boundary_errors$at_boundary <- boundary_errors$component == "p x"
boundary_fixture$component_standard_errors <- boundary_errors
boundary_summary <- summary(boundary_fixture)$variances
for (i in seq_len(nrow(boundary_errors))) {
  row <- boundary_summary$source == boundary_errors$component[i] &
    boundary_summary$trait == boundary_errors$trait[i]
  near(boundary_summary$std_error[row], boundary_errors$std_error[i],
       "summary standard errors match correctly after error rows are reordered")
  expect(identical(boundary_summary$at_boundary[row], boundary_errors$at_boundary[i]),
         "summary boundary flags match both source and outcome names")
}

# Disabling the Hessian removes the uncertainty, and the refusal must say which.
without <- gt_fit(panel, "y", design,
                  control = gt_control(gaussian = list(check_hessian = FALSE)))
expect_error(gt_component_vcov(without), "Hessian diagnostics were disabled",
             "component covariance on a fit without Hessian diagnostics")

# --- Discrete information is opt-in ------------------------------------------
set.seed(4)
discrete_panel <- expand.grid(rater = factor(1:6), item = factor(1:16))
latent <- rnorm(16, sd = .8)[discrete_panel$item] + rnorm(6, sd = .4)[discrete_panel$rater]
discrete_panel$b <- rbinom(nrow(discrete_panel), 1L, plogis(latent))
graded <- latent + rlogis(nrow(discrete_panel))
discrete_panel$g <- ordered(c("a", "b", "c")[1L + (graded > -.5) + (graded > .7)],
                            levels = c("a", "b", "c"))
reduced <- gt_design("item", "rater", full_cell = FALSE)

binary <- suppressWarnings(gt_fit(discrete_panel, "b", reduced, gt_family("binary"),
  control = gt_control(discrete = list(maxit = 200L))))
ordinal <- suppressWarnings(gt_fit(discrete_panel, "g", reduced, gt_family("ordinal"),
  control = gt_control(discrete = list(maxit = 200L))))

# Once the engine has checked the data, the constructor's specification-only
# note is replaced by what was checked; a diagnostic that still says the data
# have not been validated would be false.
for (fit in list(binary, ordinal)) {
  notes <- c(fit$design$notes, gt_diagnostics(fit)$notes)
  expect(!any(grepl("not been validated", notes, fixed = TRUE)),
         "a discrete fit carries no pending validation claim")
  expect(isTRUE(fit$design$validated_data) && nzchar(fit$design$validation_scope),
         "a discrete fit records what its data checks covered")
}

# An ordinal location is fixed at zero for identification, so the summary must
# not present it as an estimate; a binary intercept still is one.
ordinal_summary <- capture.output(print(summary(ordinal)))
expect(any(grepl("Ordinal location fixed at zero for identification: g", ordinal_summary, fixed = TRUE)),
       "an ordinal summary says its location is fixed")
expect(!any(grepl("Fixed location or contrast estimates", ordinal_summary, fixed = TRUE)),
       "an ordinal-only summary prints no estimates heading for a fixed zero")
binary_summary <- capture.output(print(summary(binary)))
expect(any(grepl("Fixed location or contrast estimates", binary_summary, fixed = TRUE)) &&
         !any(grepl("fixed at zero", binary_summary, fixed = TRUE)),
       "a binary intercept is still printed as an estimate")

for (fit in list(binary, ordinal)) {
  value <- logLik(fit)
  near(as.numeric(value), -fit$minus2loglik / 2, "discrete logLik is minus half the deviance")
  expect(identical(attr(value, "df"), as.integer(fit$npar)),
         "a discrete fit counts every free parameter")
  expect(identical(attr(value, "likelihood"), "first_order_laplace_marginal"),
         "a discrete log likelihood is labelled as a Laplace approximation")
  expect(isFALSE(attr(value, "REML")), "a discrete fit is not restricted")
  expect(identical(nobs(fit), nrow(discrete_panel)), "a discrete fit counts its rows")
  expect_error(gt_component_vcov(fit), "not requested",
               "component covariance on a discrete fit without requested information")
  expect_error(vcov(fit), "covariance of coef\\(\\) is not available",
               "vcov on a discrete fit")
}
expect(identical(names(coef(binary)), "b"), "a binary fit reports its intercept")
expect(identical(names(coef(ordinal)), c("g::a|b", "g::b|c")),
       "an ordinal fit reports its thresholds as location parameters")
near(unname(coef(ordinal)), unname(ordinal$thresholds$g),
     "ordinal coefficients are the fitted thresholds")
expect(!any(coef(ordinal) == 0),
       "the structurally zero ordinal dimension mean is not reported as an estimate")

# --- Diagnostics print without re-running any check --------------------------
diagnostics <- gt_diagnostics(reml)
expect(inherits(diagnostics, "gt_diagnostics"), "gt_diagnostics returns a classed object")
expect(is.function(getS3method("print", "gt_diagnostics")), "a print method is registered")
output <- capture.output(returned <- print(diagnostics))
expect(identical(returned, diagnostics), "printing returns the object invisibly")
expect(any(grepl("Numerically accepted: TRUE", output, fixed = TRUE)),
       "the acceptance decision is printed")
expect(any(grepl("Likelihood approximation:", output, fixed = TRUE)),
       "the approximation status is printed")
expect(length(output) < 25L, "the diagnostics report stays readable")
expect(!any(grepl("MxModel|\\$data", output)), "printing never dumps the model or the data")

rejected_output <- capture.output(print(gt_diagnostics(
  suppressWarnings(gt_fit(discrete_panel, "b", reduced, gt_family("binary"),
    control = gt_control(discrete = list(maxit = 200L, alternative_starts = 0L)))))))
expect(any(grepl("Numerically accepted: FALSE", rejected_output, fixed = TRUE)),
       "a rejected fit prints as rejected")
expect(any(grepl("restart_or_tolerance_stability_failed", rejected_output, fixed = TRUE)),
       "the acceptance failure is named")
expect(any(grepl("diagnostic only", rejected_output, fixed = TRUE)),
       "a rejected fit says its estimates are diagnostic only")

# A likelihood that failed the fit's own numerical checks is not a basis for
# model selection: the generics refuse it, while the objective stays readable.
rejected <- suppressWarnings(gt_fit(discrete_panel, "b", reduced, gt_family("binary"),
  control = gt_control(discrete = list(maxit = 200L, alternative_starts = 0L))))
expect(isFALSE(rejected$numerically_accepted), "the rejected fixture really is rejected")
for (generic in list(logLik, AIC, BIC))
  expect_error(generic(rejected), "numerically accepted",
               "a rejected fit refuses the model-selection generics")
expect(is.finite(rejected$minus2loglik), "the rejected fit keeps its objective for diagnosis")

# One acceptance rule for the generics and for reliability: a discrete fit must
# carry an affirmative acceptance, so a missing or NA flag is refused rather
# than read as accepted, while a Gaussian fit is refused only on an explicit
# failure and an older Gaussian object without the flag stays usable.
unflagged <- binary
unflagged$numerically_accepted <- NA
expect_error(logLik(unflagged), "numerically accepted",
             "a discrete fit whose acceptance flag is NA is refused by logLik")
expect_error(gt_reliability(unflagged, scale = "latent"), "numerically converged",
             "reliability applies the same affirmative rule")
legacy <- reml
legacy$numerically_accepted <- NULL
expect(inherits(logLik(legacy), "logLik"), "a Gaussian fit without the flag is still usable")

# Dispatch keeps these methods away from foreign objects, so the guards are
# checked by invoking the registered methods directly.
impostor <- structure(list(minus2loglik = 1, N = 1L), class = "not_a_fit")
for (generic in c("logLik", "nobs", "coef", "vcov"))
  expect_error(getS3method(generic, "gt_fit")(impostor), "Expected a gt_fit",
               paste(generic, "on a foreign object"))
expect_error(gt_component_vcov(impostor), "Expected a gt_fit",
             "gt_component_vcov on a foreign object")

cat("PASS: logLik, nobs, coef, vcov, information criteria, and diagnostics printing.\n")

# --- Retention controls change size, never results ---------------------------
lean_control <- gt_control(retain = list(data = FALSE, model = FALSE,
                                         session = FALSE, retry_log = FALSE))
lean <- gt_fit(panel, "y", design, control = lean_control)
expect(is.null(lean$data), "dropping the data removes it from the fit")
expect(is.null(lean$model) && is.null(lean$backend_fit), "dropping the model removes it")
expect(is.null(lean$session), "dropping the session record removes it")
expect(is.null(lean$retry_log), "dropping the retry log removes it")
expect(identical(lean$retained, c(data = FALSE, model = FALSE,
                                  retry_log = FALSE, session = FALSE)),
       "the fit records which components were dropped")
expect(as.numeric(object.size(lean)) < as.numeric(object.size(reml)) / 2,
       "dropping the stored copies of the data at least halves the fit")
# Dropping the data must remove every copy of the observations, including the
# summary metadata inside the retained OpenMx model; otherwise a saved fit still
# holds what was fitted. A sentinel observation is hunted through the bytes of
# the serialized fit, so no container can hide it.
sentinel <- 1234.5678
marked <- panel
marked$y[1] <- sentinel
sentinel_bytes <- writeBin(sentinel, raw(), endian = "big")
holds_sentinel <- function(object)
  length(grepRaw(sentinel_bytes, serialize(object, NULL, xdr = TRUE), fixed = TRUE)) > 0
marked_fit <- gt_fit(marked, "y", design)
expect(holds_sentinel(marked_fit), "the default retention keeps the observations")
no_data <- gt_fit(marked, "y", design, control = gt_control(retain = list(data = FALSE)))
expect(!is.null(no_data$model) && !is.null(no_data$backend_fit),
       "dropping the data alone keeps the fitted model")
expect(!holds_sentinel(no_data),
       "retain = list(data = FALSE) removes every copy of the observations, model included")
expect(identical(gt_reliability(no_data)$per_trait, gt_reliability(marked_fit)$per_trait),
       "the stripped model changes no reported result")
# The recorded call is the remaining container. A programmatic call embeds the
# evaluated data frame, unused columns included, and an inline call embeds the
# literal values; both must come out clean, and the rest of the call must stay.
marked$note <- "SENTINEL-NOTE"
note_bytes <- charToRaw("SENTINEL-NOTE")
holds_any <- function(object) {
  bytes <- serialize(object, NULL, xdr = TRUE)
  length(grepRaw(sentinel_bytes, bytes, fixed = TRUE)) > 0 || length(grepRaw(note_bytes, bytes, fixed = TRUE)) > 0
}
lean_retain <- gt_control(retain = list(data = FALSE))
programmatic <- do.call(gt_fit, list(data = marked, outcomes = "y", design = design, control = lean_retain))
inline <- eval(bquote(gt_fit(data.frame(rater = .(marked$rater), item = .(marked$item), y = .(marked$y),
                                        note = .(marked$note)), "y", .(design), control = .(lean_retain))))
for (fit in list(programmatic, inline)) {
  expect(!holds_any(fit), "a programmatic or inline call leaves no copy of the observations or unused columns")
  expect(identical(fit$call$data, as.name("<dropped>")), "the recorded call marks the dropped data argument")
  expect(identical(fit$call$outcomes, "y") && identical(fit$covariance_components, no_data$covariance_components),
         "the rest of the recorded call and the estimates are untouched")
}
# Model formulas and one-sided design formulas contain only column names,
# but an evaluated formula also points at the caller's frame. The local copy of
# the input catches that reference even after serialization and restoration.
formula_calls <- function(data) {
  force(data)
  model_formula <- y ~ item + rater
  random_formula <- ~ item + rater
  list(
    named = do.call(gt_fit, list(data = data, formula = model_formula, control = lean_retain)),
    second = do.call(gt_fit, list(data, model_formula, control = lean_retain)),
    first = do.call(gt_fit, list(model_formula, data, control = lean_retain)),
    quoted = do.call(gt_fit, list(data = data, formula = model_formula, control = lean_retain), quote = TRUE),
    design = eval(bquote(gt_fit(data, "y", gt_design("item", "rater", random = .(random_formula)),
                                control = lean_retain)))
  )
}
for (fit in formula_calls(marked)) {
  saved <- unserialize(serialize(fit, NULL))
  expect(!holds_any(saved), "a recorded formula must not retain the caller's observations")
  refitted <- update(saved, data = marked)
  expect(identical(gt_components(refitted), gt_components(saved)),
         "a restored formula call refits with replacement data")
}
# A preflight report records its call and never the data. The unused column
# travels with the data frame, so its bytes show whether the frame was kept.
holds_note <- function(object)
  length(grepRaw(note_bytes, serialize(object, NULL, xdr = TRUE), fixed = TRUE)) > 0
preflight_calls <- function(data) {
  force(data)
  model_formula <- y ~ item + rater
  random_formula <- ~ item + rater
  list(
    named = do.call(gt_preflight, list(data = data, formula = model_formula, max_examples = 0)),
    second = do.call(gt_preflight, list(data, model_formula, max_examples = 0)),
    quoted = do.call(gt_preflight, list(data = data, formula = model_formula, max_examples = 0), quote = TRUE),
    design = eval(bquote(gt_preflight(data, "y", gt_design("item", "rater", random = .(random_formula)),
                                      max_examples = 0)))
  )
}
for (report in preflight_calls(marked))
  expect(!holds_note(unserialize(serialize(report, NULL))),
         "a saved preflight report must not retain the caller's data frame")
kept <- do.call(gt_fit, list(data = marked, outcomes = "y", design = design))
expect(holds_any(kept) && is.data.frame(kept$call$data), "with data retained, the recorded call is left as it was")

expect(identical(gt_reliability(lean)$per_trait, gt_reliability(reml)$per_trait),
       "reliability is unchanged by retention")
expect(identical(gt_dstudy(lean, data.frame(rater = c(2, 4, 8)))$results,
                 gt_dstudy(reml, data.frame(rater = c(2, 4, 8)))$results),
       "a decision study is unchanged by retention")
expect(identical(gt_components(lean, correlation = TRUE),
                 gt_components(reml, correlation = TRUE)),
       "correlations are unchanged: the observed outcome scale is always kept")
expect(identical(summary(lean)$variances, summary(reml)$variances),
       "the source-variance table is unchanged by retention")
expect(identical(gt_diagnostics(lean), gt_diagnostics(reml)),
       "every diagnostic decision and reason is unchanged by retention")
expect(identical(logLik(lean), logLik(reml)), "the log likelihood is unchanged")
expect(identical(gt_component_vcov(lean), gt_component_vcov(reml)),
       "the sampling covariance is unchanged")
expect(identical(lean$panel$counts, c(item = 20L, rater = 4L)),
       "the panel summary records the observed level counts")

# Defaults keep everything, so an existing call is unaffected.
expect(all(gt_control()$retain), "every retention default is TRUE")
expect(!is.null(reml$data) && !is.null(reml$model) && !is.null(reml$session),
       "a default fit keeps its data, model, and session record")

# Discrete fits keep the decisions that matter after dropping their payloads.
lean_binary <- suppressWarnings(gt_fit(discrete_panel, "b", reduced, gt_family("binary"),
  control = gt_control(discrete = list(maxit = 200L),
                       retain = list(data = FALSE, model = FALSE, retry_log = FALSE))))
expect(is.null(lean_binary$conditional_eta) && is.null(lean_binary$conditional_probabilities),
       "dropping the model removes the discrete per-observation matrices")
expect(identical(gt_diagnostics(lean_binary)$acceptance_failures,
                 gt_diagnostics(binary)$acceptance_failures),
       "discrete acceptance reasons survive dropping the attempt payloads")
expect(identical(gt_reliability(lean_binary, scale = "latent")$per_trait,
                 gt_reliability(binary, scale = "latent")$per_trait),
       "discrete latent reliability is unchanged by retention")
expect(length(gt_diagnostics(lean_binary)$diagnostics$attempts) ==
         length(gt_diagnostics(binary)$diagnostics$attempts),
       "every attempt is still recorded, only its payload is dropped")
expect(is.null(gt_diagnostics(lean_binary)$diagnostics$attempts[[1L]]$raw_result),
       "the bulky raw optimizer result is the part that is dropped")
expect(!is.null(gt_diagnostics(lean_binary)$diagnostics$attempts[[1L]]$label),
       "an attempt keeps the label that identifies it")

# Invalid retention settings fail before anything is fitted.
expect_error(gt_control(retain = list(nonsense = TRUE)), "Unsupported retention setting",
             "an unknown retention switch")
expect_error(gt_control(retain = list(data = "no")), "must be TRUE or FALSE",
             "a non-logical retention switch")
expect_error(gt_control(retain = list(data = NA)), "must be TRUE or FALSE",
             "a missing retention switch")
expect_error(gt_control(retain = list(TRUE)), "uniquely named", "an unnamed retention switch")

cat("PASS: retention controls reduce fit size without changing any reported result.\n")
