\name{gt_dstudy}
\alias{gt_dstudy}
\alias{plot.gt_dstudy}
\alias{print.gt_dstudy}
\alias{as.data.frame.gt_dstudy}
\alias{gt_dstudy_target}
\title{Evaluate Balanced Measurement Allocations}
\description{Computes supported G and Phi coefficients over a grid of instrumentation counts, validating the fitted context once.}
\usage{
gt_dstudy(fit, grid, scale = NULL, score = NULL, fixed = character(),
  level = 0.95, projection = NULL, bootstrap = NULL, interval_type = NULL,
  codes = NULL, integration = list())
\method{print}{gt_dstudy}(x, ..., digits = 4L, max_rows = 12L)
\method{as.data.frame}{gt_dstudy}(x, row.names = NULL, optional = FALSE, ...)
gt_dstudy_target(x, target, coefficient = "Erho2", outcome = NULL,
  kind = "outcome", rule = c("point", "lower"))
\method{plot}{gt_dstudy}(x, coefficient = "Erho2", interval = TRUE, ...,
  target = NULL, outcome = NULL, kind = NULL)
}
\arguments{
\item{fit}{A numerically accepted \code{gt_fit} with a complete balanced coded panel.}
\item{grid}{A nonempty data frame of positive integer facet counts. Columns name declared facets; omitted facets retain their fitted counts.}
\item{scale}{Gaussian outcomes use the observed scale by default. For binary,
ordinal and nominal outcomes, explicitly select \code{"latent"} or
\code{"observed"}. See \code{\link{gt_reliability}} for latent coefficients.}
\item{codes}{Numeric values assigned to recorded categories for a univariate
observed-scale categorical D-study. Supply a finite score per category.
Names, if supplied, must match the fitted levels exactly and may appear in
any order. Unnamed codes follow the fitted family's level order. Binary
ratings default to 0 and 1. Ordinal scores must increase with category order.
Nominal scores must distinguish at least two levels.}
\item{integration}{Named list of numerical settings for observed-scale
categorical calculations. See Details.}
\item{score}{Optional composite weights created by \code{gt_score()}.}
\item{fixed}{Instrumentation facets treated as fixed, as in \code{gt_reliability()}. A fixed facet may not appear in \code{grid}: its universe is exactly its observed levels.}
\item{level}{Confidence level for the reported coefficient intervals.}
\item{projection}{Normally \code{NULL}. Set \code{"balanced"} for an
observed-panel univariate Gaussian fit to project an intended complete
balanced allocation. Supply every facet in \code{grid} and keep all facets
random. This does not describe the reliability of the irregular observed
averages.

The \code{projection_target} export identifies the future allocation.

The \code{projection_assumptions} export states its assumptions.}
\item{bootstrap}{Optional \code{\link{gt_bootstrap}} result for this fit. Each allocation's standard errors and intervals then come from the replicates' projections to that allocation, as in \code{\link{gt_reliability}}. It cannot be combined with \code{projection}.}
\item{interval_type}{Defaults to \code{"wald"} without a bootstrap and
\code{"percentile"} with one. Gaussian and latent analyses can also request
\code{"bca"} with a bootstrap. An observed-scale categorical study accepts
\code{"none"} to request point projections only.}
\item{x}{A \code{gt_dstudy} object.}
\item{coefficient}{Plot or screen \code{"Erho2"} (default) or \code{"Phi"}.}
\item{interval}{Draw the interval bounds as vertical segments when the fit supplies them.}
\item{rule}{Screen the point estimate (\code{"point"}, default), or the
lower endpoint of its available pointwise interval (\code{"lower"}).}
\item{target}{One finite coefficient threshold from 0 to 1, chosen and justified
by the user. Required for screening. Optional in plotting, where \code{NULL}
omits the reference line.}
\item{outcome}{One exact reported outcome name. Screening requires it when
more than one outcome exists within the selected kind. Plotting defaults to
all outcomes.}
\item{kind}{\code{"outcome"} for measured outcomes or \code{"composite"} for
the weighted composite. Screening defaults to \code{"outcome"}. Plotting
defaults to both kinds; specify the kind when an explicitly selected outcome
label also names a composite.}
\item{row.names}{Optional row names for the exported data frame.}
\item{optional}{Accepted for generic compatibility. Exported column names are
always preserved without syntactic name repair.}
\item{digits}{Significant digits used when printing.}
\item{max_rows}{Maximum number of coefficient rows to print.}
\item{...}{Additional arguments passed to \code{graphics::plot()}. A named argument such as \code{col}, \code{pch}, \code{ylim}, \code{xlab} or \code{ylab} replaces the corresponding default rather than duplicating it. Reserved in the print and data-frame methods.}
}
\value{A \code{gt_dstudy} list with completed allocation rows, coefficient results including standard errors and interval bounds, measurements per object, scale, fixed facets, the uncertainty record, extrapolation flags, and fitting diagnostics. The print method shows allocations and coefficients without expanding fitting diagnostics. Both methods return the object invisibly.}
\details{\strong{Means of observed category codes.}
For a balanced, unbatched, univariate categorical fit with all facets random,
the reported score is the mean of the supplied codes. The relative coefficient
\code{Erho2} describes ranking objects under shared future instruments.
\code{Phi} also includes variation due to replacing instruments that shifts
all objects. Binary and ordinal projections integrate over their fitted
thresholds and source variances. For nominal outcomes, the projection
integrates the fitted softmax category probabilities with their joint
contrast covariance. The numeric codes enter through the reported mean.
The returned object records the category-to-score mapping in \code{$codes}.
Retain the mapping alongside any tabular export.
The measured object and instrumentation facets are taken from the fitted
design and can have any valid names. The observed input must contain every
combination of the coded object and facet levels with the declared replication.
For a nested child, use a within-parent index (for example, visits 1, 2 and 3
within each judge) and declare its parent in the design. The joint parent
and child codes identify the physical visit. Globally unique visit IDs produce
an incomplete coded Cartesian panel; see \code{\link{gt_design}}.
Fixed facets, multivariate composites,
object bootstraps, incomplete-panel projections and declared batch layouts
are outside this observed-scale categorical method. Exact enumeration covers
at most twelve instrumentation facets.

For probit or logit models, \code{integration = list(tol = 1e-8)} sets
the quadrature tolerance (valid range \code{1e-12} to \code{.01}).
Softmax integration uses reproducible shifted quasi-Monte Carlo points. Its
defaults are \code{draws = 262144} points per shift and \code{shifts = 8}.
The columns \code{Erho2_integration_se} and \code{Phi_integration_se}
summarize variation across shifts. Set \code{draws} and \code{shifts} in
\code{integration} to change accuracy and memory cost. Compare
increased integration settings when a design is close to the chosen target.

When available, coefficient intervals propagate uncertainty from the fitted
parameter covariance at the requested confidence level. A fit whose
information calculation held covariance components fixed provides
correspondingly conditional intervals. Inspect the uncertainty record to
identify them. Request \code{interval_type = "none"} when only the point grid
is needed. Numerical integration precision and fitted-parameter uncertainty
are different quantities.

\strong{Tabular export.} \code{as.data.frame()} returns an ordinary
data frame joining each coefficient row to its allocation by the recorded
\code{design_id}, even for multivariate results or reordered coefficient
rows. It preserves coefficient-row order. \code{kind} remains
\code{"outcome"} or \code{"composite"}; a measured outcome named
\code{"composite"} is distinct from a weighted composite.
Export fields follow the reliability data-frame method documented in
\code{\link{gt_reliability}}. All columns are atomic vectors
suitable for \code{write.csv()}; additional R attributes must be retained
separately when exporting to CSV.

\strong{Screening supplied candidates.} \code{gt_dstudy_target()} returns an
ordinary data frame with every supplied allocation for the selected outcome
and kind, preserving coefficient-row order. The added fields are:
\itemize{
\item \code{coefficient} and \code{target}: the chosen criterion.
\item \code{estimate}: the selected coefficient value.
\item \code{rule} and \code{screen_value}: the chosen rule and the value
compared with the target.
\item \code{meets_target}: the result of the chosen comparison.
\item \code{fewest_measurements}: the qualifying minimum-count flag.
}
\code{meets_target} compares the unrounded screening value with the target
using \code{>=}. With \code{rule = "lower"}, an unavailable interval yields
\code{NA}, even if the point estimate meets the target. An unavailable point
estimate also gives \code{NA}. Among candidates known to meet the target,
\code{fewest_measurements} marks all ties at the smallest measurement count,
including duplicated supplied allocations. Unknown coefficients retain
\code{NA} in this flag. If no known candidate meets the target, no row is
marked \code{TRUE}. The \code{target_context} attribute records the chosen
coefficient, target, outcome, kind, scale, comparison rule,
restriction to supplied candidates, and batch status. Other export context is
retained, including the \code{batch_status} column: a screen of a design that
declared batches is a screen of coefficients that do not model them.

Counts at or above \code{2^53}, or overflowing to infinity, cannot be ranked
as exact integer totals. Their \code{measurement_count_exact} flag is
\code{FALSE}. If no qualifying candidate has a smaller exactly represented
total, \code{fewest_measurements} remains \code{NA} for these qualifying
candidates rather than reporting a potentially false tie. If a qualifying
exact small total exists, these larger totals cannot be the minimum.

This helper does not generate allocations, refit models, use monetary costs,
or find a global optimum. Point and lower-bound screens describe the supplied candidate allocations.
Searching over pointwise intervals does not give selection-adjusted coverage. Examine
available intervals, extrapolation flags, and the model's generalization
assumptions alongside the screen. Default latent discrete delta-method intervals
require the optional accepted, stable full-information calculation. An explicit
\code{\link{gt_bootstrap}} supplies object-bootstrap intervals under its own
availability checks and conditional interpretation.

\strong{Plotting.} By default allocations are unconnected points against
measurements per object; different allocations can have the same count.
Colours identify outcome/composite series, and open symbols distinguish
allocations exceeding fitted facet counts from filled symbols within them.
An optional target appears as a dashed horizontal line and is included in
automatic vertical limits. Explicit graphical settings remain authoritative,
including \code{pch} and \code{ylim}. For a design that declared batches with
\code{\link{gt_batch}}, the plot states above the plotting region that they
are not modelled, whatever subtitle is supplied. Series filters do not change the
returned object: plotting returns the full original study invisibly.

\strong{Balanced coded panel.} This is the complete Cartesian product of the observed coded levels of the object and of every instrumentation facet, carrying exactly the declared number of rows in each of those cells, with no missing outcome. For a nested facet, \emph{coded} means the child's within-parent code rather than a globally unique label, so the child's identity is the child-by-parent source; \code{\link{gt_design}} works both codings through. A panel that is not balanced in this sense has no analytic coefficient here, and none is approximated.

These are conditional design projections using fitted source covariances. They do not refit the model or establish that larger allocations preserve the same source distributions. Default delta-method intervals propagate estimation uncertainty in the fitted source covariances under the declared random-effects sampling model. They are not prediction intervals for the realized scores of a newly drawn panel, and they do not quantify failure of exchangeability when extending to new facet levels. Boundary and conditional-inference caveats are retained from the fitted model. Default latent discrete delta-method intervals inherit the Laplace approximation and require accepted, stable observed information. Object-bootstrap intervals instead describe object sampling conditional on the observed instrumentation levels and numerical acceptance; they do not require observed information. Restrictions and coefficient definitions are those of gt_reliability().

A nested child's count may be projected like any other random facet. Its own source and every source containing it are then divided by the joint count of child and parent, while sources built from the parent alone keep the parent count: adding children therefore reduces less error than adding an equal number of levels of a fully crossed facet. A fixed facet may not appear in \code{grid}, but its random children still may.}
\seealso{\code{\link{gt_reliability}}, \code{\link{gt_score}}}
\examples{
d <- expand.grid(item = 1:12, rater = 1:3)
d$score <- sin(d$item) + d$rater / 5 + cos(d$item * d$rater) / 4
design <- gt_design("item", "rater", random = ~ item + rater)
fit <- gt_fit(d, "score", design,
  control = gt_control(gaussian = list(check_hessian = FALSE, retry_seed = 42)))
study <- gt_dstudy(fit, data.frame(rater = c(2, 3, 6)))
as.data.frame(study)
gt_dstudy_target(study, target = 0.80, coefficient = "Phi")
plot(study, coefficient = "Phi", target = 0.80)

# The reported score is the mean of three recorded severity codes.
# Fix covariances here to keep this small example fast and reproducible.
panel <- expand.grid(specimen = factor(1:9), judge = factor(1:4))
categories <- c("low", "moderate", "high")
panel$grade <- ordered(rep(categories, length.out = nrow(panel)), levels = categories)
ordinal_fit <- gt_fit(panel, grade ~ specimen + judge, measured = "specimen",
  family = gt_family("ordinal", levels = categories),
  control = gt_control(discrete = list(fixed_covariance =
    list(specimen = matrix(.7), judge = matrix(.25)))))
observed <- gt_dstudy(ordinal_fit, data.frame(judge = 1:6),
  scale = "observed", codes = c(low = 0, moderate = 1, high = 3),
  interval_type = "none")
decision <- gt_dstudy_target(observed, target = .70)
decision[which(decision$fewest_measurements), c("allocation_judge", "estimate")]
}
