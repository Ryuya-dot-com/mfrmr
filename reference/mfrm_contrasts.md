# Signed contrasts of calibrated facet locations

Signed contrasts of calibrated facet locations

## Usage

``` r
mfrm_contrasts(
  fit,
  contrasts,
  facet = "Criterion",
  study_id = NA_character_,
  level = 0.95,
  se_type = c("model", "sandwich"),
  response_id = NULL,
  tolerance = NULL,
  leave_one_out = c("none", "shared", "person", "response")
)

# S3 method for class 'mfrm_contrasts'
summary(object, ..., tolerance = NULL,
  type = c("estimates", "influence"))
# S3 method for class 'mfrm_contrasts'
print(x, ..., row.names = FALSE, details = FALSE)
# S3 method for class 'mfrm_contrasts'
coef(object, ...)
# S3 method for class 'mfrm_contrasts'
vcov(object, ...)
# S3 method for class 'mfrm_contrasts'
confint(object, parm = NULL, level = object$estimates$Level[1L], ...)
```

## Arguments

- leave_one_out:

  Choose "none" (default), "shared" for persons observed on both sides
  of each contrast, "person" for all retained persons, or "response" for
  each person and response_id combination. All ratings of the selected
  unit are removed together, including ratings by other raters.

- type:

  Return baseline estimates or the stored influence table.

- row.names:

  Whether to print table row names.

- details:

  Print the direction, status codes for flagged rows and any arbitrary
  JML coordinates in a separate diagnostic table.

- object, x:

  A result from `mfrm_contrasts()`.

- parm:

  Optional contrast names or positive integer positions.

- ...:

  Formatting arguments for the printed table. Other methods accept no
  additional arguments.

- fit:

  An mfrm_fit or mfrm_testlet calibration.

- contrasts:

  A uniquely named list of finite numeric weights named by levels of one
  facet. Each vector sums to zero.

- facet:

  Name of the fitted facet.

- tolerance:

  Optional practical tolerance in logits. Supply a nonnegative
  half-width or a lower and upper limit containing zero.

- study_id:

  Optional study identifier, repeated in the estimates table.

- level:

  Confidence level for two-sided normal Wald intervals.

- se_type:

  Model-based covariance or, for MML, sandwich covariance.

- response_id:

  Optional retained-data column identifying a performance within person.
  Use the person column when each person supplies exactly one
  performance. An omitted identifier leaves the number of shared
  performances unspecified.

## Value

An `mfrm_contrasts` list containing estimates, the full weight and
contrast covariance matrices, design and scale metadata, calibration
steps and constraints. Unavailable intervals have missing limits and an
explicit status. Counts describe retained rows. A paired block contains
all nonzero-weight levels for the same person, other facet levels and
optional response identifier. MatchedWithRepeat counts matched blocks
with repeat observations of a contributing level. Specify response_id to
separate performances when several responses share the same fitted
identifiers. Intervals are marginal and condition on fixed anchor and
step values.

## Details

### Reading decisions and tolerance bands

The Note column explains withheld or flagged intervals. When weak scale
identification is the only issue in an unpenalized GMFRM JML fit with
joint information, available Wald limits carry a warning and the status
`scale_weakly_identified`. These limits are for review only. Only
intervals with `provided` status can support tolerance decisions. An
interval wholly inside the closed band supports equivalence, an interval
strictly above or below prompts directional review, and other rows stay
on hold. Intervals are pointwise. Account for multiplicity when
selecting contrasts. Call `summary(result, tolerance = ...)` to apply a
different band to the stored limits.

Read `Decision` beside `Interpretation`. A hold marked "Not identified"
has no unique estimate. Check the assignment and common criteria. "Spans
both limits" means an available interval extends beyond both tolerance
limits. "Includes lower limit" and "Includes upper limit" identify the
single limit preventing a decision, including contact from outside the
band. A narrow interval can also include a limit. These labels use the
unrounded endpoints. `NextCheck` gives follow-up checks, including
shared performances, calibration anchors on any facet and population
assumptions. Their presence in the fit does not establish that a
particular contrast requires those assumptions. Use `Status` and
`DecisionReason` for programmatic comparisons. Without a tolerance the
table describes interval availability and omits a practical decision.

Use [`summary()`](https://rdrr.io/r/base/summary.html) for the complete
contrast table, [`coef()`](https://rdrr.io/r/stats/coef.html) for named
estimates and [`vcov()`](https://rdrr.io/r/stats/vcov.html) for their
joint covariance. [`confint()`](https://rdrr.io/r/stats/confint.html)
returns two-sided Wald limits at the stored confidence level or a
supplied level. Withheld and flagged intervals carry named `reason_code`
values.

### Leave-one-out influence checks

Deletion checks refit additive RSM or PCM calibrations with ordinary
JML, CML or MML. The original category limits, level definitions and
constraints for remaining elements are retained. A shared person can
have different performances on the two sides. Use response_id and
"response" to examine individual performances. Refitting can be costly.
Summary methods use stored results, including when changing the
tolerance.

The optional influence table gives original and refitted intervals.
Change and SEChange subtract the original value from the refitted value.
SEChange describes how precision changes. It is not an SE for Change.
SharedPersons counts remaining direct links. LostDirectOverlap can be
true even when an indirect link, anchors or a population model still
support an interval. MissingStepCategories counts unobserved categories
within the declared step groups. Inspect Status and Detail for failures,
warnings and lost levels. With tolerance, DecisionChanged includes
changes of direction and is missing unless both intervals are usable. An
empty table means no eligible unit. A changed decision warrants
inspection of the ratings and design. It does not justify automatic
deletion.

### Identification audits under ordinary JML and full CML

For ordinary unpenalized RSM/PCM JML the audit uses the fitted category
ranges, free facet and step directions, and one free intercept per
unanchored non-extreme person. A fixed ability has zero displacement,
and its ratings contribute at any observed total. A flat likelihood
direction that changes the target gives `unidentified_contrast`. An
increasing direction that changes an identified target gives
`no_finite_contrast_mle`. Both withhold the estimate and interval. For a
converged ordinary JML fit with only a flat alias, `NonuniqueValue`
shows the contrast computed from one set of fitted coordinates. Other
values give the same predictions. Printing the result warns against
interpreting its sign or size. This diagnostic is excluded from
`Estimate`, [`coef()`](https://rdrr.io/r/stats/coef.html), intervals and
tolerance decisions. It is missing for identified contrasts and when the
audit detects a likelihood boundary. With only a flat alias, an
invariant contrast can use all informative ratings and the inverse
information on the identified subspace after profiling persons and
checking the likelihood score. If other parameters diverge, a contrast
with unverified covariance is withheld. Old fits are reassessed from
their encoding. A missing audit input calls for refitting the original
ratings. Penalized estimators and MML use their own readiness checks. A
contrast of fixed locations has zero sampling variance and no sampling
interval.

In a connected additive RSM with a common unrestricted step scale, full
CML can identify some contrasts even when location parameters are
confounded. Extreme person totals contribute no information. The audit
removes within-person constant directions and verifies a finite
conditional maximum, the score and joint information including free
steps. Only contrasts invariant to all removed directions can receive
model-based intervals. The full fit can still require review. No extra
anchors are imposed. A contrast that varies along a flat direction has
status `unidentified_contrast` and no diagnostic value. Likelihood
boundaries, other readiness failures and unverified covariances still
preclude these intervals. This additional check for confounded locations
requires unit weights. It does not extend to PCM or interactions. Use
[`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
with `design_rank = TRUE` before fitting to inspect the assignment and
constraints. The rank alone cannot establish a finite solution.

When each free person has few ratings, ordinary JML can exaggerate
between-panel differences and model-based Wald intervals can undercover
even with exact benchmarks. Check coverage for the intended assignment
and number of ratings per person. If benchmark values were estimated,
these intervals also omit uncertainty from the external calibration.

### Overlap counts

For MML, `exposure$Persons` counts distinct persons with positive-weight
ratings at each level. A person can contribute to several levels.
Person-clustered sandwich intervals can be too narrow with few
independent persons. Check the counts for the levels involved as well as
the total. `SharedPersons` counts persons scored by at least one level
on each side of the contrast. `SharedResponses` counts such
person-performance pairs with a supplied complete identifier. For CML,
`CMLNonExtremeSharedPersons` counts shared persons whose full retained
total is strictly between its attainable limits. The overlap table marks
these persons with `CMLNonExtreme`. The conditioning unit is the person,
even with multiple performances. The count alone cannot establish
identification or interval precision. The overlap table gives each
side's retained scores and possible totals. An indirect link may support
a contrast with zero directly shared performances. An anchor-supported
comparison conditions on the stated anchor values.

## See also

[`mfrm_anchor_sensitivity`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
for contrasts after releasing each ability benchmark.

## Examples

``` r
# 1. Standard FACETS-aligned RSM + JML rater contrasts against a +/-0.30 logit band
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)
rater_weights <- list(
  R04_vs_R02 = c(R04 = 1, R02 = -1),
  R03_vs_R01 = c(R03 = 1, R01 = -1)
)
cmp <- mfrm_contrasts(fit, rater_weights, facet = "Rater", tolerance = 0.30)
print(cmp)
#> R04_vs_R02 is due for review. R03_vs_R01 is inconclusive at this tolerance.
#> JML | Rater | logits | 95% | model Wald | Pointwise (unadjusted)
#> Tolerance [-0.3, 0.3] logits. Decisions use unrounded limits.
#>    Contrast Decision       Interpretation Estimate     SE  Lower  Upper
#>  R04_vs_R02   review      Above tolerance   0.6622 0.1415 0.3848 0.9397
#>  R03_vs_R01     hold Includes upper limit   0.3868 0.1387 0.1149 0.6588
#> Shared performances unverified. Check task and response IDs.
#> R04_vs_R02 - Review the positive direction of the contrast.
#> R03_vs_R01 - Compare both endpoints with the upper tolerance limit.
summary(cmp)[c("Contrast", "Decision", "Interpretation", "NextCheck")]
#>     Contrast Decision       Interpretation
#> 1 R04_vs_R02   review      Above tolerance
#> 2 R03_vs_R01     hold Includes upper limit
#>                                                                                                             NextCheck
#> 1         Review the positive direction of the contrast. Shared performances unverified. Check task and response IDs.
#> 2 Compare both endpoints with the upper tolerance limit. Shared performances unverified. Check task and response IDs.

# 2. Leave-one-out person influence check on a small CML panel
small_panel <- expand.grid(Person = 1:8, Rater = c("A", "B"), Criterion = c("x", "y"))
small_panel$Score <- with(
  small_panel,
  (Person + as.integer(Rater) + as.integer(Criterion)) %% 3
)
fit_small <- fit_mfrm(small_panel, "Person", c("Rater", "Criterion"), "Score", method = "CML")
loo <- mfrm_contrasts(
  fit_small,
  list(B_minus_A = c(A = -1, B = 1)),
  facet = "Rater",
  leave_one_out = "shared"
)
summary(loo, type = "influence", tolerance = 0.85)[
  c("OmittedPerson", "Change", "Status", "DecisionChanged")
]
#>   OmittedPerson     Change   Status DecisionChanged
#> 1             1  0.1608905 provided            TRUE
#> 2             2 -0.1026541 provided            TRUE
#> 3             3 -0.1026541 provided            TRUE
#> 4             4  0.1608905 provided            TRUE
#> 5             5 -0.1026541 provided            TRUE
#> 6             6 -0.1026541 provided            TRUE
#> 7             7  0.1608905 provided            TRUE
#> 8             8 -0.1026541 provided            TRUE

# 3. Confounded split panels: Panel B minus Panel A is unidentified under disjoint criteria
split_data <- readRDS(system.file("examples", "split-panels.rds", package = "mfrmr"))
fit_split <- fit_mfrm(
  split_data,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  method = "CML",
  rating_min = 1,
  rating_max = 5
)
#> Warning: Additive facet design matrix is rank-deficient across (Rater, Criterion): rank 7 < 8 free facet parameters (nullity = 1). Check for confounded facets (e.g., nested/panel-mode-cohort collinearity) or supply identifying anchors.
panel_weights <- list(
  PanelGap = c(A1 = -1, A2 = -1, A3 = -1, B1 = 1, B2 = 1, B3 = 1) / 3,
  A21 = c(A2 = 1, A1 = -1),
  B21 = c(B2 = 1, B1 = -1)
)
split_cmp <- mfrm_contrasts(
  fit_split,
  panel_weights,
  facet = "Rater",
  response_id = "Person",
  tolerance = 0.30
)
print(split_cmp)
#> PanelGap is not identified. A21 and B21 are inconclusive at this tolerance.
#> CML | Rater | logits | 95% | model Wald | Pointwise (unadjusted)
#> Tolerance [-0.3, 0.3] logits. Decisions use unrounded limits.
#>  Contrast Decision       Interpretation Estimate     SE   Lower Upper
#>  PanelGap     hold       Not identified       NA     NA      NA    NA
#>       A21     hold    Spans both limits   0.2101 0.4459 -0.6639 1.084
#>       B21     hold Includes upper limit   1.1803 0.4591  0.2806 2.080
#> PanelGap - Review assignments and shared criteria. Do not infer equality.
#> A21 - Check interval width and the cost of additional ratings.
#> B21 - Compare both endpoints with the upper tolerance limit.
```
