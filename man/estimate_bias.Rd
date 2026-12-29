\name{estimate_bias}
\alias{estimate_bias}
\title{Check for unusual ratings in specific facet combinations}
\description{
Does a rater score one criterion more strictly than the calibration
predicts? Supply a fit and name the target facet first, then its context.
In the local \code{table}, check \code{ActiveRows}, \code{CellStatus}
and \code{InferenceStatus} before reading the extra shift in logits
(\code{BiasSize}). Use \code{pairwise} to compare two contexts for the
same target, or \code{method = "joint"} to test an interaction as a whole.
With declared halo effects, replicated impressions cannot support these
tests. Inspect the reason for a withheld result before interpreting any
retained point differences.
}
\usage{
estimate_bias(
  fit, facet_a = NULL, facet_b = NULL,
  interaction_facets = NULL, method = c("local", "joint"),
  df_method = c("facets", "classical"), p_adjust = "holm",
  endpoint_adjustment = c("fixed", "facets"))
}
\arguments{
  \item{fit}{A fitted model object returned by \code{\link{fit_mfrm}}.}
  \item{facet_a}{Optional character string naming the first interaction facet.}
  \item{facet_b}{Optional character string naming the second interaction facet.}
  \item{interaction_facets}{Character vector of two facet names, or \code{"all"} to screen all 2-way non-person facet pairs.}
  \item{method}{\code{"local"} (fixed-calibration post-hoc bias and pairwise contrasts) or \code{"joint"} (simultaneous C++ main-effect + sum-to-zero interaction refit with omnibus LRT).}
  \item{df_method}{For pairwise contrasts, \code{"facets"} uses the corrected degrees of freedom described below. A nonpositive result is unavailable. \code{"classical"} uses untruncated Welch-Satterthwaite degrees of freedom.}
  \item{p_adjust}{Multiple-testing adjustment method passed to \ifelse{latex}{\code{stats::p.adjust}}{\code{\link[stats]{p.adjust}}} (default \code{"holm"}).}
  \item{endpoint_adjustment}{Local bias only. \code{"fixed"} moves the weighted
  category total 0.3 index units toward the interior. \code{"facets"} uses 0.5 times the
  smallest active weight in that cell. This choice is independent of
  \code{df_method} and does not change the main calibration.}
}
\value{
An S3 object of class \code{c("mfrm_bias", "mfrm_bundle")} containing \code{table} (cell-level bias estimates, \code{BiasSE}, \code{t}, \code{df}, \code{pValue}, \code{pAdj}), \code{pairwise} (pairwise context contrasts with \code{TestType}, \code{df}, \code{dfUnrounded}, \code{pAdj}), \code{summary}, and (when \code{method = "joint"}) \code{lrt} and \code{joint_fit}.
}
\details{
\subsection{Which comparisons form a family?}{
Report the context order, active counts, endpoint rule and adjustment
family. A local bias estimate measures a model departure. Its cause requires investigation
of the assignments, rubric and ratings.

For each facet pair, \code{table$pValue} tests one local cell and
\code{table$pAdj} applies Holm across that pair's cells by default.
The pairwise contrasts form a separate adjustment family.
For \code{method = "joint"}, the cell table and adjustment cover only the
requested pair. The source model can already contain other interactions.
These remain in both models for the likelihood-ratio comparison and appear
in \code{joint_fit$interactions}. The column \code{LogLikAdditive} records
the source log likelihood, including any such terms. When the source fit
uses automatic MML quadrature, the joint fit repeats the precision check
from the same initial order. Inspect \code{joint_fit$quadrature_check}.
In the local tables, \code{NTested} counts the available unadjusted p-values
within that table and facet pair. It is zero when all tests are withheld.
}
\subsection{Tests and interval widths}{
For the FACETS convention, let \eqn{v_i} be the squared cell SE and
\eqn{n_i} its observation count under unit weights. For two eligible cells
the unrounded degrees of freedom are
\deqn{\frac{(v_1+v_2)^2}{v_1^2/(n_1+1)+v_2^2/(n_2+1)}
\frac{n_1+n_2-2}{n_1+n_2+2}.}
The implementation rounds to ten decimal places before taking the floor.
The classical calculation uses denominators \eqn{n_i-1} in the first
factor and omits the second factor and integer conversion.

For \code{summary()}, use a nonnegative integer \code{top_n} (zero
omits the displayed cells and contrasts) and one \code{p_cut} in
\code{[0,1]}. The overview counts values at or below this cutoff using
unrounded probabilities. The stored per-pair \code{FlaggedCells} count
uses \code{pAdj < 0.05} independently of \code{p_cut}.
The summary counts tests before selecting the rows shown by \code{top_n}.
With few ratings per cell, a nonsignificant result can be compatible with
substantial bias. Inspect the active row counts and interval widths.
\code{Lower95} and \code{Upper95} give individual, unadjusted 95\% t intervals
for \code{BiasSize} or \code{Contrast} using the reported \code{df}.
They condition on the calibration and person estimates. They can exclude
zero even when the adjusted p-value exceeds 0.05. With insufficient degrees
of freedom the point can remain available without an interval or test.
The returned
\code{p_adjust} records the selected method. FACETS \code{Prob.} corresponds
to the two-sided, unadjusted \code{pValue}. A cell flag
depends on the number of tests and on how precisely the cell was rated.
}
\subsection{Direction and units}{
\code{BiasSize} is the extra local shift on the facet's logit scale after
fitting the additive calibration. For negative-sign facets (\code{Sign = -1},
such as rater severity or task difficulty), a positive \code{BiasSize} means
the cell is stricter or harder than baseline. Positive \code{ObsExpAvg} means
that observed ratings exceeded expected ratings on the original rubric.
An endpoint correction can move the fitted target past the expected score.
Read the shift direction directly from the fitted shift and target sign.
The \code{TargetSign} and \code{PositiveDirection}
columns describe the target in each row. With \code{TargetSign = +1}, a positive
cell shift raises expected ratings. For FACETS Table 13, compare a negative-sign
target with \code{Bias=Difficulty} and a positive-sign target with
\code{Bias=Ability}. For Table 14, match the target facet direction reported
under \code{Positive=}. Pairwise \code{Contrast} equals \code{Measure1 - Measure2}
(\code{Context1} minus \code{Context2}) in logits. A severity increase planted before calibration also changes
the fitted main effects. Use the joint model for a zero-margin interaction
and the omnibus test for evidence anywhere in the interaction.

}
\subsection{Sparse cells and endpoint adjustments}{
For local cells, \code{ActiveRows} counts the included ratings with positive weights
and usable person measures. \code{ObsCount} sums their weights.
\code{Endpoint} is \code{minimum} or \code{maximum} when every rating is at
its own allowed endpoint. \code{none} means neither endpoint and \code{constant}
means every active row has a single possible category. \code{MinPossibleScore},
\code{ObsScore}, \code{ExpScore} and \code{MaxPossibleScore} are weighted
totals on the original rubric. For a declared \code{rating_levels} vector
the expected total weights the grade labels by their predicted probabilities.
The local likelihood and endpoint correction use category indices, starting
at zero. Inspect \code{ObservedIndexSum}, \code{ExpectedIndexSum},
\code{IndexAdjustment} and \code{AdjustedIndexSum} for this calculation.
For equally spaced grades, \code{ScoreAdjustment} equals the index correction
times the grade spacing. For uneven grades a nonzero correction has no
unique conversion to grade units. In that case \code{ScoreAdjustment} and
\code{AdjustedScore} are \code{NA} and pairwise results retain
\code{IndexAdjustment1} and \code{IndexAdjustment2}.
When available, \code{AdjustedScore} is the corrected weighted total on
the original rubric. \code{ScoreAdjustment} is positive at the
minimum, negative at the maximum, and zero for other or constant cells.
\code{AdjustmentRule} identifies the rule. The default fixed 0.3 points
preserves previous estimates, including \code{fit_mfrm()}'s inline
\code{local_bias} table. Rescaling weights changes its relative size.
For \code{endpoint_adjustment = "facets"}, the correction is half
\code{MinActiveWeight}, the smallest positive weight among the rows used
in this cell. This reproduces the
\href{https://www.winsteps.com/facetman64/xtremescore.htm}{FACETS bias correction}
in the PCM examples checked with version 4.5.4. It does not enable tests
for non-unit weights. Set the same option in \code{\link{export_facets_tables}}.

\code{CrossedExpected} marks a finite estimate when the observed and
adjusted category totals lie on opposite sides of the expected category total.
With uneven grades the grade difference can have a different sign from
the index difference even without correction. The corrected
shift can then point against the original rating difference. Inspect the
three totals before interpreting the shift. An unavailable cell has
\code{NA} in this column. In a pair, \code{CrossedExpected1} and
\code{CrossedExpected2} and the corresponding \code{ScoreAdjustment1}
and \code{ScoreAdjustment2} identify the contributing contexts.
The combined flag indicates an affected input, not necessarily a reversal
of the contrast. The diagnostic does not change the solver status or p-values.

A finite local shift requires the corrected score to fall strictly inside
the attainable range, allowing for floating-point rounding at its endpoints.
\code{CellStatus} gives \code{adjusted_score_not_interior} if this check
fails, \code{constant_score_support} for a fixed category, and
\code{local_solver_unavailable} if the numerical solve fails.
Full-predictor GPCM also checks the slope-weighted score equation and can
report \code{adjusted_slope_score_not_interior}. In these cases the row retains
its counts and correction, with missing local measure, shift, SE and tests.
For the two contexts in a contrast, \code{ActiveRows1} and \code{ActiveRows2}
give row counts and \code{Obs1} and \code{Obs2} give weight sums.
Contrasts retain both source cell statuses and withhold the difference if
either local measure is unavailable. Non-unit weights can yield a descriptive
point estimate while inferential results are withheld.

\code{UnusedCellCategories} lists allowed rubric categories absent among the
active rows of the cell. \code{UnusedLadderCategories} lists categories absent
among all positive-weight calibration ratings for each applicable threshold
ladder. An empty string means all its allowed categories were used. Inspect
these columns with \code{InferenceReason}, \code{pValue} and \code{pAdj}.

Local GPCM calculations retain the fitted observation discrimination products
and the chosen full-predictor or ability-only formula. Their cell curvature SEs
condition on the calibration and person estimates; pairwise SEs combine these
conditional cell errors. They do not propagate calibration uncertainty or
guarantee finite-sample coverage. RajuSA-Welch labels identify the contrast/df
convention, not independent validation of every GPCM extension.

}
\subsection{Joint interaction tests}{
Joint refits append only the declared zero-margin interaction to the source
encoding, retaining weights, anchors/constraints, population covariates,
discrimination specification and numerical controls. An already included
interaction or an empirically shrunk source is rejected. The omnibus LRT is
returned only when the common nested-likelihood checks used by \code{anova()}
are satisfied; otherwise \code{lrt} is \code{NULL} and
\code{comparison_basis} explains the restriction.
For \code{method = "joint"}, \code{table} reports \code{EffectivePersons}
(distinct non-extreme or person-anchored positive-weight persons observed in
each cell) and
\code{LowSupport} (\code{TRUE} when \code{EffectivePersons < 15}). Treat
flagged or null interaction cells with \code{LowSupport = TRUE} as sparse.
}

\code{InferenceStatus} and \code{InferenceReason} accompany the screening rows.
Unready calibrations retain descriptive estimates but return \code{NA} for
interval SEs and p-values. If a test is missing, check the calibration and
counts and leave the decision open. The number flagged is \code{NA} when no test is available.
Numerical readiness is not a guarantee of coverage or diagnostic accuracy.
Recompute local tables from a compatible saved fit to obtain the new columns.
}
\seealso{
\code{\link{fit_mfrm}}, \code{\link{analyze_dff}}, \code{\link{plot.mfrm_fit}}
}
\examples{
# The planted R04 shift lowers Accuracy ratings. Its severity shift is positive.
ratings <- load_mfrmr_data("example_bias")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"),
                score = "Score")

bias <- estimate_bias(fit, interaction_facets = c("Rater", "Criterion"),
                      df_method = "facets")
cell <- subset(bias$table, LevelA == "R04" & LevelB == "Accuracy")
cell[, c("ActiveRows", "CellStatus", "InferenceStatus", "InferenceReason")]
# Negative in rubric points (lower ratings), positive in severity logits.
cell[, c("ObsExpAvg", "BiasSize", "PositiveDirection")]
# The individual interval excludes zero. The Holm-adjusted p exceeds 0.05.
cell[, c("Lower95", "Upper95", "df", "pValue", "NTested", "pAdj")]
stopifnot(isTRUE(all.equal(bias$table$pAdj, p.adjust(bias$table$pValue, "holm"))))
# A separate family compares contexts within raters.
subset(bias$pairwise, TargetLevel == "R04" & Context1 == "Accuracy",
       select = c(Context1, Context2, Contrast, df, NTested, pAdj))
plot(bias, type = "forest")

# No cell is at an endpoint here, so changing the rule leaves shifts unchanged.
alt <- estimate_bias(fit, "Rater", "Criterion", endpoint_adjustment = "facets")
stopifnot(all(alt$table$Endpoint == "none"),
          isTRUE(all.equal(alt$table$BiasSize, bias$table$BiasSize)))
head(alt$table[c("Endpoint", "MinActiveWeight", "ScoreAdjustment",
                 "ObsScore", "ExpScore", "AdjustedScore", "CrossedExpected")])
}
