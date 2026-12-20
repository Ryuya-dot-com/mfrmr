# Compare Many-Facet Models, Person Scores and Facet Contrasts

For an additive and a testlet MML model, also reports the sensitivity of
person scores, classifications and facet contrasts to shared block
effects. For ordinary fits, compares two or more fitted Many-Facet
models by log-likelihood, `AIC`, `BIC`, and (when `nested = TRUE` or
called via [`anova()`](https://rdrr.io/r/stats/anova.html)) formal
likelihood-ratio tests after algebraically verifying affine
parameter-subspace nesting across facet locations, step constraints, and
GPCM log-slopes. Individual `AIC` and `BIC` values are always retained,
whereas `DeltaAIC` and `DeltaBIC` are reported only when all compared
models share the same unpenalized `MML` or `CML` likelihood, identical
retained observations and weights, compatible integration settings, and
numerically eligible converged calibrations.

## Usage

``` r
compare_mfrm(
  ..., labels = NULL, warn_constraints = TRUE, nested = FALSE,
  cut_scores = NULL, facet_contrasts = NULL, contrast_facet = "Rater",
  tolerance = NULL, se_type = c("model", "sandwich"), conf.level = 0.95)
```

## Details

For RSM and PCM MML, the nesting test includes containment of
person-level mean designs and any restriction on the log SD. With
centered facets, a specified zero mean and positive SD impose two
restrictions relative to a free common mean and SD. An estimated mean
with the same fixed SD imposes one. Automatic quadrature with the same
starting order can converge at different final orders. Both fits must
meet the numerical readiness checks.

For an additive and a testlet fit in either order, use the same
unpenalized RSM or PCM, step structure, facet directions, centering,
anchors and population constraints (common mean and variance, no
covariates). The retained rating rows, block identifiers, weights and
category bounds must match. Row order can differ. Check quadrature
stability for each model. Use
[`anova()`](https://rdrr.io/r/stats/anova.html) for a wider range of
likelihood comparisons. An ordinary chi-square test for adding a
variance at the zero boundary is unavailable.

Changes are the second estimate minus the first on the logit scale. Both
models use person EAPs even when the additive fit reports WLE as its
primary estimate. The SDs are posterior standard deviations conditional
on each calibration. Apply each cut to the unrounded EAP. Equality
belongs to the higher category. Crossing several cuts counts once per
person in the overall summary and once at each crossed cut. If a fit
requires review or a score is missing, the person is unavailable for
this comparison.

The two models use the same ratings. Each interval describes a contrast
within one model and includes the covariance of its facet levels. No SE
or test is computed for the difference between fits. Crossing a cut
shows sensitivity to model choice and cannot establish which
classification is correct.

## Arguments

- ...:

  Two or more fitted models from
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
  or a pair consisting of one additive MML fit and one
  [`fit_mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  fit.

- labels:

  Optional character vector of model labels.

- warn_constraints:

  Logical; whether to warn when compared models lack comparable
  likelihoods (for example differing in estimation method, retained
  observations, weights, integration settings, or numerical readiness)
  or when `nested = TRUE` finds non-nested parameter subspaces.

- cut_scores:

  For an additive and testlet pair only, optional strictly increasing
  finite cut scores in logits. Names can identify the cuts.

- facet_contrasts:

  For the same pair, a named list of zero-sum weight vectors as in
  [`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).
  The remaining contrast options apply only when this list is supplied.

- contrast_facet:

  Base facet for the requested contrasts.

- tolerance:

  Optional symmetric half-width or two limits for reviewing each
  contrast interval. An interval inside the band gives `equivalent`, one
  entirely outside gives `review`, and overlap gives `hold`. Check
  availability separately via the status columns.

- se_type:

  Model or person-clustered sandwich SEs for contrasts.

- conf.level:

  Confidence level for pointwise contrast intervals.

- nested:

  For ordinary fits only. Logical; if `TRUE`, verifies affine subspace
  containment via SVD and computes sequential chi-square
  likelihood-ratio tests for nested `MML` or `CML` models.

## Value

An S3 object of class `"mfrm_comparison"` containing `table` (`Model`,
`Family`, `Method`, `N`, `FreeParams`, `LogLik`, `AIC`, `BIC`,
`DeltaAIC`, `DeltaBIC`), `lrt` (sequential LRT table when
`nested = TRUE` and models are verified nested), and `comparison_basis`.
The table also names the BIC sample size (`BIC_N`) and unit (`BICUnit`).
The summary and formatted comparison omit the IC columns when methods
differ.

For a testlet comparison, `persons` matches EAPs and posterior SDs by
person ID, `facets` matches estimates by facet and level, and
`score_summary` counts comparable and unavailable persons. With cuts,
`classification` counts upward and downward crossings per cut, and
`persons` includes categories numbered from 1. With contrasts,
`contrasts` pairs the point estimates, SEs, intervals, and statuses.
With a tolerance, `DecisionChanged` is missing unless both intervals
were provided. The printed summary omits individual records.

`block_design` and `variance_intervals` describe the testlet fit in
either argument order. These are the same tables as in its summary. When
contrasts are requested, `se_type` and `conf.level` also apply to these
variance intervals. A missing block variance interval does not by itself
rule out a facet contrast. Check each status.

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`mfrmr-s3-methods`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit_rsm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", model = "RSM")
fit_pcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion")

cmp <- compare_mfrm(fit_rsm, fit_pcm, labels = c("RSM", "PCM"), nested = TRUE)
cmp$table
#>   Model Family Method   N FreeParams    LogLik      AIC      BIC Converged
#> 1   RSM    RSM    MML 768         10 -899.9969 1819.994 1838.706      TRUE
#> 2   PCM    PCM    MML 768         16 -893.2439 1818.488 1848.427      TRUE
#>   BICUnit BIC_N DeltaAIC DeltaBIC
#> 1 persons    48 1.505979 0.000000
#> 2 persons    48 0.000000 9.721227
cmp$lrt
#>   Simpler Complex FreeParamsSimpler FreeParamsComplex df    ChiSq     pValue
#> 1     RSM     PCM                10                16  6 13.50598 0.03566876

# Illustrative cut and tolerance. Specify these from local scoring policy.
# Use the fit from the fit_mfrm_testlet() example on these same ratings.
block <- readRDS(system.file("examples", "core-testlet.rds",
                             package = "mfrmr", mustWork = TRUE))
sensitivity <- compare_mfrm(fit_rsm, block, cut_scores = c(pass = 0),
    facet_contrasts = list(pair = c(R01 = 1, R02 = -1)), tolerance = .30)
sensitivity$classification
#>   Label CutScore Total Comparable Unavailable Up Down Changed StableBelow
#> 1  pass        0    48         48           0  0    0       0          23
#>   StableAbove
#> 1          25
sensitivity$variance_intervals
#>               Component   Estimate         SE     Lower     Upper AtBoundary
#> 2        PersonVariance 0.96491613 0.24971225 0.4754891 1.4543432      FALSE
#> 3 TestletVariance:Rater 0.04001545 0.06227811 0.0000000 0.1620783      FALSE
#>   ConfidenceLevel SEType Fixed AtUpperBound Interval    Status
#> 2            0.95  model FALSE        FALSE     TRUE Estimated
#> 3            0.95  model FALSE        FALSE     TRUE Estimated
sensitivity$contrasts
#>   Facet Contrast Level   Interval  Unit          IntervalScope ToleranceLower
#> 1 Rater     pair  0.95 model Wald logit Pointwise (unadjusted)           -0.3
#>   ToleranceUpper FirstEstimate   FirstSE FirstLower FirstUpper FirstStatus
#> 1            0.3     0.1244347 0.1334853 -0.1371917   0.386061    provided
#>   FirstDecision         FirstDecisionReason SecondEstimate  SecondSE
#> 1          hold overlaps_tolerance_boundary      0.1272881 0.1409806
#>   SecondLower SecondUpper SecondStatus SecondDecision
#> 1  -0.1490288   0.4036051     provided           hold
#>          SecondDecisionReason      Change DecisionChanged
#> 1 overlaps_tolerance_boundary 0.002853453           FALSE
```
