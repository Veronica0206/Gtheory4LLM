# Documentation policy: man/*.Rd and NAMESPACE are hand written and are
# the only source of truth. These comments describe the code for readers;
# they are deliberately not roxygen, so running roxygen2 cannot replace the
# richer Rd pages or drop the S3 methods registered in NAMESPACE.

# Object-cluster bootstrap of an accepted fit.
#
# Each replicate resamples the objects of measurement with replacement. A
# drawn object keeps every one of its rows, so its complete instrumentation
# panel travels with it, and an object drawn more than once enters as that
# many distinct objects. The resample is refitted with the fit's own design,
# families, estimator and covariance structures. Its original controls are the
# default; explicit controls govern refit numerics and acceptance thresholds.
# Refused and failed refits are recorded and never stand in for accepted ones;
# resampling continues until
# the requested number of accepted refits or the attempt budget is reached.
#
# Every object must share one instrumentation layout: the same facet-level
# combinations, as often, with the same outcomes observed. Objects that share
# one partial layout keep it in every resample. When the layouts differ, a
# level confined to some objects is lost from every resample that omits them,
# and that is a different procedure, so such a fit is refused.
#
# The facet levels are the observed ones in every replicate, so the intervals
# describe object sampling conditional on the instrumentation panel. They do
# not reflect that the evaluators, prompts or other facet levels were
# themselves a sample. No resampling scheme reproduces the sampling of a
# crossed random design exactly (McCullagh, 2000); resampling the object facet
# is the boot-p procedure of Brennan (2001).
#
# Every attempt draws from its own seed, taken from one stream fixed by
# `seed`, so a replicate does not depend on the number of cores, on how
# attempts are batched, or on the attempt budget. The leave-one-object-out
# refits for BCa acceleration take their retry seeds from the same stream. An
# explicit Gaussian retry seed in the controls is used for every refit
# instead, as in gt_fit(); the record shows the seed a refit used.

# Fewer finite replicate estimates than this leave an interval unavailable.
.GT_BOOTSTRAP_MINIMUM <- 50L

gt_bootstrap <- function(fit, replicates = 1000L, seed, max_attempts = 2L * replicates,
                         jackknife = FALSE, warm_start = TRUE, cores = 1L,
                         data = NULL, control = NULL) {
  .gt_require_fit(fit)
  if (!.gt_fit_usable(fit))
    stop("A bootstrap requires a numerically accepted fit. Inspect gt_diagnostics(fit) first.", call. = FALSE)
  if (!is.null(fit$design$batch))
    stop("Declared batches tie items to shared calls; resampling items would break that layout, ",
         "so this fit cannot be bootstrapped by object.", call. = FALSE)
  count <- function(x, name, minimum) {
    if (!is.numeric(x) || length(x) != 1L || !is.finite(x) || x != floor(x) || x < minimum ||
        x > .Machine$integer.max)
      stop(name, " must be one whole number of at least ", minimum, ".", call. = FALSE)
    as.integer(x)
  }
  replicates <- count(replicates, "replicates", 1L)
  max_attempts <- count(max_attempts, "max_attempts", replicates)
  cores <- count(cores, "cores", 1L)
  if (missing(seed)) stop("seed is required, so the replicates can be reproduced.", call. = FALSE)
  seed <- .gt_sim_integer(seed, "seed", 0L)
  for (name in c("jackknife", "warm_start")) {
    value <- get(name)
    if (!is.logical(value) || length(value) != 1L || is.na(value))
      stop(name, " must be TRUE or FALSE.", call. = FALSE)
  }
  if (cores > 1L && identical(.Platform$OS.type, "windows"))
    stop("cores > 1 uses forked processes, which Windows does not provide; use cores = 1.", call. = FALSE)
  if (is.null(control)) control <- fit$control
  if (!inherits(control, "gt_control")) stop("control must be created by gt_control().", call. = FALSE)
  .gt_bootstrap_model_control(fit, control)
  data <- .gt_bootstrap_data(fit, data)
  object <- fit$design$object
  labels <- unique(data[[object]])
  rows_by_object <- split(seq_len(nrow(data)), factor(match(data[[object]], labels), levels = seq_along(labels)))
  if (!.gt_bootstrap_common_layout(data, fit$design$facets, fit$outcomes, rows_by_object))
    stop("The objects do not share one instrumentation layout (the same facet-level combinations, ",
         "as often, with the same outcomes observed). A resample of this panel could lose ",
         "a facet level confined to the objects it omits, so it cannot be bootstrapped by object.", call. = FALSE)
  n <- length(labels)
  # The leave-one-out retry seeds come first, then one resampling seed and one
  # retry seed per attempt; the stream's prefix does not depend on its length.
  seeds <- .gt_sim_rng(seed, sample.int(.Machine$integer.max, n + 2L * max_attempts))
  # The retry seed a refit uses: an explicit Gaussian one in the controls, or
  # else the stream's. The exact engine seeds its restarts with it; the lme4
  # route records it, and its one restart is deterministic.
  explicit <- if (.gt_is_gaussian(fit)) control$gaussian$retry_seed
  retry_of <- function(drawn) if (is.null(explicit)) drawn else as.integer(explicit)
  refit <- function(draw, retry_seed) .gt_bootstrap_refit(fit,
    .gt_bootstrap_sample(data, object, rows_by_object, draw), control, retry_seed, warm_start)
  attempt <- function(k) {
    draw <- .gt_sim_rng(seeds[[n + 2L * k - 1L]], sample.int(n, n, replace = TRUE))
    used <- retry_of(seeds[[n + 2L * k]])
    c(list(attempt = k, seed = seeds[[n + 2L * k - 1L]], retry_seed = used), refit(draw, used))
  }
  done <- list()
  accepted <- 0L
  next_attempt <- 1L
  while (accepted < replicates && next_attempt <= max_attempts) {
    batch <- seq.int(next_attempt, min(max_attempts, next_attempt + max(replicates - accepted, cores) - 1L))
    done <- c(done, .gt_bootstrap_map(batch, attempt, cores))
    accepted <- sum(vapply(done, function(x) identical(x$status, "accepted"), logical(1)))
    next_attempt <- max(batch) + 1L
  }
  # Only the attempts up to the last accepted replicate that is used are kept,
  # so parallel surplus never changes the result or its record.
  status <- vapply(done, `[[`, character(1), "status")
  used <- which(status == "accepted")[seq_len(min(accepted, replicates))]
  cutoff <- if (length(used) == replicates) max(used) else length(done)
  done <- done[seq_len(cutoff)]
  kept <- done[vapply(done, function(x) identical(x$status, "accepted"), logical(1))]
  leave_one_out <- if (jackknife) {
    out <- .gt_bootstrap_map(seq_len(n), function(i) {
      used <- retry_of(seeds[[i]])
      c(list(attempt = i, seed = NA_integer_, retry_seed = used), refit(setdiff(seq_len(n), i), used))
    }, cores)
    list(components = lapply(out, function(x) if (identical(x$status, "accepted")) x$components),
         records = .gt_bootstrap_records(out, labels),
         complete = all(vapply(out, function(x) identical(x$status, "accepted"), logical(1))))
  }
  records <- .gt_bootstrap_records(done)
  structure(list(unit = object, objects = n, replicates = replicates,
    accepted = length(kept), attempts = length(done),
    components = lapply(kept, `[[`, "components"), records = records,
    jackknife = leave_one_out,
    original = list(outcomes = fit$outcomes, components = fit$covariance_components,
                    minus2loglik = fit$minus2loglik, estimator = fit$estimator,
                    observation_identity = .gt_bootstrap_fit_identity(fit)),
    settings = list(seed = seed, max_attempts = max_attempts, warm_start = warm_start, cores = cores,
      jackknife = jackknife, requested_control = control,
      refit_control = .gt_bootstrap_refit_control(fit, control, NULL, warm_start),
      retry_seed_policy = if (is.null(explicit)) "Per-attempt retry seeds are recorded in records and jackknife$records."
        else "The explicit Gaussian retry_seed in requested_control is used for every refit."),
    interpretation = paste("Object bootstrap: objects resampled with replacement, each with its",
      "complete instrumentation panel, every resample refitted under the fit's model",
      "and recorded refit controls. Intervals describe object sampling conditional on the observed",
      "instrumentation levels and on numerical acceptance; they do not reflect sampling of",
      "the facet levels.")), class = "gt_bootstrap")
}

# Numerical controls may change between the original fit and its refits, but
# fixing, freeing or changing a source covariance changes the statistical
# model. Compare matrices in fitted latent-dimension order, so a named copy
# with reordered sources or axes still denotes the same model.
.gt_bootstrap_model_control <- function(fit, control) {
  if (.gt_is_gaussian(fit)) return(invisible(control))
  original <- fit$control$discrete$fixed_covariance
  requested <- control$discrete$fixed_covariance
  if (is.null(original) && is.null(requested)) return(invisible(control))
  mismatch <- function() stop("Bootstrap control must preserve the fit's fixed_covariance specification; ",
    "do not add, remove or change fixed source matrices.", call. = FALSE)
  if (is.null(original) || is.null(requested)) mismatch()
  components <- fit$covariance_components
  sources <- names(components)
  dimensions <- rownames(components[[1L]])
  q <- nrow(components[[1L]])
  canonical <- function(fixed) {
    if (!is.list(fixed) || is.null(names(fixed)) || anyNA(names(fixed)) ||
        anyDuplicated(names(fixed)) || !setequal(names(fixed), sources)) mismatch()
    lapply(fixed[sources], function(x) {
      if (!is.matrix(x) || !is.numeric(x) || !identical(dim(x), c(q, q)) ||
          any(!is.finite(x))) mismatch()
      if (!is.null(rownames(x)) || !is.null(colnames(x))) {
        if (any(vapply(dimnames(x), function(labels) is.null(labels) || anyNA(labels) ||
            any(!nzchar(labels)) || anyDuplicated(labels) ||
            !setequal(labels, dimensions), logical(1)))) mismatch()
        x <- x[dimensions, dimensions, drop = FALSE]
      }
      as.double(x)
    })
  }
  if (!identical(canonical(original), canonical(requested))) mismatch()
  invisible(control)
}

# The modelled data: the fit's own, or an authenticated copy in fitted row order.
.gt_bootstrap_data <- function(fit, data) {
  if (is.null(data)) {
    if (!is.data.frame(fit[["data"]]))
      stop("This fit was stored without its data (retain = list(data = FALSE)); supply data =, ",
           "the data frame it was fitted to.", call. = FALSE)
    data <- .gt_bootstrap_labels(fit, fit[["data"]])
  }
  columns <- c(fit$design$object, fit$design$facets, fit$outcomes)
  if (!is.data.frame(data) || anyDuplicated(names(data)) || !all(columns %in% names(data)))
    stop("data must be a data frame with the fit's object, facet and outcome columns.", call. = FALSE)
  panel <- .gt_panel_summary(data[columns], fit$design)
  recorded <- fit$panel
  if (!is.list(recorded) || !identical(as.integer(panel$counts), as.integer(recorded$counts)) ||
      !identical(panel$rows, recorded$rows) || !identical(panel$observed_cells, recorded$observed_cells))
    stop("data does not describe the panel this fit was made from.", call. = FALSE)
  # Accept original labels or the fit's retained binary codes. Resolution uses
  # the original category order; changing an ID or outcome is never just a
  # matching panel shape. Row order is part of the bootstrap's seed semantics.
  data <- .gt_bootstrap_labels(fit, data[columns])
  resolved <- .gt_resolve_families(data, fit$outcomes, fit$families)$data
  canonical <- .gt_model_data_canonical(resolved, fit$design, fit$outcomes, fit$families)
  if (is.data.frame(fit[["data"]])) {
    expected <- .gt_model_data_canonical(fit[["data"]], fit$design, fit$outcomes, fit$families)
    if (!identical(canonical, expected))
      stop("data does not match the fitted observations and design IDs in their original row order.", call. = FALSE)
  } else {
    identity <- fit[["observation_identity"]]
    if (!is.list(identity) || !identical(identity$version, 2L) ||
        !identical(identity$algorithm, "sha256") || length(identity$sha256) != 1L)
      stop("This saved fit has no verifiable data identity in the current format and retained no data; ",
        "version 1 identities cannot recover exact numeric IDs. Refit the original data before bootstrapping.", call. = FALSE)
    if (!identical(.gt_model_data_identity(canonical), identity))
      stop("data does not match the fitted observations and design IDs in their original row order.", call. = FALSE)
  }
  .gt_bootstrap_labels(fit, resolved)
}

# Whether every object carries the same multiset of facet-level combinations,
# each with the same outcomes observed. The outcome masks are unnamed: an
# outcome may be called sep, collapse or recycle0, which paste() would
# otherwise read as its own arguments.
.gt_bootstrap_common_layout <- function(data, facets, outcomes, rows_by_object) {
  cells <- do.call(paste, c(list(.gt_tuple_key(data, facets)),
                            unname(lapply(data[outcomes], function(x) as.integer(is.na(x)))),
                            list(sep = "|")))
  layouts <- vapply(rows_by_object, function(rows) paste(sort(cells[rows]), collapse = "\n"), character(1))
  length(unique(layouts)) == 1L
}

# The retained frame holds each binary outcome as its 0/1 code over the
# recorded levels. Refits go through gt_fit(), which reads numeric binary input
# as the labels "0" and "1", so codes over any other labels are returned to
# those labels, in the recorded order; the second level stays the coded 1.
.gt_bootstrap_labels <- function(fit, data) {
  for (outcome in fit$outcomes) {
    spec <- fit$families[[outcome]]
    x <- data[[outcome]]
    if (identical(spec$family, "binary") && !identical(spec$levels, c("0", "1")) &&
        is.numeric(x) && all(x %in% c(0, 1)))
      data[[outcome]] <- factor(spec$levels[x + 1L], levels = spec$levels)
  }
  data
}

# One resample: the drawn objects' rows, each draw a distinct object.
.gt_bootstrap_sample <- function(data, object, rows_by_object, draw) {
  pieces <- rows_by_object[draw]
  sample <- data[unlist(pieces, use.names = FALSE), , drop = FALSE]
  rownames(sample) <- NULL
  sample[[object]] <- factor(rep(seq_along(draw), lengths(pieces)), levels = seq_along(draw))
  sample
}

# Refit one resample with the fit's specification; keep only what the
# intervals need and what the record reports.
.gt_bootstrap_refit_control <- function(fit, control, retry_seed, warm_start) {
  gaussian <- .gt_is_gaussian(fit)
  # Observed information plays no part in acceptance, and a replicate needs
  # only its estimates. The lme4 route takes neither setting.
  if (gaussian) {
    if (!identical(control$gaussian$engine, "lme4")) {
      if (is.null(control$gaussian$retry_seed)) control$gaussian$retry_seed <- retry_seed
      control$gaussian$check_hessian <- FALSE
    }
  } else {
    # The original estimates are the primary start, written in the covariance
    # coordinates these controls select; the alternative starts and every
    # acceptance check still apply.
    if (warm_start) control$discrete$start <-
      .gt_bootstrap_start_coordinates(.gt_bootstrap_start(fit), fit, control)
    control$discrete$check_hessian <- FALSE
  }
  control
}

.gt_bootstrap_refit <- function(fit, sample, control, retry_seed, warm_start) {
  control <- .gt_bootstrap_refit_control(fit, control, retry_seed, warm_start)
  gaussian <- .gt_is_gaussian(fit)
  covariance <- if (gaussian) fit$covariance_types[fit$design$terms] else fit$covariance
  residual <- if (gaussian) unname(fit$covariance_types[["Residual"]]) else NULL
  warnings <- 0L
  started <- proc.time()[["elapsed"]]
  refit <- tryCatch(withCallingHandlers(
    .gt_sim_rng(retry_seed, gt_fit(sample, fit$outcomes, fit$design, family = fit$families,
      estimator = fit$estimator, covariance = covariance, residual = residual, control = control)),
    warning = function(w) {
      warnings <<- warnings + 1L
      invokeRestart("muffleWarning")
    }), error = identity)
  seconds <- proc.time()[["elapsed"]] - started
  if (inherits(refit, "error"))
    return(list(status = "error", reason = conditionMessage(refit), seconds = seconds,
                warnings = warnings, deviance = NA_real_, boundary_sources = NA_character_))
  boundary <- .gt_fit_status(refit)$boundary_sources
  record <- list(seconds = seconds, warnings = warnings,
    deviance = if (is.numeric(refit$minus2loglik)) refit$minus2loglik else NA_real_,
    boundary_sources = paste(boundary, collapse = "; "))
  if (!.gt_fit_usable(refit)) {
    failures <- .gt_fit_status(refit)$acceptance_failures
    return(c(list(status = "refused", reason = if (length(failures)) paste(failures, collapse = "; ") else
      "The refit was not numerically accepted."), record))
  }
  c(list(status = "accepted", reason = NA_character_, components = refit$covariance_components), record)
}

# A discrete warm start: the original estimates, except that a source on its
# covariance boundary starts from the original fit's starting values. Started
# on an exact zero factor column, the analytic route could not leave it.
.gt_bootstrap_start <- function(fit) {
  start <- fit$parameters
  initial <- fit$starting_parameters
  boundary <- fit$diagnostics$boundary_sources
  if (!length(boundary) || !identical(names(initial), names(start))) return(start)
  nuisance <- Reduce(`|`, lapply(fit$outcomes, function(o) startsWith(names(start), paste0(o, "::"))),
                     logical(length(start)))
  held <- !nuisance & Reduce(`|`, lapply(boundary, function(s) startsWith(names(start), paste0(s, "::"))),
                             logical(length(start)))
  start[held] <- initial[held]
  start
}

# A warm start in the covariance coordinates the refit controls select. The
# fit's parameters are in the coordinates it was fitted in, and refit controls
# may name others, or leave them at "auto" where the fit named them. The three
# coordinate systems describe one factor per source: direct variances are its
# squared diagonal, Cholesky coordinates are its entries, and log-Cholesky
# coordinates are its entries with the diagonal logged. A zero diagonal entry
# has no logarithm, and it starts at the lower bound of its log-Cholesky
# coordinate, as does an entry whose logarithm lies below that bound: the
# bound the refit controls declare for the coordinate, or else the default.
# No other bound moves a start, and the refit refuses one outside its domain.
# Fixed and exchangeable covariance models have one coordinate system and are
# returned as they are, as is a request the model cannot take, which the refit
# refuses with its own message.
.gt_bootstrap_start_coordinates <- function(start, fit, control) {
  systems <- c("variance", "cholesky", "log_cholesky")
  from <- fit$diagnostics$covariance_parameterization
  # Controls that do not name the coordinates leave them at "auto".
  to <- control$discrete$covariance_parameterization
  if (is.null(to)) to <- "auto"
  if (!is.character(from) || length(from) != 1L || !from %in% systems ||
      !is.character(to) || length(to) != 1L || is.na(to)) return(start)
  components <- fit$covariance_components
  dimensions <- rownames(components[[1L]])
  q <- length(dimensions)
  diagonal <- q == 1L || identical(fit$covariance, "diagonal")
  if (identical(to, "auto")) to <- if (diagonal) "variance" else "cholesky"
  if (identical(to, from) || !to %in% systems || (identical(to, "variance") && !diagonal)) return(start)
  positions <- if (diagonal) cbind(seq_len(q), seq_len(q)) else
    which(lower.tri(matrix(0, q, q), diag = TRUE), arr.ind = TRUE)
  on_diagonal <- rep(positions[, 1L] == positions[, 2L], length(components))
  labels <- function(system) unlist(lapply(names(components), function(s)
    if (identical(system, "variance")) paste0(s, "::variance[", dimensions, "]") else
      paste0(s, "::chol[", dimensions[positions[, 1L]], ",", dimensions[positions[, 2L]], "]")),
    use.names = FALSE)
  recorded <- labels(from)
  if (!all(recorded %in% names(start))) return(start)
  entries <- unname(start[recorded])
  entries[on_diagonal] <- switch(from,
    variance = sqrt(pmax(entries[on_diagonal], 0)),
    cholesky = pmax(entries[on_diagonal], 0),
    log_cholesky = exp(entries[on_diagonal]))
  floors <- rep(-10, length(recorded))
  declared <- if (is.list(control$discrete$parameter_bounds)) control$discrete$parameter_bounds$lower
  if (is.numeric(declared)) {
    at <- match(labels(to), names(declared))
    floors[!is.na(at)] <- declared[at[!is.na(at)]]
  }
  entries[on_diagonal] <- switch(to,
    variance = entries[on_diagonal]^2,
    cholesky = entries[on_diagonal],
    log_cholesky = pmax(log(entries[on_diagonal]), floors[on_diagonal]))
  c(start[!names(start) %in% recorded], setNames(entries, labels(to)))
}

# Serial or forked evaluation. A worker that dies is an error record, never a
# silently missing replicate.
.gt_bootstrap_map <- function(ids, worker, cores) {
  if (cores == 1L || length(ids) == 1L) return(lapply(ids, worker))
  out <- parallel::mclapply(ids, worker, mc.cores = cores, mc.preschedule = FALSE, mc.set.seed = FALSE)
  lapply(seq_along(ids), function(j) {
    x <- out[[j]]
    if (is.list(x) && !is.null(x$status)) return(x)
    list(attempt = ids[[j]], seed = NA_integer_, retry_seed = NA_integer_, status = "error",
         reason = paste("The worker process failed:",
                        if (inherits(x, "try-error")) trimws(as.character(x)) else "no result returned"),
         seconds = NA_real_, warnings = NA_integer_, deviance = NA_real_, boundary_sources = NA_character_)
  })
}

.gt_bootstrap_records <- function(out, labels = NULL) {
  field <- function(name, missing, convert) vapply(out, function(x)
    if (length(x[[name]]) == 1L) convert(x[[name]]) else missing, missing)
  records <- data.frame(attempt = field("attempt", NA_integer_, as.integer),
    seed = field("seed", NA_integer_, as.integer), retry_seed = field("retry_seed", NA_integer_, as.integer),
    status = field("status", NA_character_, as.character), reason = field("reason", NA_character_, as.character),
    seconds = field("seconds", NA_real_, as.numeric), warnings = field("warnings", NA_integer_, as.integer),
    deviance = field("deviance", NA_real_, as.numeric),
    boundary_sources = field("boundary_sources", NA_character_, as.character), stringsAsFactors = FALSE)
  if (!is.null(labels)) {
    names(records)[1L] <- "left_out"
    records$left_out <- as.character(labels)
    records$seed <- NULL
  }
  records
}

print.gt_bootstrap <- function(x, ...) {
  status <- table(factor(x$records$status, levels = c("accepted", "refused", "error")))
  cat("Object bootstrap of", x$objects, paste0(x$unit, "s"), "|", x$accepted, "accepted of",
      x$replicates, "requested |", x$attempts, "attempts\n")
  cat("Attempts:", paste(names(status), status, sep = " ", collapse = ", "), "\n")
  if (!is.null(x$jackknife))
    cat("Leave-one-out refits:", sum(x$jackknife$records$status == "accepted"), "of", x$objects,
        "accepted;", if (isTRUE(x$jackknife$complete)) "BCa acceleration available." else
          "BCa acceleration unavailable.", "\n")
  if (x$accepted < .GT_BOOTSTRAP_MINIMUM)
    cat("Fewer than", .GT_BOOTSTRAP_MINIMUM, "accepted replicates: no interval is available.\n")
  cat("Instrumentation levels are held at those observed; see $interpretation.\n")
  invisible(x)
}

as.data.frame.gt_bootstrap <- function(x, row.names = NULL, optional = FALSE, ...) {
  if (!inherits(x, "gt_bootstrap")) stop("Expected a gt_bootstrap object.", call. = FALSE)
  records <- x$records
  if (!is.null(row.names)) rownames(records) <- row.names
  records
}

# Percentile intervals by default, BCa on request, for every unique entry of
# every source covariance matrix.
summary.gt_bootstrap <- function(object, level = 0.95, interval_type = c("percentile", "bca"), ...) {
  if (!inherits(object, "gt_bootstrap")) stop("Expected a gt_bootstrap object.", call. = FALSE)
  .gt_check_level(level)
  interval <- match.arg(interval_type)
  original <- object$original$components
  rows <- do.call(rbind, lapply(names(original), function(source) {
    M <- original[[source]]
    cells <- which(lower.tri(M, diag = TRUE), arr.ind = TRUE)
    labels <- if (is.null(rownames(M))) as.character(seq_len(nrow(M))) else rownames(M)
    do.call(rbind, lapply(seq_len(nrow(cells)), function(r) {
      i <- cells[r, 1L]
      j <- cells[r, 2L]
      entry <- function(components) {
        value <- components[[source]]
        if (is.matrix(value) && all(dim(value) >= c(i, j))) value[i, j] else NA_real_
      }
      values <- vapply(object$components, entry, numeric(1))
      jack <- if (!is.null(object$jackknife)) vapply(object$jackknife$components, function(x)
        if (is.null(x)) NA_real_ else entry(x), numeric(1))
      bounds <- .gt_bootstrap_interval(M[i, j], values, jack, level, interval)
      data.frame(source = source, row = labels[[i]], column = labels[[j]], estimate = M[i, j],
                 std_error = bounds[["se"]], lower = bounds[["lower"]], upper = bounds[["upper"]],
                 finite = as.integer(bounds[["finite"]]), stringsAsFactors = FALSE)
    }))
  }))
  rownames(rows) <- NULL
  attr(rows, "interval") <- interval
  attr(rows, "level") <- level
  attr(rows, "interpretation") <- object$interpretation
  rows
}

# Bootstrap standard error and percentile or BCa interval of one statistic.
# The interval needs a finite original estimate and at least
# .GT_BOOTSTRAP_MINIMUM finite replicates; BCa also needs every
# leave-one-out estimate. An endpoint whose percentile falls outside
# [1 / (B + 1), B / (B + 1)] has no replicate support and is unavailable.
.gt_bootstrap_interval <- function(original, values, jackknife = NULL, level, interval) {
  finite <- values[is.finite(values)]
  B <- length(finite)
  unavailable <- c(se = NA_real_, lower = NA_real_, upper = NA_real_, finite = B)
  if (!is.finite(original) || B < .GT_BOOTSTRAP_MINIMUM) return(unavailable)
  se <- stats::sd(finite)
  alpha <- (1 - level) / 2
  probabilities <- c(alpha, 1 - alpha)
  if (identical(interval, "bca")) {
    if (is.null(jackknife) || !length(jackknife) || any(!is.finite(jackknife)))
      return(c(se = se, lower = NA_real_, upper = NA_real_, finite = B))
    share <- (sum(finite < original) + 0.5 * sum(finite == original)) / B
    if (share <= 0 || share >= 1) return(c(se = se, lower = NA_real_, upper = NA_real_, finite = B))
    z0 <- stats::qnorm(share)
    deviation <- mean(jackknife) - jackknife
    spread <- sum(deviation^2)
    acceleration <- if (spread > 0) sum(deviation^3) / (6 * spread^1.5) else 0
    z <- stats::qnorm(probabilities)
    denominator <- 1 - acceleration * (z0 + z)
    if (any(denominator <= 0)) return(c(se = se, lower = NA_real_, upper = NA_real_, finite = B))
    probabilities <- stats::pnorm(z0 + (z0 + z) / denominator)
  }
  if (any(!is.finite(probabilities)) || any(probabilities < 1 / (B + 1)) || any(probabilities > B / (B + 1)))
    return(c(se = se, lower = NA_real_, upper = NA_real_, finite = B))
  bounds <- stats::quantile(finite, probabilities, type = 6, names = FALSE)
  c(se = se, lower = bounds[[1L]], upper = bounds[[2L]], finite = B)
}

# The interval type a coefficient call asked for.
.gt_interval_method <- function(bootstrap, interval) {
  if (is.null(interval)) return(if (is.null(bootstrap)) "wald" else "percentile")
  if (!is.character(interval) || length(interval) != 1L || is.na(interval) ||
      !interval %in% c("wald", "percentile", "bca"))
    stop("interval_type must be 'wald', 'percentile' or 'bca'.", call. = FALSE)
  if (identical(interval, "wald") && !is.null(bootstrap))
    stop("A bootstrap was supplied; request interval_type = 'percentile' or 'bca', or omit bootstrap.", call. = FALSE)
  if (!identical(interval, "wald") && is.null(bootstrap))
    stop("Percentile and BCa intervals need bootstrap = gt_bootstrap(fit, ...).", call. = FALSE)
  interval
}

# Legacy fits with retained observations can also authenticate newly created
# bootstraps. A legacy bootstrap without this field keeps its older estimate
# checks, rather than claiming data verification that was never recorded.
.gt_bootstrap_fit_identity <- function(fit) {
  # Retained observations can upgrade an older identity without trusting its
  # lossy encoding. An old digest alone cannot authenticate new bootstraps.
  if (is.data.frame(fit[["data"]]))
    return(.gt_model_data_identity(.gt_model_data_canonical(
      fit[["data"]], fit$design, fit$outcomes, fit$families)))
  identity <- fit[["observation_identity"]]
  if (is.list(identity) && identical(identity$version, 2L) &&
      identical(identity$algorithm, "sha256")) identity else NULL
}

# A bootstrap belongs to the fit whose estimates and modeled data it recorded.
.gt_bootstrap_match <- function(fit, bootstrap) {
  if (!inherits(bootstrap, "gt_bootstrap")) stop("bootstrap must be created by gt_bootstrap().", call. = FALSE)
  if ((!is.null(bootstrap$original[["observation_identity"]]) &&
       !identical(bootstrap$original[["observation_identity"]], .gt_bootstrap_fit_identity(fit))) ||
      !identical(bootstrap$original$outcomes, fit$outcomes) ||
      !identical(bootstrap$original$minus2loglik, fit$minus2loglik) ||
      !identical(bootstrap$original$components, fit$covariance_components))
    stop("This bootstrap was not made from this fit.", call. = FALSE)
  invisible(bootstrap)
}

.gt_bootstrap_uncertainty <- function(bootstrap, interval) {
  bca <- identical(interval, "bca")
  reason <- if (bootstrap$accepted < .GT_BOOTSTRAP_MINIMUM)
    paste0("Only ", bootstrap$accepted, " accepted bootstrap replicates; at least ",
           .GT_BOOTSTRAP_MINIMUM, " are needed.") else
    if (bca && is.null(bootstrap$jackknife))
      "BCa intervals need the leave-one-out refits; rerun gt_bootstrap() with jackknife = TRUE." else
    if (bca && !isTRUE(bootstrap$jackknife$complete))
      "BCa intervals need every leave-one-out refit accepted, and at least one was not." else NA_character_
  list(available = is.na(reason), reason = reason,
       method = paste0("object_bootstrap_", interval),
       boundary_components = character(), restricted_to_interior = FALSE,
       fixed_components = character(), fixed_component_kinds = character(),
       bootstrap = list(unit = bootstrap$unit, accepted = bootstrap$accepted,
                        attempts = bootstrap$attempts, requested = bootstrap$replicates),
       interpretation = bootstrap$interpretation)
}

# Replace the Wald standard errors and intervals of a coefficient table with
# the bootstrap's. Each replicate's coefficients come from the same kernel,
# with that replicate's source covariances and the fit's design and counts.
.gt_bootstrap_coefficients <- function(result, fit, context, counts, score, fixed, level,
                                       bootstrap, interval) {
  values_of <- function(components) {
    if (is.null(components)) return(NULL)
    replicate <- context
    if (!context$gaussian) components$Residual <- context$components$Residual
    replicate$components <- components
    replicate$uncertainty <- list(available = FALSE)
    tryCatch(.gt_reliability_kernel(fit, replicate, counts, score, fixed, level, values_only = TRUE),
             error = function(e) NULL)
  }
  replicates <- lapply(bootstrap$components, values_of)
  leave_one_out <- if (!is.null(bootstrap$jackknife)) lapply(bootstrap$jackknife$components, values_of)
  update <- function(table, part) {
    if (is.null(table)) return(table)
    for (coefficient in c("Erho2", "Phi")) for (r in seq_len(nrow(table))) {
      pick <- function(x) if (is.null(x) || is.null(x[[part]])) NA_real_ else x[[part]][[coefficient]][[r]]
      bounds <- .gt_bootstrap_interval(table[[coefficient]][[r]], vapply(replicates, pick, numeric(1)),
        if (!is.null(leave_one_out)) vapply(leave_one_out, pick, numeric(1)), level, interval)
      table[[paste0(coefficient, "_se")]][[r]] <- bounds[["se"]]
      table[[paste0(coefficient, "_lower")]][[r]] <- bounds[["lower"]]
      table[[paste0(coefficient, "_upper")]][[r]] <- bounds[["upper"]]
    }
    table
  }
  result$per_trait <- update(result$per_trait, "per_trait")
  result$composite <- update(result$composite, "composite")
  result
}
