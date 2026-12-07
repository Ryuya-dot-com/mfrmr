# Compare Known-Panel Latent Precision and Observed-Score D-Study Coefficients

Evaluates one or more explicit rating plans on a fitted calibration,
placing conditional latent-scale Fisher test information, standard
error, and expected rubric score at declared ability cutoffs alongside
classical observed-score Generalizability (`G`) and Dependability
(`Phi`) projections from Henderson's Method 1 (`urGENOVA`).

## Usage

``` r
mfrm_plan_comparison(
  fit,
  plans = NULL,
  cut = 0,
  theta_range = c(-6, 6),
  theta_points = 201L,
  g_data = NULL,
  nesting = NULL
)

# S3 method for class 'mfrm_plan_comparison'
print(x, digits = 3L, ...)

# S3 method for class 'mfrm_plan_comparison'
summary(object, ...)
```

## Arguments

- fit:

  A fitted calibration from
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
  Must pass readiness checks.

- plans:

  Optional single rating-plan `data.frame` or a uniquely named list of
  rating-plan `data.frame`s. Each plan names calibrated levels for every
  non-Person facet and an optional positive integer `Count` column
  (defaulting to `1L` per unique row). When `NULL`, uses each observed
  calibration context once (`"observed_unique"`).

- cut:

  Finite numeric vector of distinct latent ability cutoffs in logits
  (default `0`).

- theta_range:

  Numeric vector of length 2 giving the lower and upper logit bounds for
  plan information curves (default `c(-6, 6)`).

- theta_points:

  Integer number of grid points along `theta_range` (default `201L`).

- g_data:

  Optional long-format ratings `data.frame` used to estimate
  observed-score variance components via
  [`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md).
  Defaults to the retained calibration ratings in `fit`.

- nesting:

  Optional named character vector declaring nested facets for the
  observed-score G/D-Study (e.g., `c(Rater = "Task")`), forwarded to
  [`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md).

- x, object:

  An `"mfrm_plan_comparison"` object.

- digits:

  Number of decimal places for printed numeric columns.

- ...:

  Further arguments passed to or from other methods.

## Value

An S3 object of class `"mfrm_plan_comparison"` containing:

- `comparison`: `data.frame` with one row per plan and `cut` combining
  latent-scale precision (`Information`, `LatentSE`), expected rubric
  scores and delta-method standard errors (`ExpectedSum`,
  `ExpectedSumSE`, `ExpectedAverage`, `ExpectedAverageSE`), and
  observed-score D-Study projections (`UniverseVar`, `RelErrorVar`,
  `AbsErrorVar`, `RelSEM`, `AbsSEM`, `G`, `Phi`, `DStudyStatus`).

- `curves`: `data.frame` of `Plan`, `Theta`, `Information`, `SE`, and
  `ExpectedScore` across `theta_range`.

- `exposures`: `data.frame` of planned contexts, `Count`, and
  `ObservedContext`.

- `g_study`: fitted `"mfrm_gtheory"` object when evaluable, or `NULL`.

- `metadata`: list of scale units, row sources, and modeling
  assumptions.

- `notes`: character vector summarizing assumptions and warnings.

## Details

Latent-scale quantities (`Information`, `LatentSE`, `ExpectedSum`,
`ExpectedSumSE`, `ExpectedAverage`, `ExpectedAverageSE`) condition on
the fixed calibrated locations, steps, interactions, and any slopes of
the specific facet levels named in each plan. `ExpectedSumSE` and
`ExpectedAverageSE` propagate `LatentSE = 1 / sqrt(Information)` through
the local derivative of the expected-score curve via the delta method;
they describe uncertainty in the expected score at an unbiased ability
estimate, not the dispersion of single future observed ratings, and
exclude calibration uncertainty.

Observed-score D-Study columns (`UniverseVar`, `RelErrorVar`,
`AbsErrorVar`, `RelSEM`, `AbsSEM`, `G`, `Phi`) describe person mean
observed scores on the original rubric scale when non-person facets are
treated as random draws of the stated facet counts. They are populated
only when a plan allocates a balanced crossed (or balanced nested)
product of unit-count facet cells so that the D-Study sample sizes
correspond to the exact rating count of the plan; incomplete or
repeated-cell plans retain latent-scale precision and record why the
D-Study projection is omitted in `DStudyStatus`. Prospective search over
uncollected incomplete designs belongs to mfrmplanr.

## See also

[`compute_information`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md),
[`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md),
[`mfrm_d_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md),
[`classification_table`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
raters <- sort(unique(as.character(ratings$Rater)))
criteria <- sort(unique(as.character(ratings$Criterion)))
plans <- list(
  two_raters = expand.grid(Rater = raters[1:2], Criterion = criteria,
                           stringsAsFactors = FALSE),
  four_raters = expand.grid(Rater = raters, Criterion = criteria,
                            stringsAsFactors = FALSE)
)
cmp <- mfrm_plan_comparison(fit, plans = plans, cut = 0)
cmp
#> Known-Panel Assessment Plan Comparison [RSM / MML | G-Study: retained calibration ratings]
#>   - Calibration: RSM (MML), 768 retained ratings across 48 persons; population: estimated. 
#>   - G-Study source: retained calibration ratings (768 complete of 768 input rows; status: available). 
#>   - LatentSE is in logits; ExpectedAverageSE (delta method, fixed calibration) and observed-score RelSEM/AbsSEM are in mean rubric points. 
#>   - Latent precision conditions on the specific calibrated raters/tasks named in each plan; G and Phi project random draws of the stated facet counts. 
#> 
#>         Plan CutLogit TotalRatingsPerPerson Information LatentSE ExpectedSum
#>   two_raters        0                     8       5.427    0.429      21.424
#>  four_raters        0                    16      10.920    0.303      40.150
#>  ExpectedSumSE ExpectedAverage ExpectedAverageSE UniverseVar RelErrorVar
#>          2.330           2.678             0.291       0.341       0.083
#>          3.304           2.509             0.207       0.341       0.042
#>  AbsErrorVar RelSEM AbsSEM     G   Phi DStudyStatus ObservedContexts
#>        0.103  0.288  0.321 0.804 0.768    available                8
#>        0.055  0.205  0.234 0.890 0.861    available               16
#>  UnobservedContexts
#>                   0
#>                   0
```
