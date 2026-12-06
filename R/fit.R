# Documentation policy: man/*.Rd and NAMESPACE are hand written and are
# the only source of truth. These comments describe the code for readers;
# they are deliberately not roxygen, so running roxygen2 cannot replace the
# richer Rd pages or drop the S3 methods registered in NAMESPACE.
# Unified independent-function interface; no package namespace is required.

# Fit one or multiple Gaussian or discrete G-theory outcomes
# outcomes: One or multiple outcome column names. Multiple discrete
#   outcomes are modeled jointly through shared source covariance matrices.
# estimator: ML/REML for Gaussian; ML_Laplace for discrete outcomes.
# residual: Gaussian residual covariance structure. Discrete outcomes
#   use their identified observation models, not a fitted Gaussian residual.
gt_fit <- function(data, outcomes, design = NULL, family = gt_family("gaussian"),
                   estimator = NULL, covariance = "unstructured", residual = NULL,
                   control = gt_control(), formula = NULL, measured = NULL) {
  if (missing(outcomes)) outcomes <- NULL
  arguments <- .gt_formula_arguments(data, outcomes, design, family, !missing(family),
                                     formula, measured)
  data <- arguments$data
  outcomes <- arguments$outcomes
  design <- arguments$design
  family <- arguments$family
  if (!is.data.frame(data) || !nrow(data) || anyDuplicated(names(data)))
    stop("data must be a nonempty data frame with unique column names.", call. = FALSE)
  outcomes <- .gt_design_names(outcomes, "outcomes")
  variables <- c(design$object, design$facets)
  if (length(intersect(outcomes, variables))) stop("Outcome and design columns must differ.", call. = FALSE)
  if (!all(c(variables, outcomes) %in% names(data))) stop("Missing outcome or design columns.", call. = FALSE)
  if (!inherits(control, "gt_control")) stop("control must be created by gt_control().", call. = FALSE)
  for (v in variables) {
    x <- data[[v]]
    if (!is.atomic(x) || anyNA(x) || (is.numeric(x) && any(!is.finite(x))) ||
        length(unique(x)) < 2L) stop("Each design variable needs at least two finite, nonmissing levels: ", v, ".", call. = FALSE)
  }
  resolved <- .gt_resolve_families(data[c(variables, outcomes)], outcomes, family)
  families <- resolved$families
  kinds <- vapply(families, `[[`, character(1), "family")
  if (any(kinds == "gaussian") && !all(kinds == "gaussian"))
    stop("Joint Gaussian-discrete outcomes need an additional observation engine; use all Gaussian or jointly discrete outcomes in this first implementation.", call. = FALSE)
  design <- .gt_resolve_design(resolved$data, design, if (all(kinds == "gaussian")) "gaussian" else "discrete")
  if (all(kinds == "gaussian")) {
    if (is.null(estimator)) estimator <- "REML"
    if (is.null(residual)) residual <- "unstructured"
    call <- if (is.null(design$batch)) NULL else .gt_batch_model(data, design)
    result <- .gt_fit_gaussian(resolved$data, outcomes, design, estimator,
                               covariance, residual, control$gaussian, call = call)
  } else {
    if (is.null(estimator)) estimator <- "ML_Laplace"
    if (!identical(estimator, "ML_Laplace"))
      stop("Discrete fitting currently uses ML_Laplace; Gaussian REML does not apply.", call. = FALSE)
    if (!is.null(residual)) stop("Do not specify a Gaussian residual covariance for discrete outcomes.", call. = FALSE)
    call <- if (is.null(design$batch)) NULL else .gt_batch_model(data, design)
    result <- .gt_fit_discrete(resolved$data, outcomes, design, families,
                               covariance = covariance, control = control$discrete, call = call)
    if (isFALSE(result$converged))
      warning("Discrete fit did not converge under numerical acceptance checks. Inspect gt_diagnostics(fit); coefficients and D studies are unavailable until the fit is numerically accepted.", call. = FALSE)
  }
  if (is.null(result$numerically_accepted)) result$numerically_accepted <- isTRUE(result$converged)
  if (is.null(result$optimizer_completed))
    result$optimizer_completed <- if (!is.null(result$status))
      identical(as.integer(result$status), 0L) else isTRUE(result$converged)
  if (is.null(result$approximation_adequacy)) result$approximation_adequacy <- "exact_balanced_gaussian_likelihood"
  if (is.null(result$uncertainty)) result$uncertainty <- list(available = FALSE,
    reason = "Parameter standard errors are not implemented for this engine.",
    method = NA_character_, boundary_components = character())
  if (is.null(result$engine)) result$engine <- result$backend
  if (is.null(result$nobs)) result$nobs <- nrow(data)
  if (is.null(result$npar)) result$npar <- result$n_model_parameters
  result$loglik <- -result$minus2loglik / 2
  if (is.null(result$coefficients)) result$coefficients <- result$means
  result$families <- families
  result$family <- families
  result$outcomes <- outcomes
  if (is.null(result$design)) result$design <- design
  result$estimator <- estimator
  result$data <- resolved$data
  result$call <- .gt_recorded_call(match.call(), arguments)
  result$N <- nrow(data)
  result$D <- length(outcomes)
  result$control <- control
  # Record the actual fitting session for both engines before applying retention.
  # Older saved fits without this record remain unknown to reporting helpers.
  if (is.null(result[["session"]])) result$session <- utils::sessionInfo()
  # A compact description of the fitted panel, so that reliability and decision
  # studies remain available after the modelled data is dropped. It records
  # what was observed; it never stands in for data that was checked.
  result$panel <- .gt_panel_summary(resolved$data, design)
  # Bind later supplied bootstrap data to the fitted observations even when
  # retention drops them. The signature keeps no row values or identifiers.
  result[["observation_identity"]] <- .gt_model_data_identity(
    .gt_model_data_canonical(resolved$data, design, outcomes, families))
  # One class vector for every engine: the engine subclass first, then gt_fit,
  # so that methods dispatch on either and no backend label leaks into class().
  class(result) <- c(if (all(kinds == "gaussian")) "gt_gaussian_fit" else "gt_discrete_fit", "gt_fit")
  .gt_apply_retention(result, control$retain)
}

# Canonical modeled columns, in fitted row order. Row names, unused columns,
# factor storage and unused factor levels do not change the observations.
# Numeric identifiers retain their exact values, independent of display options.
# Integer/double storage is equivalent; factor/character labels are equivalent.
# Numeric identifiers and their printed labels are deliberately distinct.
# Binary values here are already the codes resolved by gt_fit().
.gt_model_data_canonical <- function(data, design, outcomes, families) {
  variables <- c(design$object, design$facets)
  values <- lapply(data[variables], function(x) {
    if (is.factor(x) || is.character(x)) return(enc2utf8(as.character(x)))
    if (typeof(x) %in% c("integer", "double")) {
      x <- as.double(x)
      x[which(x == 0)] <- 0
      return(x)
    }
    if (is.complex(x)) {
      real <- Re(x)
      imaginary <- Im(x)
      real[which(real == 0)] <- 0
      imaginary[which(imaginary == 0)] <- 0
      return(complex(real = real, imaginary = imaginary))
    }
    if (is.logical(x)) return(as.logical(x))
    if (is.raw(x)) return(as.raw(x))
    stop("Unsupported design identifier type for observation identity.", call. = FALSE)
  })
  for (outcome in outcomes) {
    x <- data[[outcome]]
    values[[outcome]] <- if (families[[outcome]]$family == "gaussian") as.double(x) else
      if (families[[outcome]]$family == "binary") as.integer(x) else enc2utf8(as.character(x))
    # R's exact comparison treats signed zero as the same numeric value;
    # the byte signature must make the same decision.
    if (is.double(values[[outcome]])) values[[outcome]][which(values[[outcome]] == 0)] <- 0
  }
  values
}

# A versioned byte representation, independent of R's serialization header,
# locale and machine endianness. Lengths and missingness distinguish empty
# values and literal "NA" labels. tools ships with R; no hash package is needed.
.gt_model_data_identity <- function(values) {
  connection <- rawConnection(raw(), "wb")
  on.exit(close(connection), add = TRUE)
  writeBin("Gtheory4LLM-modeled-data-v2", connection)
  writeBin(as.integer(length(values)), connection, size = 4L, endian = "big")
  for (name in names(values)) {
    x <- values[[name]]
    writeBin(enc2utf8(name), connection)
    writeBin(typeof(x), connection)
    writeBin(as.double(length(x)), connection, size = 8L, endian = "big")
    writeBin(as.raw(is.na(x)), connection)
    if (anyNA(x)) x[is.na(x)] <- if (is.character(x)) "" else if (is.integer(x)) 0L else 0
    if (is.character(x) || is.raw(x)) writeBin(x, connection) else
      writeBin(x, connection, size = if (is.complex(x)) 16L else
        if (is.integer(x) || is.logical(x)) 4L else 8L, endian = "big")
  }
  list(version = 2L, algorithm = "sha256",
       sha256 = unname(tools::sha256sum(bytes = rawConnectionValue(connection))))
}

# Level counts, row count, and observed cell replication for the fitted panel.
.gt_panel_summary <- function(data, design) {
  dimensions <- c(design$object, design$facets)
  counts <- stats::setNames(vapply(data[dimensions],
    function(x) length(unique(x)), integer(1)), dimensions)
  cells <- table(.gt_tuple_key(data, dimensions))
  list(dimensions = dimensions, counts = counts, rows = nrow(data),
       observed_cells = length(cells),
       cell_replication = sort(unique(as.integer(cells))),
       replicates = design$replicates,
       source = "Recorded when the model was fitted.")
}

# Drop optional components a caller asked not to keep.
#
# Nothing dropped here is used to compute an estimate, a diagnostic decision, a
# coefficient, or a decision study: gt_reliability() and gt_dstudy() work from
# the fitted source covariances, the resolved design, and either the retained
# data or the panel summary recorded above. The record of what was dropped
# stays on the fit, so a later error can say which control removed a component
# rather than reporting it as missing.
.gt_apply_retention <- function(result, retain) {
  if (is.null(retain)) retain <- .gt_retention_defaults
  if (!retain[["data"]]) {
    result$data <- NULL
    # The Gaussian OpenMx model carries the raw outcomes only as summary
    # metadata; the algebra likelihood reads the fixed contrast cross-products
    # and nothing after fitting reads the observations. Dropping the data has
    # to drop those copies too, or a saved fit still holds every observation.
    result$model <- .gt_strip_observations(result$model)
    result$backend_fit <- .gt_strip_observations(result$backend_fit)
    # The recorded call carries whatever the data argument was. Through
    # do.call(), or with the data written inline, that is the whole data frame,
    # unused columns included. update() requires replacement data for this call.
    if (is.call(result$call) && "data" %in% names(result$call)) {
      result$call$data <- as.name("<dropped>")
      result$call <- .gt_detach_call_formulas(result$call)
    }
  }
  if (!retain[["session"]]) result$session <- NULL
  if (!retain[["model"]]) {
    result$model <- NULL
    result$backend_fit <- NULL
    # Keep the observed outcome scale: gt_components(correlation = TRUE) uses
    # it, and it is three numbers rather than the factorial cross-products.
    if (is.list(result[["prepared"]]))
      result$prepared <- result[["prepared"]][intersect(names(result[["prepared"]]),
        c("counts", "N", "D", "means", "outcomes", "facets", "observed_variances"))]
    result$conditional_eta <- NULL
    result$conditional_probabilities <- NULL
  }
  if (!retain[["retry_log"]]) {
    result$retry_log <- NULL
    # Drop the bulky per-attempt payloads, never the fields that say what an
    # attempt did: label, error, optimizer code and message, and objective.
    # Index exactly: `$` partial-matches, and a Gaussian fit has no top-level
    # optimizer element for `$optimizer` to reach for.
    strip <- function(attempt) attempt[setdiff(names(attempt),
      c("raw_result", "optimizer_control", "start", "parameters"))]
    if (is.list(result[["diagnostics"]][["attempts"]]))
      result$diagnostics$attempts <- lapply(result[["diagnostics"]][["attempts"]], strip)
    if (is.list(result[["optimizer"]]) && is.list(result[["optimizer"]][["attempt"]]))
      result$optimizer$attempt <- strip(result[["optimizer"]][["attempt"]])
    if (is.list(result[["diagnostics"]][["stability"]]))
      result$diagnostics$stability$tight_parameters <- NULL
  }
  result$retained <- retain
  result
}

# An evaluated formula embedded by do.call() can carry the whole data frame in
# its environment. Keep the formula for update(), including one-sided formulas
# nested in a recorded gt_design() call, and point it at the global
# environment, which a saved object stores by reference. It stays a formula:
# do.call(quote = TRUE) records quote(<formula>), and a bare call inside
# quote() would reach update() as a call. Ordinary symbols stay unevaluated.
.gt_detach_call_formulas <- function(expr) {
  if (inherits(expr, "formula")) environment(expr) <- globalenv()
  for (i in seq_along(expr)) {
    if (is.call(expr[[i]])) expr[[i]] <- .gt_detach_call_formulas(expr[[i]])
  }
  expr
}

.gt_strip_observations <- function(object) {
  if (methods::is(object, "MxModel") && !is.null(object@data)) object@data <- NULL
  # An lme4 model carries its model frame and cannot be separated from the
  # observations, so dropping the data drops the model with it.
  if (methods::is(object, "merMod")) return(NULL)
  object
}

# Extract model source covariance matrices without changing their scale
gt_components <- function(fit, correlation = FALSE, tolerance = 1e-8) {
  if (!inherits(fit, "gt_fit")) stop("Expected a gt_fit object.", call. = FALSE)
  if (!is.logical(correlation) || length(correlation) != 1L || is.na(correlation))
    stop("correlation must be TRUE or FALSE.", call. = FALSE)
  result <- fit$covariance_components
  if (!is.numeric(tolerance) || length(tolerance) != 1L || !is.finite(tolerance) || tolerance < 0)
    stop("tolerance must be a nonnegative finite number.", call. = FALSE)
  if (correlation) {
    scale <- if (!is.null(fit$prepared$observed_variances)) fit$prepared$observed_variances else NULL
    result <- lapply(result, .gt_covariance_correlation, tolerance = tolerance, scale = scale)
    attr(result, "correlation_tolerance") <- tolerance
    attr(result, "boundary_policy") <- "Correlations involving a variance at or below tolerance times the reference variance scale are NA."
  }
  attr(result, "scale") <- if (all(vapply(fit$families, function(f) f$family == "gaussian", logical(1))))
    "Gaussian observed-score covariance" else "identified latent predictor/contrast covariance"
  attr(result, "interpretation") <- "Cross-category contrasts within one categorical outcome are not separate measured outcomes."
  result
}

# Inspect engine-specific diagnostics without certifying identification
gt_diagnostics <- function(fit) {
  if (!inherits(fit, "gt_fit")) stop("Expected a gt_fit object.", call. = FALSE)
  status <- .gt_fit_status(fit)
  # Engine, optimizer and approximation are three different things: another
  # optimizer is not another engine, and neither changes the approximation.
  adequacy <- as.character(fit$approximation_adequacy)
  approximation <- if (!is.null(fit$diagnostics$approximation)) fit$diagnostics$approximation else
    if (!length(adequacy)) NA_character_ else
    if (adequacy[[1L]] %in% .GT_EXACT_LIKELIHOODS) "None: the likelihood is exact for this design." else
    "First-order Laplace marginal likelihood."
  structure(list(estimator = fit$estimator, engine = if (!is.null(fit$engine)) fit$engine else fit$backend,
       optimizer_completed = fit$optimizer_completed, numerically_accepted = fit$numerically_accepted,
       approximation_adequacy = fit$approximation_adequacy, approximation = approximation,
       optimizer = status$optimizer, optimization_trials = status$optimization_trials,
       selected_attempt = status$selected_attempt,
       acceptance_failures = status$acceptance_failures,
       attempt_failures = status$attempt_failures,
       boundary_sources = status$boundary_sources, parameter_bounds = status$parameter_bounds,
       parameter_map = fit[["diagnostics"]][["parameter_map"]],
       initialization = fit[["diagnostics"]][["square_root_initialization"]],
       # The two records a reader most often wants without opening the engine's
       # private diagnostics: the stationarity check that decided acceptance, and
       # the independent likelihood evaluation where the engine made one.
       # Exact indexing: `$` would partial-match independent_likelihood_matches.
       stationarity = if (!is.null(fit[["diagnostics"]][["outer_stationarity"]]))
         fit[["diagnostics"]][["outer_stationarity"]] else fit[["diagnostics"]][["covariance_stationarity"]],
       likelihood_agreement = fit[["diagnostics"]][["independent_likelihood"]],
       # The discrete outer gradient's route and, for the analytic route, its
       # ledger; NULL for engines without a discrete outer gradient.
       gradient = fit[["diagnostics"]][["gradient"]],
       standard_errors_available = isTRUE(fit$uncertainty$available),
       standard_errors_unavailable_reason = fit$uncertainty$reason,
       component_standard_errors = fit$component_standard_errors,
       diagnostics = fit$diagnostics, declared_aliases = fit$design$aliased_terms,
       data_validation = fit$design$validation_scope,
       stages = .gt_staged_diagnostics(fit),
       batch = .gt_batch_status(fit$design),
       notes = fit$design$notes), class = "gt_diagnostics")
}

# One acceptance rule for every extractor that needs an accepted fit:
# reliability, decision studies, and the model-selection generics.
#
# A Gaussian fit is refused on an explicit failure only. Its acceptance flag is
# derived from convergence when the fit is assembled, so an older object that
# lacks the flag is read as not having failed. A discrete fit must carry an
# affirmative acceptance: its Laplace objective is provisional until the
# engine's own checks pass, and a missing or NA flag on a discrete object is
# not evidence that they did. Each extractor reads this one rule rather than
# interpreting absent evidence its own way.
.gt_fit_usable <- function(fit) {
  if (isFALSE(fit$converged) || isFALSE(fit$numerically_accepted)) return(FALSE)
  families <- vapply(fit$families, `[[`, character(1), "family")
  discrete <- length(families) > 0L && any(families != "gaussian")
  if (!discrete) return(TRUE)
  isTRUE(fit$numerically_accepted)
}

# Summarize existing engine decisions only. This never reruns or relaxes an
# acceptance check, nor interprets an unchecked trial as accepted/rejected.
.gt_fit_status <- function(fit) {
  d <- fit$diagnostics
  selected <- d$selected_attempt
  failures <- d$acceptance_failures
  attempts <- data.frame(attempt = character(), reason = character(), stringsAsFactors = FALSE)
  if (is.data.frame(fit$retry_attempts)) {
    history <- fit$retry_attempts
    selected <- as.character(history$attempt[which(history$returned_fit)])
    for (i in seq_len(nrow(history))) {
      reason <- c(history$error[i], history$external_rejection_reason[i])
      if (!is.na(history$status[i]) && history$status[i] != 0L)
        reason <- c(reason, paste("Optimizer status", history$status[i]))
      reason <- unique(reason[!is.na(reason) & nzchar(reason)])
      if (length(reason)) attempts[nrow(attempts) + 1L, ] <-
        list(as.character(history$attempt[i]), paste(reason, collapse = "; "))
    }
    if (isFALSE(fit$numerically_accepted)) {
      failures <- c(if (isFALSE(fit$optimizer_completed)) "optimizer_incomplete",
        if (isFALSE(d$covariance_stationarity$stationary_within_tolerance))
          "covariance_stationarity_failed",
        if (isFALSE(d$independent_likelihood_matches)) "independent_likelihood_mismatch")
    }
  } else if (length(d$attempts)) {
    for (attempt in d$attempts) {
      reason <- attempt$error
      # A tight attempt counted as complete under the line-search stall rule
      # (R/discrete.R) is neither an error nor a rejection.
      if (!is.null(attempt$optimizer_code) && !is.na(attempt$optimizer_code) &&
          attempt$optimizer_code != 0L && !isTRUE(attempt$line_search_stall$recognized))
        reason <- c(reason, paste("Optimizer status", attempt$optimizer_code),
                    attempt$optimizer_message)
      reason <- unique(reason[!is.na(reason) & nzchar(reason)])
      if (length(reason)) attempts[nrow(attempts) + 1L, ] <-
        list(attempt$label, paste(reason, collapse = "; "))
    }
  }
  if (isFALSE(fit$numerically_accepted) && !length(failures))
    failures <- "numerical_acceptance_failed; inspect engine diagnostics"
  boundaries <- if (!is.null(d$boundary_components))
    names(d$boundary_components)[which(d$boundary_components)] else d$boundary_sources
  list(optimizer = if (!is.null(d$optimizer)) d$optimizer else fit$retry_settings$optimizer,
    optimization_trials = if (!is.null(d$optimization_trials)) d$optimization_trials else fit$optimization_trials,
    selected_attempt = if (length(selected)) selected else NA_character_,
    acceptance_failures = failures, attempt_failures = attempts,
    boundary_sources = boundaries, parameter_bounds = d$parameter_bounds)
}

.gt_print_fit_status <- function(d) {
  show <- function(value, missing = "not recorded") {
    if (!length(value) || all(is.na(value))) missing else paste(value, collapse = ", ")
  }
  cat("Optimizer:", show(d$optimizer), "| Attempts:", show(d$optimization_trials),
      "| Selected attempt:", show(d$selected_attempt, "not identified"), "\n")
  cat("Optimizer completed:", show(d$optimizer_completed),
      "| Numerically accepted:", show(d$numerically_accepted), "\n")
  cat("Likelihood approximation:", show(d$approximation_adequacy), "\n")
  if (isFALSE(d$standard_errors_available) && length(d$standard_errors_unavailable_reason) &&
      !is.na(d$standard_errors_unavailable_reason))
    .gt_cat_wrap("Standard errors: unavailable -", d$standard_errors_unavailable_reason)
  if (length(d$acceptance_failures))
    .gt_cat_wrap("Acceptance failures:", paste(d$acceptance_failures, collapse = "; "))
  cat("Boundary or nearly singular sources:", show(d$boundary_sources, "none recorded"), "\n")
  if (length(d$parameter_bounds))
    cat("Artificial parameter bounds:", paste(d$parameter_bounds, collapse = ", "), "\n")
  if (nrow(d$attempt_failures)) {
    cat("Attempt errors or rejections (including earlier attempts):\n")
    print(utils::head(d$attempt_failures, 6L), row.names = FALSE, right = FALSE)
    if (nrow(d$attempt_failures) > 6L)
      cat("Further attempt details are available from gt_diagnostics(fit).\n")
  }
  if (isFALSE(d$numerically_accepted))
    cat("Returned estimates are diagnostic only; reliability and D studies are unavailable.\n")
  batch <- .gt_batch_status_text(.gt_batch_status_of(d))
  if (length(batch)) cat(batch, "\n")
}

print.gt_fit <- function(x, ...) {
  cat("G-theory fit:", length(x$outcomes), "outcome(s),", x$N, "measurement rows\n")
  cat("Object of measurement:", x$design$object, "| facets:", paste(x$design$facets, collapse = ", "), "\n")
  cat("Families:", paste(vapply(x$families, `[[`, character(1), "family"), collapse = ", "),
      "| Estimator:", x$estimator, "\n")
  cat("Random sources:", length(.gt_fitted_sources(x$design)),
      "| Instrumentation facets:", length(x$design$facets), "\n")
  .gt_print_fit_status(gt_diagnostics(x))
  cat("Inspect gt_diagnostics(fit) for convergence and approximation details.\n")
  invisible(x)
}

summary.gt_fit <- function(object, ...) {
  components <- gt_components(object)
  variances <- do.call(rbind, lapply(names(components), function(source) {
    value <- components[[source]]
    traits <- rownames(value)
    if (is.null(traits)) traits <- seq_len(nrow(value))
    data.frame(source = source, trait = traits, variance = diag(value), row.names = NULL)
  }))
  errors <- object$component_standard_errors
  if (is.data.frame(errors) && nrow(errors) == nrow(variances)) {
    matched <- vapply(seq_len(nrow(variances)), function(i) {
      match(TRUE, errors$component == variances$source[i] &
                  errors$trait == variances$trait[i])
    }, integer(1L))
    variances$std_error <- errors$std_error[matched]
    variances$at_boundary <- errors$at_boundary[matched]
  }
  # The coefficients a summary is asked for. A Gaussian fit's observed-score
  # Erho2 and Phi at the fitted facet counts are computed where the fit allows
  # it, and the reason is kept where it does not. Binary and ordinal fits
  # report latent-response coefficients only on an explicit request, so the
  # summary says how to ask rather than choosing a scale on the user's behalf.
  kinds <- vapply(object$families, `[[`, character(1), "family")
  reliability <- NULL
  reliability_note <- NULL
  if (all(kinds == "gaussian")) {
    reliability <- tryCatch(gt_reliability(object), error = function(error) {
      reliability_note <<- conditionMessage(error)
      NULL
    })
  } else if (any(kinds == "categorical")) {
    reliability_note <- paste("Request gt_reliability(fit, scale = \"latent\"); a nominal outcome's",
      "coefficients are the mean and range of its generalized eigenvalues and need",
      "covariance = \"exchangeable\" or \"unstructured\".")
  } else {
    reliability_note <- "Request gt_reliability(fit, scale = \"latent\") for identified latent-response coefficients."
  }
  structure(list(outcomes = object$outcomes, families = object$families,
       N = object$N, object = object$design$object, facets = object$design$facets,
       random_sources = length(.gt_fitted_sources(object$design)),
       instrumentation_facets = length(object$design$facets),
       estimator = object$estimator, minus2loglik = object$minus2loglik,
       covariance_components = components, variances = variances,
       means = object$means, coefficients = object$coefficients,
       thresholds = object$thresholds, reliability = reliability,
       reliability_note = reliability_note, diagnostics = gt_diagnostics(object)),
    class = "summary.gt_fit")
}

print.summary.gt_fit <- function(x, ..., digits = max(3L, getOption("digits") - 3L)) {
  if (!is.numeric(digits) || length(digits) != 1L || is.na(digits) ||
      !is.finite(digits) || digits < 1 || digits > 22 || digits != as.integer(digits))
    stop("digits must be one integer from 1 to 22.", call. = FALSE)
  cat("G-theory fit summary:", length(x$outcomes), "outcome(s),", x$N, "measurement rows\n")
  cat("Outcomes:", paste(x$outcomes, collapse = ", "), "\n")
  if (!is.null(x$object))
    cat("Object of measurement:", x$object, "| facets:", paste(x$facets, collapse = ", "), "\n")
  cat("Families:", paste(vapply(x$families, `[[`, character(1), "family"), collapse = ", "),
      "| Estimator:", x$estimator, "\n")
  cat("Random sources:", x$random_sources,
      "| Instrumentation facets:", x$instrumentation_facets, "\n")
  .gt_print_fit_status(x$diagnostics)
  cat("-2 log likelihood:", format(x$minus2loglik, digits = digits), "\n")
  if (!is.null(x$variances) && nrow(x$variances)) {
    cat("\nSource variances (", attr(x$covariance_components, "scale"), "):\n", sep = "")
    print(utils::head(x$variances, 20L), row.names = FALSE, digits = digits)
    if (nrow(x$variances) > 20L)
      cat("Further source variances are available in summary(fit)$variances.\n")
  }
  if (!is.null(x$reliability)) {
    r <- x$reliability
    cat("\n")
    .gt_cat_wrap(paste0("Reliability at the fitted facet counts (", r$scale, " scale; ",
        paste(paste(names(r$design), r$design, sep = "="), collapse = ", "), "):"))
    columns <- intersect(c("outcome", "Erho2", "Erho2_lower", "Erho2_upper",
                           "Phi", "Phi_lower", "Phi_upper"), names(r$per_trait))
    print(.gt_drop_empty_columns(utils::head(r$per_trait[columns], 20L)),
          row.names = FALSE, digits = digits)
    .gt_cat_wrap("Erho2: relative comparisons; Phi: absolute decisions.",
                 "gt_dstudy(fit, grid) projects other allocations.")
  } else if (!is.null(x$reliability_note)) {
    cat("\n")
    .gt_cat_wrap("Reliability:", x$reliability_note)
  }
  if (length(x$coefficients)) {
    # An ordinal outcome's location is fixed at zero for identification. It
    # is not an estimate and is not printed as one; coef() already omits it.
    ordinal <- names(x$families)[vapply(x$families, function(f)
      identical(f$family, "ordinal"), logical(1))]
    fixed <- names(x$coefficients) %in% ordinal
    if (any(!fixed)) {
      cat("\nFixed location or contrast estimates:\n")
      print(x$coefficients[!fixed], digits = digits)
    }
    if (any(fixed))
      cat("\nOrdinal location fixed at zero for identification:",
          paste(names(x$coefficients)[fixed], collapse = ", "), "\n")
  }
  if (length(x$thresholds)) {
    cat("\nOrdered thresholds:\n")
    print(x$thresholds, digits = digits)
  }
  notes <- unique(c(x$diagnostics$diagnostics$issues, x$diagnostics$notes))
  if (length(notes)) {
    cat("\nNotes:\n")
    for (note in notes) .gt_cat_wrap(paste0("- ", note))
  }
  cat("\n")
  .gt_cat_wrap("Use gt_components(fit) for full covariance matrices and",
               "gt_diagnostics(fit) for details.")
  invisible(x)
}
