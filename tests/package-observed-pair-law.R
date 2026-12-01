# Compare observed-score D studies to the joint-sign probability for a
# centered bivariate normal. Enumerating every pair of recorded ratings
# supplies a reference independent of the projection's overlap algorithm.
library(Gtheory4LLM)

v <- c(person = 1.3, reviewer = 1.7, aspect = .95,
       "reviewer:visit" = .9, "person:reviewer" = .64)
latent_total <- 1 + sum(v)
pair_cov <- function(shared) asin(shared / latent_total) / (2 * pi)

# A local visit index identifies the same visit only within the same reviewer.
# The design also crosses people with reviewers and aspects. Balanced labels
# give a zero probit intercept by symmetry while each source variance is fixed.
replicates <- 2L
facets <- c("reviewer", "aspect", "visit")
panel <- expand.grid(person = factor(1:5), reviewer = factor(1:3),
                     aspect = factor(1:2), visit = factor(1:3),
                     observation = seq_len(replicates))
panel$response <- factor(panel$observation, levels = c(1, 2), labels = c("no", "yes"))
design <- gt_design("person", facets, random = names(v), replicates = replicates)
fit <- gt_fit(panel, "response", design, gt_family("binary", "probit"),
              control = gt_control(discrete = list(fixed_covariance = lapply(v, matrix),
                                                    check_hessian = FALSE)))
stopifnot(isTRUE(fit$numerically_accepted), abs(fit$means[[1L]]) < 1e-6)
grid <- data.frame(reviewer = c(1, 2, 3), aspect = c(1, 2, 2), visit = c(1, 3, 2))
study <- gt_dstudy(fit, grid, scale = "observed", interval_type = "none")
actual <- as.data.frame(study)

universe <- pair_cov(v[["person"]])
for (i in seq_len(nrow(grid))) {
    cells <- expand.grid(reviewer = seq_len(grid$reviewer[i]),
                         aspect = seq_len(grid$aspect[i]),
                         visit = seq_len(grid$visit[i]),
                         observation = seq_len(replicates))
    equal_reviewer <- outer(cells$reviewer, cells$reviewer, "==")
    equal_aspect <- outer(cells$aspect, cells$aspect, "==")
    equal_visit <- outer(cells$visit, cells$visit, "==")
    shared_panel <- v[["reviewer"]] * equal_reviewer + v[["aspect"]] * equal_aspect +
        v[["reviewer:visit"]] * (equal_reviewer & equal_visit)
    across_people <- pair_cov(shared_panel)
    within_person <- pair_cov(shared_panel + v[["person"]] +
                              v[["person:reviewer"]] * equal_reviewer)
    # Only self-pairs share the binary draw as well as its latent predictor.
    # Distinct observations in the same cell retain independent probit noise.
    diag(within_person) <- .25
    total <- mean(within_person)
    relative <- total - mean(across_people)
    stopifnot(abs(actual$Erho2[i] - universe / relative) < 1e-8,
              abs(actual$Phi[i] - universe / total) < 1e-8)
}

# Jointly sharing two additive facets produces an observed-score interaction
# even when the latent model contains no reviewer-by-aspect variance.
stopifnot(pair_cov(v[["reviewer"]] + v[["aspect"]]) >
          pair_cov(v[["reviewer"]]) + pair_cov(v[["aspect"]]))
