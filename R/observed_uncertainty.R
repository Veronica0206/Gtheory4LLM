# Observed-code Wald intervals keep thresholds or intercepts in the same
# information matrix as the random-source parameters. Holding any source at its
# fitted boundary changes the scope of the interval and is carried to the table.
.gt_observed_uncertainty <- function(fit, calculate, estimate, level) {
  info <- fit$uncertainty
  empty <- matrix(NA_real_, nrow(estimate), ncol(estimate), dimnames = dimnames(estimate))
  record <- list(available = FALSE, method = NA_character_, reason = NA_character_,
    boundary_components = info$boundary_components, fixed_components = info$fixed_components,
    fixed_component_kinds = info$fixed_component_kinds,
    restricted_to_interior = isTRUE(info$restricted_to_interior) || length(info$fixed_components) > 0L)
  unavailable <- function(reason) {
    record$reason <- reason
    list(se = empty, lower = empty, upper = empty, record = record)
  }
  if (!isTRUE(info$available)) {
    reason <- info$reason
    if (!length(reason) || is.na(reason)) reason <- "Fitted-parameter uncertainty is unavailable."
    return(unavailable(reason))
  }

  tryCatch({
    par <- fit$parameters
    covariance <- info$parameter_covariance
    coordinates <- names(par)
    if (!length(coordinates) || anyDuplicated(coordinates) || any(!is.finite(par)) ||
        !is.matrix(covariance) || !identical(rownames(covariance), coordinates) ||
        !identical(colnames(covariance), coordinates) || any(!is.finite(covariance)) ||
        !isSymmetric(unname(covariance), tol = 1e-8))
      stop("The joint parameter covariance does not match the fitted coordinates.")
    # Older fit records can identify the interior by their nonzero covariance
    # rows without explicitly listing the information-coordinate names.
    free <- if (is.null(info$information_coordinates)) which(diag(covariance) > 0) else
      match(info$information_coordinates, coordinates)
    if (!length(free) || anyNA(free) || anyDuplicated(free) ||
        any(diag(covariance)[free] <= 0) || any(covariance[-free, , drop = FALSE] != 0))
      stop("The free and held coordinates disagree with the fitted information matrix.")
    covariance <- covariance[free, free, drop = FALSE]
    covariance <- (covariance + t(covariance)) / 2
    upper_chol <- chol(covariance)

    # Use the exact parameter mapping that produced the fit. The native setup
    # needs source names and the link dimensions, but no retained training rows.
    outcome <- fit$outcomes[[1L]]
    family <- fit$families[[outcome]]$family
    ordinal <- identical(family, "ordinal")
    dims <- as.character(fit$link_dimensions$dimension)
    block <- list(outcome = outcome, family = family, dims = seq_along(dims))
    setup <- .gt_d_covariance_setup(fit$covariance_components, length(dims), fit$covariance,
      .gt_d_control(fit$control$discrete), dims, list(block))
    location_names <- if (ordinal)
      paste0(outcome, "::threshold_parameter", seq_along(fit$thresholds[[outcome]])) else
      paste0(dims, "::intercept")
    if (!identical(coordinates, c(location_names, names(setup$start))))
      stop("The stored parameters do not match the fitted link and covariance coordinates.")
    location <- seq_along(location_names)
    decode <- function(at) {
      source_factors <- .gt_d_covariance_factors(at[-location], setup)
      components <- lapply(source_factors, function(L) {
        block <- tcrossprod(L)
        dimnames(block) <- list(dims, dims)
        block
      })
      cutpoints <- if (ordinal) .gt_d_thresholds(at[location]) else numeric()
      intercepts <- if (ordinal) numeric(length(dims)) else unname(at[location])
      list(components = components, thresholds = cutpoints, intercepts = intercepts)
    }
    baseline <- decode(par)
    for (s in names(baseline$components))
      if (!isTRUE(all.equal(baseline$components[[s]], fit$covariance_components[[s]],
                            tolerance = 1e-8, check.attributes = FALSE)))
        stop("The parameter map did not reproduce a fitted covariance matrix.")
    if (!isTRUE(all.equal(as.numeric(fit$coefficients), baseline$intercepts, tolerance = 1e-8)) ||
        (ordinal && !isTRUE(all.equal(unname(fit$thresholds[[outcome]]), baseline$thresholds,
                                       tolerance = 1e-8))))
      stop("The parameter map did not reproduce the fitted location or thresholds.")

    # The diagonal of J C J' gives variance on the coefficient scale. Reusing
    # the point integration rule on both sides avoids independent integration
    # noise and includes covariance among every free parameter.
    derivative <- matrix(NA_real_, length(estimate), length(free))
    for (j in seq_along(free)) {
      i <- free[[j]]
      step <- 1e-4 * max(1, abs(par[[i]]))
      if (i > length(location)) {
        k <- i - length(location)
        if (is.finite(setup$lower[k]) && setup$lower[k] == 0)
          step <- min(step, par[[i]]/4)
      }
      if (!is.finite(step) || step <= 0 || par[[i]] + step == par[[i]])
        stop("A free coordinate is too close to its boundary for a central derivative.")
      plus <- minus <- par
      plus[i] <- par[i] + step
      minus[i] <- par[i] - step
      hi <- do.call(calculate, decode(plus))
      lo <- do.call(calculate, decode(minus))
      derivative[, j] <- as.vector((hi - lo) / (2 * step))
    }
    se <- empty
    se[] <- sqrt(rowSums((derivative %*% t(upper_chol))^2))
    limits <- .gt_coefficient_interval(as.vector(estimate), as.vector(se), level)
    if (!any(is.finite(limits$lower)))
      return(unavailable("No interior coefficient has a finite positive delta-method standard error."))
    lower <- upper <- empty
    lower[] <- limits$lower
    upper[] <- limits$upper
    record$available <- TRUE
    record$method <- "observed_code_joint_information_logit_delta"
    list(se = se, lower = lower, upper = upper, record = record)
  }, error = function(e) unavailable(conditionMessage(e)))
}
