# Integrate recorded-score moments of a baseline-category logistic-normal model.
# Uniform points are digit-permuted Halton points. Fixed shifts make results
# reproducible and keep nodes identical when a fitted parameter is perturbed.
.gt_halton_permutation <- function(base) {
  if (base == 2L) return(0:1)
  half <- base %/% 2L
  if (base %% 2L == 0L) {
    first <- 2L * .gt_halton_permutation(half)
    return(c(first, first + 1L))
  }
  smaller <- .gt_halton_permutation(base - 1L)
  append(smaller + as.integer(smaller >= half), half, after = half)
}

.gt_halton_points <- function(draws, dimension) {
  points <- matrix(0, draws, dimension)
  primes <- integer(dimension)
  candidate <- 2L
  for (j in seq_len(dimension)) {
    divisors <- primes[primes > 0L & primes <= sqrt(candidate)]
    while (any(candidate %% divisors == 0L)) {
      candidate <- candidate + 1L
      divisors <- primes[primes > 0L & primes <= sqrt(candidate)]
    }
    base <- primes[j] <- candidate
    candidate <- candidate + 1L
    permutation <- .gt_halton_permutation(base)
    index <- seq_len(draws)
    place <- 1 / base
    while (any(index > 0L)) {
      points[, j] <- points[, j] + place * permutation[1L + index %% base]
      index <- index %/% base
      place <- place / base
    }
  }
  points
}

.gt_observed_nominal_nodes <- function(dimension, integration = list()) {
  if (!is.list(integration) || (length(integration) &&
      (is.null(names(integration)) || anyDuplicated(names(integration)) ||
       !all(names(integration) %in% c("draws", "shifts")))))
    stop("Nominal integration accepts a list with named draws and shifts.", call. = FALSE)
  draws <- if (is.null(integration$draws)) 262144L else integration$draws
  shifts <- if (is.null(integration$shifts)) 8L else integration$shifts
  for (value in list(draws, shifts)) {
    if (length(value) != 1L || !is.numeric(value) || !is.finite(value) ||
        value < 1L || value != floor(value) || value > .Machine$integer.max)
      stop("Nominal integration draws and shifts must be positive integers.", call. = FALSE)
  }
  if (draws < 32L || shifts < 2L)
    stop("Use at least 32 draws and two shifts for nominal integration.", call. = FALSE)
  # Account for the cached normal nodes and the live point-construction tables.
  node_bytes <- as.double(draws) * (2 * dimension) * (shifts + 4) * 8
  if (node_bytes > 512 * 1024^2)
    stop("Nominal integration nodes exceed 512 MiB; reduce draws or shifts.", call. = FALSE)
  points <- .gt_halton_points(draws, 2L * dimension)
  # Park--Miller integer arithmetic is exact in R doubles for this multiplier.
  state <- 72831
  nodes <- vector("list", shifts)
  for (j in seq_len(shifts)) {
    shift <- numeric(ncol(points))
    for (k in seq_along(shift)) {
      state <- (48271 * state) %% 2147483647
      shift[k] <- state / 2147483647
    }
    u <- sweep(points, 2L, shift, "+") %% 1
    u[] <- pmax(.Machine$double.eps, pmin(1 - .Machine$double.eps, u))
    nodes[[j]] <- matrix(stats::qnorm(u), nrow = draws)
  }
  nodes
}

# A symmetric square root also works for singular covariances. Unlike using
# the eigenvectors directly as normal axes, it does not inherit arbitrary
# eigenvector signs, or rotations within a repeated eigenspace.
.gt_observed_psd_root <- function(covariance, tolerance) {
  e <- eigen((covariance + t(covariance)) / 2, symmetric = TRUE)
  if (min(e$values) < -tolerance)
    stop("A nominal overlap gives a non-positive-semidefinite covariance.", call. = FALSE)
  tcrossprod(sweep(e$vectors, 2L, sqrt(pmax(e$values, 0)), "*"), e$vectors)
}

.gt_observed_softmax_score <- function(logits, intercepts, scores, marginal = FALSE) {
  eta <- sweep(logits, 2L, intercepts, "+")
  offset <- rep(0, nrow(eta))
  for (j in seq_len(ncol(eta))) offset <- pmax(offset, eta[, j])
  odds <- exp(eta - offset)
  reference <- exp(-offset)
  denominator <- reference + rowSums(odds)
  first <- drop(odds %*% scores[-1L] + reference * scores[1L]) / denominator
  if (!marginal) return(first)
  probability <- c(mean(reference / denominator), colMeans(odds / denominator))
  center <- sum(probability * scores)
  list(first = first, center = center, variance = sum(probability * (scores - center)^2))
}

.gt_observed_nominal_moments <- function(intercepts, codes, total, shared,
                                          integration = list()) {
  q <- length(intercepts)
  # Using the fitted level names puts equivalent reference codings on one
  # basis. The node coordinates then stay fixed even if a user reverses or
  # otherwise changes the numeric weights assigned to those categories.
  labels <- names(codes)
  category_order <- if (is.null(labels)) order(codes, method = "radix") else
    order(labels, method = "radix")
  basis <- rbind(0, diag(q))
  contrast <- sweep(basis[category_order[-1L], , drop = FALSE], 2L,
                    basis[category_order[1L], ], "-")
  intercepts <- drop(contrast %*% intercepts)
  total <- contrast %*% total %*% t(contrast)
  shared <- lapply(shared, function(x) contrast %*% x %*% t(contrast))
  unit <- diff(range(codes))
  scores <- as.numeric((codes[category_order] - min(codes)) / unit)
  tolerance <- 100 * .Machine$double.eps * max(1, max(abs(total))) * q
  total_root <- .gt_observed_psd_root(total, tolerance)
  if (all(total == 0)) {
    m <- .gt_observed_softmax_score(matrix(0, 1L, q), intercepts, scores, TRUE)
    if (any(vapply(shared, function(v) any(v != 0), logical(1))))
      stop("A zero total covariance requires zero covariance for every overlap.", call. = FALSE)
    shifts <- if (!is.null(integration$nodes)) length(integration$nodes) else
      if (is.null(integration$shifts)) 8L else integration$shifts
    variance <- m$variance * unit^2
    covariances <- stats::setNames(numeric(length(shared)), names(shared))
    shift_moments <- matrix(rep(c(variance, covariances), each = shifts), nrow = shifts)
    return(list(variance = variance, covariances = covariances, shift_moments = shift_moments))
  }
  roots <- lapply(shared, function(v) list(
    plus = .gt_observed_psd_root((total + v) / 2, tolerance),
    minus = .gt_observed_psd_root((total - v) / 2, tolerance),
    zero = all(v == 0), full = all(v == total),
    fraction = sum(diag(v)) / sum(diag(total))))
  nodes <- integration$nodes
  if (is.null(nodes)) nodes <- .gt_observed_nominal_nodes(q, integration)
  per_shift <- vapply(nodes, function(z) {
    z1 <- z[, seq_len(q), drop = FALSE]
    z2 <- z[, q + seq_len(q), drop = FALSE]
    at_mean <- .gt_observed_softmax_score(z1 %*% total_root, intercepts, scores, TRUE)
    mu <- at_mean$center
    variance <- at_mean$variance
    full_cov <- mean((at_mean$first - mu)^2)
    pair_cov <- function(average, difference) {
      left <- .gt_observed_softmax_score(average + difference, intercepts, scores)
      right <- .gt_observed_softmax_score(average - difference, intercepts, scores)
      mean((left - mu) * (right - mu))
    }
    # At zero overlap independent ratings have zero covariance. Subtract
    # that known control variate, tapering its weight to zero at full overlap.
    independent <- pair_cov(z1 %*% (total_root / sqrt(2)), z2 %*% (total_root / sqrt(2)))
    covariances <- vapply(roots, function(r) {
      if (r$zero) return(0)
      if (r$full) return(full_cov)
      pair_cov(z1 %*% r$plus, z2 %*% r$minus) - (1 - r$fraction) * independent
    }, numeric(1))
    c(variance, covariances)
  }, numeric(length(shared) + 1L))
  shift_moments <- t(per_shift) * unit^2
  moments <- colMeans(shift_moments)
  list(variance = unname(moments[1L]),
       covariances = stats::setNames(as.numeric(moments[-1L]), names(shared)),
       shift_moments = shift_moments)
}
