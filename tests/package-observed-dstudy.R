# Small fitted panels exercise the public observed-score D-study interface.
library(Gtheory4LLM)

refuses <- function(expr) inherits(tryCatch({ force(expr); NULL }, error = identity), "error")
panel <- expand.grid(specimen = factor(1:9), judge = factor(1:4))
panel$vote <- factor(rep(c("no", "yes", "yes", "no"), length.out = nrow(panel)),
                     levels = c("no", "yes"))
labels <- c("neutral", "mixed", "severe")
panel$grade <- ordered(rep(labels, length.out = nrow(panel)), levels = labels)
panel$category <- factor(panel$grade, levels = labels)
design <- gt_design("specimen", "judge", random = ~ specimen + judge, full_cell = FALSE)
grid <- data.frame(judge = c(1, 2, 4))
control <- function(a, b) gt_control(discrete = list(
  fixed_covariance = list(specimen = a, judge = b), check_hessian = FALSE))
one <- control(matrix(.7), matrix(.25))
binary <- gt_fit(panel, "vote", design, gt_family("binary", levels = c("no", "yes")), control = one)
ordinal <- gt_fit(panel, "grade", design, gt_family("ordinal", levels = labels), control = one)
nominal <- gt_fit(panel, "category", design,
  gt_family("categorical", levels = labels, reference = "mixed"),
  control = control(matrix(c(.7, .1, .1, .4), 2L), matrix(c(.25, .02, .02, .15), 2L)))
stopifnot(all(vapply(list(binary, ordinal, nominal), function(x) isTRUE(x$numerically_accepted), logical(1L))))

project <- function(fit, ...) gt_dstudy(fit, grid, scale = "observed", interval_type = "none", ...)
b <- project(binary)
b_affine <- project(binary, codes = c(yes = 13, no = -3))
codes <- c(neutral = -2, mixed = 0, severe = 7)
o <- project(ordinal, codes = codes)
o_permuted <- project(ordinal, codes = codes[c(3L, 1L, 2L)])
nominal_grid <- function(codes) project(nominal, codes = codes,
    integration = list(draws = 2048L, shifts = 3L))
n <- nominal_grid(codes)
n_affine <- nominal_grid((11 + 2 * codes)[c(2L, 3L, 1L)])
coefs <- function(x) as.matrix(as.data.frame(x)[c("Erho2", "Phi")])
for (pair in list(list(b, b_affine), list(o, o_permuted), list(n, n_affine))) {
  observed <- coefs(pair[[1L]])
  stopifnot(isTRUE(all.equal(observed, coefs(pair[[2L]]), tolerance = 1e-8)),
            all(is.finite(observed)), all(observed > 0 & observed < 1),
            all(observed[, "Erho2"] > observed[, "Phi"]), all(diff(observed[, "Erho2"]) > 0))
  screen <- gt_dstudy_target(pair[[1L]], 0, rule = "lower")
  stopifnot(all(is.na(screen$meets_target)), all(is.na(screen$fewest_measurements)))
}

# A non-equidistant score vector can change the nominal results; matching
# names is important because the reference category is the middle level.
n_changed <- nominal_grid(c(neutral = -2, mixed = 5, severe = 7))
stopifnot(max(abs(coefs(n) - coefs(n_changed))) > 1e-4)
stopifnot(refuses(project(ordinal, codes = c(neutral = 0, other = 1, severe = 2))),
          refuses(project(ordinal, codes = c(neutral = 0, mixed = 2, severe = 1))),
          refuses(project(nominal, codes = c(1, 1, 1))),
          refuses(gt_dstudy(ordinal, grid, scale = "latent", codes = codes)),
          refuses(gt_dstudy(ordinal, grid, scale = "observed", codes = codes, fixed = "judge")),
          refuses(gt_dstudy(ordinal, grid)))

# A two-outcome model and a genuine incomplete panel require different targets.
joint <- gt_fit(panel, c("vote", "grade"), design,
  family = list(vote = gt_family("binary", levels = c("no", "yes")),
                grade = gt_family("ordinal", levels = labels)),
  control = control(diag(c(.7, .4)), diag(c(.25, .2))))
incomplete <- gt_fit(panel[-1L, ], "grade", design, gt_family("ordinal", levels = labels),
                     control = one)
unaccepted <- ordinal
unaccepted$numerically_accepted <- FALSE
stopifnot(isTRUE(joint$numerically_accepted), isTRUE(incomplete$numerically_accepted),
          refuses(project(joint, codes = codes)), refuses(project(incomplete, codes = codes)),
          refuses(project(unaccepted, codes = codes)),
          refuses(project(ordinal, codes = codes, integration = list(draws = 100L))),
          refuses(project(nominal, codes = codes, integration = list(tol = 1e-7))))

# Reused child indices give a complete coded Cartesian panel in a nested design.
nested_design <- gt_design("specimen", c("judge", "visit"), crossed = "judge",
                          nested = list(visit = "judge"), full_cell = FALSE)
visits <- expand.grid(specimen = factor(1:8), judge = factor(1:3), visit = factor(1:2))
visits$vote <- factor(ifelse(seq_len(nrow(visits)) %% 11 < 5, "yes", "no"),
                      levels = c("no", "yes"))
blocks <- lapply(nested_design$terms, function(s) matrix(if (s == "specimen") .7 else .25))
names(blocks) <- nested_design$terms
nested_fit <- function(data) gt_fit(data, "vote", nested_design,
  family = gt_family("binary", levels = c("no", "yes")),
  control = gt_control(discrete = list(fixed_covariance = blocks)))
nested_grid <- data.frame(judge = 2L, visit = 1:2)
nested_study <- function(fit) gt_dstudy(fit, nested_grid, scale = "observed", interval_type = "none")
fit_reused <- nested_fit(visits)
visits$visit <- interaction(visits$judge, visits$visit)
fit_global <- nested_fit(visits)
stopifnot(isTRUE(fit_reused$numerically_accepted), isTRUE(fit_global$numerically_accepted),
          all(diff(coefs(nested_study(fit_reused))[,"Erho2"]) > 0),
          refuses(nested_study(fit_global)))
