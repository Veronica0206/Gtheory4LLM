# Refit the three fixed-zero-covariance fits of tests/package-smoke.R, which
# CRAN's Linux arm64 check of 1.0.0 reported, and print what every optimizer
# attempt recorded. Evidence only: it decides nothing, and the package check
# that follows is the gate.
library_path <- commandArgs(trailingOnly = TRUE)[[1L]]
suppressMessages(library(Gtheory4LLM, lib.loc = library_path))
cat("Gtheory4LLM", as.character(utils::packageVersion("Gtheory4LLM", lib.loc = library_path)),
    "|", R.version.string, "|", R.version$platform, "\n")
cat("BLAS:", extSoftVersion()[["BLAS"]], "| LAPACK:", La_library(), La_version(), "\n")
d <- expand.grid(item = 1:8, rater = 1:3, occasion = 1:2)
d$binary <- rep(c(0L, 0L, 1L), length.out = nrow(d))
d$ordinal <- ordered(rep(c("low", "middle", "high"), length.out = nrow(d)),
                     levels = c("low", "middle", "high"))
d$nominal <- factor(rep(c("red", "blue", "blue", "green"), length.out = nrow(d)),
                    levels = c("red", "blue", "green"))
design <- gt_design("item", c("rater", "occasion"), random = ~ item + rater)
fixed <- function(q) gt_control(discrete = list(fixed_covariance =
  list(item = matrix(0, q, q), rater = matrix(0, q, q))))
number <- function(x) if (is.null(x) || !length(x)) "-" else format(x, digits = 6)
status_52 <- 0L
recognized <- 0L
show <- function(label, outcome, family, q) {
  fit <- withCallingHandlers(gt_fit(d, outcome, design, family, control = fixed(q)),
    warning = function(w) {
      cat("WARNING:", conditionMessage(w), "\n")
      invokeRestart("muffleWarning")
    })
  g <- fit$diagnostics
  n <- table(d[[outcome]])
  cat("\n====", label, "====\n")
  cat("numerically_accepted:", fit$numerically_accepted, "| optimizer_completed:", g$optimizer_completed,
      "| acceptance_failures:",
      if (length(g$acceptance_failures)) paste(g$acceptance_failures, collapse = "; ") else "none", "\n")
  cat("minus2loglik minus its closed form:",
      format(fit$minus2loglik + 2 * sum(n * log(n / sum(n))), digits = 3), "\n")
  for (a in g$attempts) {
    stall <- a$line_search_stall
    evaluations <- tryCatch(a$raw_result$counts[[1L]], error = function(e) NULL)
    cat("-- attempt", a$label, "| status", a$optimizer_code, "|", paste(a$optimizer_message, collapse = " "),
        "| function evaluations", number(evaluations), "\n")
    if (identical(a$optimizer_code, 52L)) status_52 <<- status_52 + 1L
    if (is.null(stall)) next
    if (isTRUE(stall$recognized)) recognized <<- recognized + 1L
    cat("   line_search_stall: recognized", stall$recognized,
        "| largest trial reduction", number(stall$largest_trial_reduction),
        "| allowance", number(stall$allowance),
        "| relative parameter change", number(stall$relative_parameter_change),
        "| objective evaluations", number(stall$objective_evaluations),
        "| unusable evaluations", number(stall$invalid_evaluations), "\n")
  }
  invisible(fit)
}
show("binary, logit", "binary", gt_family("binary", "logit"), 1L)
show("ordinal", "ordinal", gt_family("ordinal"), 1L)
show("nominal, reference blue", "nominal", gt_family("categorical", reference = "blue"), 2L)
cat("\nAttempts that ended with status 52:", status_52,
    "| counted as complete under the line-search stall rule:", recognized, "\n")
