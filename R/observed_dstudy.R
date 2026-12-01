# Observed-code D studies integrate pairs of labels under the fitted distribution.
# Distinct, independently generated panels share only the object's stable effect.
# Within one panel, equal instrument indices can share several crossed or nested
# sources. Nonlinear scoring can create interactions absent on the latent scale.

.gt_observed_context <- function(fit, codes, integration) {
  if (length(fit$outcomes) != 1L)
    stop("Observed categorical D studies currently require one fitted outcome.", call. = FALSE)
  if (!is.null(fit$design$batch))
    stop("Observed categorical D studies require an unbatched design. For shared calls use an explicitly defined fixed-layout target.", call. = FALSE)
  model <- .gt_discrete_sim_model(fit)
  object <- fit$design$object
  facets <- fit$design$facets
  panel <- .gt_reliability_panel(fit, c(object, facets))
  if (panel$rows != prod(panel$counts) * model$replicates ||
      any(panel$cell_replication != model$replicates))
    stop("An observed categorical D study requires a complete balanced panel with the declared within-cell replication.", call. = FALSE)
  if (!is.list(integration) || (length(integration) &&
      (is.null(names(integration)) || anyNA(names(integration)) ||
       any(!nzchar(names(integration))) || anyDuplicated(names(integration)))))
    stop("integration must be a uniquely named list of numerical controls.", call. = FALSE)
  block <- model$blocks[[1L]]
  if (is.null(codes) && block$family == "binary") codes <- c(0, 1)
  if (!is.numeric(codes) || is.complex(codes) || !is.null(dim(codes)) ||
      length(codes) != length(block$levels) || any(!is.finite(codes)) ||
      length(unique(codes)) < 2L)
    stop("Supply finite numeric codes for all declared categories, distinguishing at least two.", call. = FALSE)
  if (!is.null(names(codes))) {
    if (anyNA(names(codes)) || anyDuplicated(names(codes)) ||
        !setequal(names(codes), block$levels))
      stop("Named category codes must match every fitted level exactly once.", call. = FALSE)
    codes <- codes[block$levels]
  }
  names(codes) <- block$levels
  if (block$family == "ordinal" && any(diff(codes) <= 0))
    stop("Ordinal codes must increase in the fitted category order.", call. = FALSE)
  span <- max(codes) - min(codes)
  if (!is.finite(span^2) || span^2 == 0)
    stop("Rescale the codes to a numerically supported variance range.", call. = FALSE)
  if (block$family != "categorical") {
    if (length(setdiff(names(integration), "tol")))
      stop("For binary or ordinal D studies the numerical control is integration$tol.", call. = FALSE)
    if (is.null(integration$tol)) integration$tol <- 1e-8
    tol <- integration$tol
    if (!is.numeric(tol) || length(tol) != 1L || !is.finite(tol) || tol < 1e-12 || tol > .01)
      stop("integration$tol must be from 1e-12 to 0.01.", call. = FALSE)
  }
  list(model = model, counts = model$counts[facets], codes = codes, integration = integration)
}

# All facet matches in two draws from the same Cartesian panel. For a nested
# source, local child indices generate a shared effect only if its ancestors
# also match. A within-cell repeat has a newly drawn response residual.
.gt_observed_pairs <- function(model, allocation) {
  facets <- names(allocation)
  nf <- length(facets)
  if (nf > 12L)
    stop("Exact pair enumeration supports up to 12 instrumentation facets (4096 match patterns).", call. = FALSE)
  same <- as.matrix(expand.grid(rep(list(c(FALSE, TRUE)), nf),
    KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE))
  colnames(same) <- facets
  n_patterns <- nrow(same)
  members <- model$members[names(model$components)]
  match_sources <- function(object_matches) {
    matches <- vapply(members, function(term) {
      if (!object_matches && model$design$object %in% term) return(rep(FALSE, n_patterns))
      index <- intersect(facets, term)
      rowSums(same[, index, drop = FALSE]) == length(index)
    }, logical(n_patterns))
    as.matrix(matches)
  }
  within <- match_sources(TRUE)
  between <- match_sources(FALSE)
  # Collapse patterns with identical shared source sets before integration.
  patterns <- rbind(within, between)
  key <- do.call(paste, c(unname(as.list(as.data.frame(patterns))), list(sep = "|")))
  unique_key <- unique(key)
  sharing <- patterns[match(unique_key, key), , drop = FALSE]
  within_id <- match(key[seq_len(n_patterns)], unique_key)
  between_id <- match(key[n_patterns + seq_len(n_patterns)], unique_key)
  weights <- function(id, probability) {
    out <- numeric(length(unique_key))
    sums <- rowsum(probability, id, reorder = FALSE)
    out[as.integer(rownames(sums))] <- sums[, 1L]
    out
  }
  allocation_weights <- vapply(seq_len(nrow(allocation)), function(i) {
    p <- rep(1, n_patterns)
    for (j in seq_len(nf)) {
      prob_match <- 1 / allocation[[j]][i]
      p <- p * ifelse(same[, j], prob_match, 1 - prob_match)
    }
    c(weights(within_id, p), weights(between_id, p))
  }, numeric(2L * nrow(sharing)))
  n <- nrow(sharing)
  list(sharing = sharing, within = t(allocation_weights[seq_len(n), , drop = FALSE]),
       between = t(allocation_weights[n + seq_len(n), , drop = FALSE]),
       object_only = within_id[1L], full_cell = within_id[n_patterns],
       self = 1 / (apply(allocation, 1L, prod) * model$replicates))
}

# Probit thresholds convolve analytically with any independent normal effects.
# For a logit link, integrate independent latent normal effects numerically on
# their actual scale; a Gaussian latent residual would change the fitted model.
.gt_observed_ordered_moments <- function(intercept, cuts, codes, total, shared, link, tol) {
  # Translate and scale before integration, preserving the coefficient under
  # positive affine rescaling and protecting the variance from large offsets.
  span <- max(codes) - min(codes)
  codes <- (codes - min(codes)) / span
  normal_integral <- function(f) stats::integrate(function(z) f(z) * stats::dnorm(z),
    -Inf, Inf, rel.tol = tol, abs.tol = 0, subdivisions = 500L)$value
  # Start from the category at the conditional location. For each boundary
  # integrate the smaller crossing tail, avoiding subtraction from one when
  # rare categories carry almost all of the measurement error.
  cdf <- if (link == "probit") stats::pnorm else stats::plogis
  score_mean <- function(u, scale, values) {
    x <- intercept + u
    result <- values[findInterval(x, cuts) + 1L]
    changes <- diff(values)
    for (k in which(changes != 0)) {
      d <- (x - cuts[k]) / scale
      tail <- cdf(-abs(d))
      result <- result + changes[k] * ifelse(d < 0, tail, -tail)
    }
    pmin(max(values), pmax(min(values), result))
  }
  probability_score <- function(u, sd, values) {
    if (link == "probit") return(score_mean(u, sqrt(1 + sd^2), values))
    if (sd == 0) return(score_mean(u, 1, values))
    # Integrate nonnegative category contributions separately. A centered
    # conditional expectation can be exactly zero under symmetry; demanding
    # relative accuracy on that signed integral would be ill-posed.
    average <- function(weights) {
      if (!any(weights > 0)) return(numeric(length(u)))
      score <- function(z) score_mean(z, 1, weights)
      vapply(u, function(x) normal_integral(function(z) score(x + sd * z)), numeric(1))
    }
    average(pmax(0, values)) - average(pmax(0, -values))
  }
  mu <- probability_score(0, sqrt(total), codes)
  centred <- codes - mu
  variance <- probability_score(0, sqrt(total), centred^2)
  shared_cov <- function(v) {
    if (v == 0) return(0)
    remaining <- sqrt(max(0, total - v))
    # Integrating a centered score directly avoids subtracting two nearly
    # equal marginal moments when little information is shared between rows.
    normal_integral(function(z) probability_score(sqrt(v) * z, remaining, centred)^2)
  }
  covariance <- vapply(shared, shared_cov, numeric(1))
  list(variance = variance * span^2, covariances = covariance * span^2)
}

.gt_observed_dstudy <- function(fit, context, allocation, level, interval_type) {
  model <- context$model
  pair <- .gt_observed_pairs(model, allocation)
  block <- model$blocks[[1L]]
  nominal <- block$family == "categorical"
  integration <- context$integration
  codes <- context$codes
  if (nominal) {
    codes <- codes[c(block$reference, block$categories)]
    integration$nodes <- .gt_observed_nominal_nodes(model$q, integration)
    detail <- list(method = "shifted_halton_normal_pairs", draws = nrow(integration$nodes[[1L]]),
                   shifts = length(integration$nodes))
  } else {
    detail <- list(method = "adaptive_gaussian_integration", tol = integration$tol)
  }
  ratios <- function(variance, cov) {
    universe <- unname(cov[pair$object_only])
    # A pair of draws selecting the *same* recorded response shares its
    # observation residual as well as all latent sources.
    within <- drop(pair$within %*% cov) + pair$self * (variance - cov[pair$full_cell])
    relative <- within - drop(pair$between %*% cov)
    cbind(Erho2 = ifelse(relative > 0, universe / relative, NA_real_),
          Phi = ifelse(within > 0, universe / within, NA_real_))
  }
  moments <- function(components, thresholds, intercepts) {
    components <- components[colnames(pair$sharing)]
    total <- Reduce(`+`, components)
    shared <- lapply(seq_len(nrow(pair$sharing)), function(i)
      Reduce(`+`, components[pair$sharing[i, ]], init = 0 * total))
    if (nominal) {
      .gt_observed_nominal_moments(intercepts, codes, total, shared, integration)
    } else {
      cuts <- if (block$family == "binary") 0 else thresholds
      .gt_observed_ordered_moments(unname(intercepts), cuts, codes, as.numeric(total),
              vapply(shared, as.numeric, numeric(1)), block$link, integration$tol)
    }
  }
  bounded <- function(estimate) {
    # A numerical integration may be unresolved for an extremely small
    # variance. Only trim floating-point roundoff, never a material violation.
    tolerance <- 100 * .Machine$double.eps
    estimate[estimate < -tolerance | estimate > 1 + tolerance] <- NA_real_
    estimate[] <- pmax(0, pmin(1, estimate))
    estimate
  }
  calculate <- function(components, thresholds, intercepts) {
    m <- moments(components, thresholds, intercepts)
    bounded(ratios(m$variance, m$covariances))
  }
  m <- moments(model$components, block$thresholds, model$means)
  estimate <- bounded(ratios(m$variance, m$covariances))
  if (anyNA(estimate))
    warning("A recorded-score variance or coefficient could not be resolved within its theoretical range. The affected estimate is NA. Check the fitted score distribution and integration precision.", call. = FALSE)
  if (identical(interval_type, "none")) {
    empty <- estimate
    empty[] <- NA_real_
    uncertainty <- list(se = empty, lower = empty, upper = empty,
      record = list(available = FALSE, reason = "Point estimates requested (interval_type='none').",
                    method = NA_character_, restricted_to_interior = FALSE))
  } else {
    uncertainty <- .gt_observed_uncertainty(fit, calculate, estimate, level)
  }
  result <- data.frame(design_id = seq_len(nrow(allocation)), kind = "outcome", outcome = fit$outcomes,
    Erho2 = estimate[, 1L], Erho2_se = uncertainty$se[, 1L],
    Erho2_lower = uncertainty$lower[, 1L], Erho2_upper = uncertainty$upper[, 1L],
    Phi = estimate[, 2L], Phi_se = uncertainty$se[, 2L],
    Phi_lower = uncertainty$lower[, 2L], Phi_upper = uncertainty$upper[, 2L],
    row.names = NULL, stringsAsFactors = FALSE)
  if (nominal) {
    shift_ratios <- vapply(seq_len(detail$shifts), function(j) {
      per_shift <- m$shift_moments[j, ]
      as.vector(ratios(per_shift[1L], per_shift[-1L]))
    }, numeric(length(estimate)))
    integration_se <- matrix(apply(shift_ratios, 1L, stats::sd) / sqrt(detail$shifts),
                             nrow = nrow(estimate))
    result$Erho2_integration_se <- integration_se[, 1L]
    result$Phi_integration_se <- integration_se[, 2L]
  }
  structure(list(allocations = allocation, results = result, scale = "observed", score = NULL,
    codes = context$codes, integration = detail, level = level,
    fixed_facets = character(), uncertainty = uncertainty$record, projection = NULL,
    measurements_per_object = apply(allocation, 1L, prod) * model$replicates,
    extrapolated = apply(allocation, 1L, function(x) any(x > context$counts)),
    batch = .gt_batch_status(fit$design), fit_diagnostics = gt_diagnostics(fit)), class = "gt_dstudy")
}
