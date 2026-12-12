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
print(x, ..., row.names = FALSE)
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

Use [`summary()`](https://rdrr.io/r/base/summary.html) for the complete
contrast table, [`coef()`](https://rdrr.io/r/stats/coef.html) for named
estimates and [`vcov()`](https://rdrr.io/r/stats/vcov.html) for their
joint covariance. [`confint()`](https://rdrr.io/r/stats/confint.html)
returns two-sided Wald limits at the stored confidence level or a
supplied level. Withheld and flagged intervals carry named `reason_code`
values.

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

For ordinary unpenalized RSM/PCM JML the audit uses the fitted category
ranges, free facet and step directions, and one free intercept per
unanchored non-extreme person. A fixed ability has zero displacement,
and its ratings contribute at any observed total. A flat likelihood
direction that changes the target gives `unidentified_contrast`. An
increasing direction that changes an identified target gives
`no_finite_contrast_mle`. Both withhold the estimate and interval. With
only a flat alias, an invariant contrast can use all informative ratings
and the inverse information on the identified subspace after profiling
persons and checking the likelihood score. If other parameters diverge,
a contrast with unverified covariance is withheld. Old fits are
reassessed from their encoding. A missing audit input calls for
refitting the original ratings. Penalized estimators and MML use their
own readiness checks. A contrast of fixed locations has zero sampling
variance and no sampling interval.

When each free person has few ratings, ordinary JML can exaggerate
between-panel differences and model-based Wald intervals can undercover
even with exact benchmarks. Check coverage for the intended assignment
and number of ratings per person. If benchmark values were estimated,
these intervals also omit uncertainty from the external calibration.

`SharedPersons` counts persons scored by at least one level on each side
of the contrast. `SharedResponses` counts such person-performance pairs
with a supplied complete identifier. For CML,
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
fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
mfrm_contrasts(fit, list(accuracy_content = c(Accuracy = 1, Content = -1)), tolerance = .30)$estimates
#>   Study     Facet         Contrast  Estimate        SE     Lower    Upper Level
#> 1  <NA> Criterion accuracy_content 0.8688326 0.2177159 0.4421173 1.295548  0.95
#>     Interval  Unit FacetSign     PositiveLocation   Status MatchedBlocks
#> 1 model Wald logit        -1 harder / more severe provided            96
#>   MatchedWithRepeat SharedPersons SharedResponses JMLInformativeSharedPersons
#> 1                 0            48              NA                          48
#>        LinkBasis          IntervalScope ToleranceLower ToleranceUpper Decision
#> 1 shared persons Pointwise (unadjusted)           -0.3            0.3   review
#>    DecisionReason                                                    Note
#> 1 above_tolerance The entire interval is above the upper tolerance limit.
d <- expand.grid(Person = 1:8, Rater = c("A", "B"), Criterion = c("x", "y"))
d$Score <- with(d, (Person + as.integer(Rater) + as.integer(Criterion)) %% 3)
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", method = "CML")
w <- list(B_minus_A = c(A = -1, B = 1))
z <- mfrm_contrasts(f, w, "Rater", leave_one_out = "shared")
summary(z, type = "influence", tolerance = .85)[
  c("OmittedPerson", "Change", "Status", "DecisionChanged")]
#>   OmittedPerson     Change   Status DecisionChanged
#> 1             1  0.1608905 provided            TRUE
#> 2             2 -0.1026541 provided            TRUE
#> 3             3 -0.1026541 provided            TRUE
#> 4             4  0.1608905 provided            TRUE
#> 5             5 -0.1026541 provided            TRUE
#> 6             6 -0.1026541 provided            TRUE
#> 7             7  0.1608905 provided            TRUE
#> 8             8 -0.1026541 provided            TRUE
```
