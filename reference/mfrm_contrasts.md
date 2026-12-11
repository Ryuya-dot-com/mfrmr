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
  response_id = NULL
)

# S3 method for class 'mfrm_contrasts'
summary(object, ...)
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

Use [`summary()`](https://rdrr.io/r/base/summary.html) for the complete
contrast table, [`coef()`](https://rdrr.io/r/stats/coef.html) for named
estimates and [`vcov()`](https://rdrr.io/r/stats/vcov.html) for their
joint covariance. [`confint()`](https://rdrr.io/r/stats/confint.html)
returns two-sided Wald limits at the stored confidence level or a
supplied level. Withheld intervals carry named `reason_code` values. No
method refits the model.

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

`SharedPersons` counts persons scored by at least one level on each side
of the contrast. `SharedResponses` counts such person-performance pairs
with a supplied complete identifier. The overlap table gives each side's
retained scores and possible totals. An indirect link may support a
contrast with zero directly shared performances. An anchor-supported
comparison conditions on the stated anchor values.

## See also

[`mfrm_anchor_sensitivity`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
for contrasts after releasing each ability benchmark.

## Examples

``` r
fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
mfrm_contrasts(fit, list(accuracy_content = c(Accuracy = 1, Content = -1)))$estimates
#>   Study     Facet         Contrast  Estimate        SE     Lower    Upper Level
#> 1  <NA> Criterion accuracy_content 0.8688326 0.2177159 0.4421173 1.295548  0.95
#>     Interval  Unit FacetSign     PositiveLocation   Status MatchedBlocks
#> 1 model Wald logit        -1 harder / more severe provided            96
#>   MatchedWithRepeat SharedPersons SharedResponses JMLInformativeSharedPersons
#> 1                 0            48              NA                          48
#>        LinkBasis
#> 1 shared persons
```
