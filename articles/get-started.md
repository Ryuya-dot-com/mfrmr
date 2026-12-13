# Get Started: Many-Facet Rasch Calibration and Rater Diagnostics

`mfrmr` estimates person abilities, rater severities, rubric criterion
difficulties, and category thresholds on a shared logit scale from
ordered rating data. This guide walks through the core analysis sequence
on bundled analytic-rubric datasets: structuring input rows, verifying
assignment connectivity and design rank, selecting an estimator (`MML`,
`CML`, or `JML`), computing reference-adjusted `FairM` scores, screening
element fit and local `RajuSA-Welch` bias, and evaluating signed rater
contrasts against a tolerance band.

## One-row-per-rating data format and rubric bounds

Every estimation and diagnostic function in `mfrmr` takes a long-format
data frame in which **each row is one observed rating** assigned by one
rater to one examinee on one criterion or task. The bundled
`example_core` dataset contains 768 ratings from 48 examinees, four
raters (`R01`–`R04`), and four analytic criteria (`Accuracy`, `Content`,
`Language`, `Organization`) scored on a 1–4 rubric.

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_core")
str(ratings)
#> 'data.frame':    768 obs. of  6 variables:
#>  $ Study    : chr  "ExampleCore" "ExampleCore" "ExampleCore" "ExampleCore" ...
#>  $ Person   : chr  "P001" "P002" "P003" "P004" ...
#>  $ Rater    : chr  "R01" "R01" "R01" "R01" ...
#>  $ Criterion: chr  "Content" "Content" "Content" "Content" ...
#>  $ Score    : int  3 3 4 3 2 3 3 3 3 2 ...
#>  $ Group    : chr  "A" "A" "A" "A" ...
```

Before fitting a model to operational data, verify three input rules:

- **Identifiers and missing cells**: Store person and facet identifiers
  as `character` or `factor` columns (preserving leading zeroes) and
  scores as integer values. Omit unassigned cells rather than coding
  them as zero. When auditing missing submissions against a planned
  assignment schedule, pass the schedule to
  `describe_mfrm_data(..., expected_design = roster)`.
- **Declared category bounds**: If a rubric permits scores 1 through 5,
  declare `rating_min = 1, rating_max = 5` in
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  even if score 5 never occurred in the sample. Shrinkage of the modeled
  range to observed categories changes threshold definitions and score
  expectations.
- **Response identifiers**: When examinees submit multiple essays,
  tasks, or recordings, keep the script or recording column separate
  from `facets` unless task difficulty is estimated across crossed
  assignments, and pass it to `response_id` in connectivity and contrast
  checks.

## Additive logit model and facet sign conventions

For examinee $`n`$, rater $`i`$, criterion $`j`$, and shared threshold
$`\tau_k`$ ($`\sum_k \tau_k = 0`$), the additive Rating Scale Model
(`model = "RSM"`) specifies the adjacent-category log-odds as

``` math
\log \frac{P(X_{nij} = k)}{P(X_{nij} = k - 1)} = \theta_n - \beta_i - \delta_j - \tau_k.
```

By default, non-person facets enter with `Sign = -1` and are centered to
mean zero within each facet:

- **Person ability ($`\theta_n`$)**: Larger positive values indicate
  higher examinee performance and higher expected rubric scores.
- **Rater severity ($`\beta_i`$)**: Larger positive values indicate
  **stricter scoring** (lower expected scores for the same performance);
  negative values indicate more lenient scoring.
- **Criterion difficulty ($`\delta_j`$)**: Larger positive values
  indicate **harder rubric criteria** on which high categories are less
  likely.

When rubric criteria use distinct step spacings, set
`model = "PCM", step_facet = "Criterion"`. When raters or criteria
differ in how sharply they separate examinee abilities, fit a
Generalized Many-Facet Rasch Model via `model = "GPCM"` and
`slope_facet`. Full response-probability equations, `PCM` step-crossover
coordinates, `GMFRM` slope identification modes, and normal-metric
conversion (`D = 1.7`) are detailed in [Measurement Models, Likelihood
Estimators, and Standard
Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md).

## Pre-estimation connectivity and design rank

Incomplete rating designs require sufficient overlap to place raters and
examinees on one scale. Two raters who score the same examinee on
*different* scripts link through person ability under a single-ability
model, yet share zero identical performances. Passing `response_id` to
[`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
separates person-level linkage from performance-level linkage:

``` r

small_panel <- data.frame(
  Writer = c("p1", "p1", "p2", "p2", "p3"),
  Rater  = c("A",  "B",  "B",  "C",  "C"),
  Essay  = c("1",  "1",  "1",  "2",  "1"),
  Score  = c(0,    1,    2,    1,    0)
)

links <- check_mfrm_connectivity(
  small_panel,
  person = "Writer",
  facets = "Rater",
  score = "Score",
  response_id = "Essay",
  design_rank = TRUE
)
summary(links)$shared
#>   RaterA RaterB Shared
#> 1      A      B      1
#> 2      B      C      1
summary(links, unit = "response")$shared
#>   RaterA RaterB Shared
#> 1      A      B      1
links$design_rank[c("rank", "columns", "deficit")]
#> $rank
#> [1] 5
#> 
#> $columns
#> [1] 5
#> 
#> $deficit
#> [1] 0
```

Raters `B` and `C` both scored writer `p2`, so all three raters form one
connected component at the person level (`deficit = 0`). Because `B`
scored `p2`’s essay `1` and `C` scored `p2`’s essay `2`, only `A` and
`B` share an identical performance under `unit = "response"`. Adding
`"Essay"` to `facets` in this design drops the person-and-facet rank to
`5 of 6` (`deficit = 1`) because essay `2` appears in only a single
rating row.

## Choosing an estimator: MML, full CML, and ordinary JML

[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
provides three primary likelihood estimators (plus
`method = "JML_jeffreys"` for penalized small-panel sensitivity checks):

| Estimator | Person treatment | Population spread | Primary use and external benchmark |
|----|----|----|----|
| `method = "MML"` | Integrates $`\theta_n \sim N(\mu, \sigma^2)`$ via Gauss-Hermite or adaptive quadrature; scores examinees by `EAP` or Warm’s `WLE` | Estimates population mean and SD (`logits`) / variance (`logits^2`) | Cohort calibration, fixed operational scoring bundles ([`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)), nested `GPCM` comparisons, and `TAM` alignment |
| `method = "CML"` | Conditions on examinee total scores via elementary symmetric polynomials, eliminating $`\theta_n`$ from the calibration likelihood | Not estimable from conditional likelihood | Distribution-free `RSM` and `PCM` calibration in full-rank unit-weight designs, plus confounded-location contrast extraction in connected additive `RSM` panels; `eRm` alignment |
| `method = "JML"` | Jointly maximizes non-extreme examinee abilities and facet parameters | Sample spread of finite estimates only | Direct numerical alignment with `FACETS` Tables 7, 13, and 14; can inflate facet dispersion when ratings per examinee are few |

See [Measurement Models, Likelihood Estimators, and Standard
Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)
for likelihood objective functions, `JML` row-count accounting (`N`,
`CalibrationRows`, `FitDiagnosticRows`), Jeffreys-penalized Block-Schur
estimation (`method = "JML_jeffreys"`), and the exact formulas for
`ModelSE`, `RealSE`, `SandwichSE`, and contrast standard errors.

## Fitting the model and reading Fair Average scores

Fit a common-step `RSM` by `MML` to `example_core` and request Warm’s
`WLE` person scores:

``` r

fit_rsm <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "MML",
  person_score = "WLE"
)

fit_rsm$facets[, c("Facet", "Level", "Estimate", "RealSE", "FairM", "InfitMnSq")]
#>       Facet        Level    Estimate     RealSE    FairM InfitMnSq
#> 1     Rater          R01 -0.18292095 0.08200060 2.637956 0.9944853
#> 2     Rater          R02 -0.30735561 0.08308526 2.723215 0.8716036
#> 3     Rater          R03  0.17863661 0.08192437 2.386005 0.9139543
#> 4     Rater          R04  0.31163995 0.08305055 2.293618 0.9824158
#> 5 Criterion     Accuracy  0.23250790 0.08234058 2.348482 0.9638320
#> 6 Criterion      Content -0.38809704 0.08410675 2.777733 0.9536911
#> 7 Criterion     Language  0.09102646 0.08264095 2.447198 1.0268331
#> 8 Criterion Organization  0.06456268 0.08148501 2.465699 0.8187822
plot(fit_rsm, type = "wright", palette = "okabe_ito")
```

![Wright map of example_core placing 48 examinees, four raters, four
rubric criteria, step thresholds, and the Fair Average scale on a shared
logit axis.](get-started_files/figure-html/fit-mml-1.png)

`R04` (`+0.312` logits) is `0.619` logits stricter than `R02` (`-0.307`
logits). `FairM` translates each calibrated location back onto the 1–4
rubric holding other facets at their mean location (zero logits): for an
average performance, `R02` awards `2.72` points on expectation whereas
`R04` awards `2.29` points.

In incomplete operational designs where each examinee is scored by only
a subset of raters (`example_operational`: 48 examinees, 6 raters, 3
criteria, 282 ratings), raw averages (`ObsAvg`) reflect rater assignment
luck.
[`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md)
adjusts examinee scores for the assigned raters and criteria, either at
mean calibration locations (`FairM`) or on an explicit weighted
`reference_plan`:

``` r

op <- load_mfrmr_data("example_operational")
fit_op <- fit_mfrm(op, person = "Person", facets = c("Rater", "Criterion"), score = "Score")
fair <- fair_average_table(fit_op, facets = c("Person", "Rater"))
head(fair$raw_by_facet$Person, 5)
#>    Facet Level ObsCount   ObsAvg   ExpAvg    FairM    FairZ    Measure
#> 1 Person  P001        5 3.000000 2.914255 2.617855 2.617855  0.1874298
#> 2 Person  P002        6 3.333333 3.196490 2.876839 2.876839  0.5350002
#> 3 Person  P003        6 2.833333 2.809014 2.444499 2.444499 -0.0415184
#> 4 Person  P004        6 3.000000 2.940188 2.583993 2.583993  0.1427692
#> 5 Person  P005        6 2.666667 2.676863 2.310316 2.310316 -0.2215300
#>          SE
#> 1 0.4608246
#> 2 0.4552081
#> 3 0.4263194
#> 4 0.4327309
#> 5 0.4226740
```

Examinees `P001` and `P004` share the same raw mean (`ObsAvg = 3.000`),
but `FairM` separates them (`2.618` vs `2.584`) after accounting for the
severity of their assigned raters and observed criteria.

## Element fit diagnostics and local rater-by-criterion bias

Severity measures average harshness across all ratings; `Infit` and
`Outfit` mean-square statistics measure consistency with the fitted
model around that severity level. Values near `1.0` match model
expectations, values substantially above `1.0` reflect erratic
unexpected ratings, and values well below `1.0` reflect compressed or
overly predictable variation.

``` r

diag_op <- diagnose_mfrm(fit_op)
s_op <- summary(diag_op, rater_facet = "Rater", criterion_facet = "Criterion")
subset(s_op$fit_screen, Facet == "Rater",
       select = c(Level, Persons, RatingRows, Infit, Outfit, InfitZSTD, Flagged))
#>    Level Persons RatingRows     Infit    Outfit  InfitZSTD Flagged
#> 49   R01      16         47 0.9164849 0.9138059 -0.4182654   FALSE
#> 50   R02      19         56 1.0889891 1.1716864  0.5782530   FALSE
#> 51   R03      17         50 1.1638217 1.1430048  0.9296003   FALSE
#> 52   R04      16         47 1.0498685 1.0451123  0.3271506   FALSE
#> 53   R05      15         44 0.7912581 0.7900855 -1.0705354   FALSE
#> 54   R06      13         38 0.9472955 0.9464262 -0.1729076   FALSE
head(diag_op$unexpected, 4)
#>     Person Rater    Criterion Score Expected StdResidual
#> 90    P016   R02 Organization     4 1.733451    3.091554
#> 69    P012   R03 Organization     4 1.873285    2.738938
#> 282   P048   R06 Organization     4 2.074998    2.337698
#> 121   P021   R04      Content     1 2.813615   -2.112261
```

[`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
evaluates screening thresholds (`[0.70, 1.30]` by default) on
**unrounded** values; inspect
`summary(diag_op, include_person = TRUE, digits = 2)$fit_checks` to
audit elements where two-decimal rounding crosses a cutoff.

An acceptable overall `Infit` can still mask a localized interaction on
one rubric dimension.
[`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
performs the `FACETS` Table 13 / 14 conditional residual screen
(`df_method = "facets"` uses the von Davier integer-truncated degrees of
freedom):

``` r

marks <- load_mfrmr_data("example_bias")
fit_bias <- fit_mfrm(marks, "Person", c("Rater", "Criterion"), "Score", method = "JML")
bias <- estimate_bias(fit_bias, interaction_facets = c("Rater", "Criterion"), df_method = "facets")

subset(bias$table, LevelA == "R04" & LevelB == "Accuracy",
       select = c(ObsCount, ObsExpAvg, BiasSize, Lower95, Upper95, df, pValue, NTested, pAdj))
#>    ObsCount  ObsExpAvg BiasSize   Lower95  Upper95 df      pValue NTested
#> 13       24 -0.4689232 1.102137 0.4133376 1.790936 23 0.003055538      16
#>          pAdj
#> 13 0.04888861
```

On `Accuracy` (`24` ratings), `R04` scored `0.469` rubric points below
model expectation (`ObsExpAvg = -0.4689`), corresponding to a `+1.1021`
logit local severity shift (`pValue = 0.0031`, Holm-adjusted across all
`16` rater-by-criterion cells `pAdj = 0.0489`). Use a local bias flag to
review sample scripts and rubric descriptors for that cell, not to apply
an automatic additive score adjustment.

## Signed rater contrasts and tolerance decisions

To compare two raters, two criteria, or two rater panels directly, pass
named contrast weights and a prespecified practical `tolerance` (in
logits) to
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).
Contrast standard errors incorporate the joint estimation covariance
between levels.

When two panels of raters score the same 60 essays on *disjoint* sets of
criteria (`split-panels.rds`: Panel A scores `C1, C2`; Panel B scores
`C3, C4`), rater-panel severity and criterion difficulty are collinear
(`design_rank` is `67 of 68`, deficit `1`). Under a connected
unit-weight additive `RSM`, full `CML` withholds the unidentified
between-panel contrast (`PanelGap`) while extracting valid
conditional-information intervals for the identifiable within-panel
contrasts (`A21`, `B21`):

``` r

sp <- readRDS(system.file("examples", "split-panels.rds", package = "mfrmr"))
fit_sp <- fit_mfrm(sp, "Person", c("Rater", "Criterion"), "Score",
                   method = "CML", model = "RSM", rating_min = 1, rating_max = 5)
#> Warning: Additive facet design matrix is rank-deficient across (Rater,
#> Criterion): rank 7 < 8 free facet parameters (nullity = 1). Check for
#> confounded facets (e.g., nested/panel-mode-cohort collinearity) or supply
#> identifying anchors.

weights <- list(
  PanelGap = c(A1 = -1, A2 = -1, A3 = -1, B1 = 1, B2 = 1, B3 = 1) / 3,
  A21      = c(A2 = 1, A1 = -1),
  B21      = c(B2 = 1, B1 = -1)
)
contrasts <- mfrm_contrasts(fit_sp, weights, "Rater", response_id = "Person", tolerance = 0.30)
print(contrasts)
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

All three comparisons report `Decision = hold` at `±0.30` logits, for
three distinct statistical reasons shown in `Interpretation`:

- **`Not identified` (`PanelGap`)**: Shifting all Panel B raters by
  $`+\Delta`$ and criteria `C3, C4` by $`-\Delta`$ leaves every modeled
  response probability unchanged. Scoring more essays under the same
  split cannot resolve this confounding, and fixing all 60 person
  abilities (`8/9`) or two criteria within Panel A (`66/67`) leaves the
  deficit at `1`. Resolving `PanelGap` requires either crossing at least
  one common criterion across panels or anchoring at least one criterion
  in each panel externally (which makes `PanelGap` shift one-for-one
  with any anchor error while omitting anchor uncertainty from `SE`).
- **`Spans both limits` (`A21`)**: `A2 - A1` is identified (`+0.2101`
  logits, `SE = 0.4459`), but its 95% interval `[-0.6639, 1.0840]`
  extends past both `-0.30` and `+0.30`. Additional ratings per rater
  would narrow `SE`.
- **`Includes upper limit` (`B21`)**: `B2 - B1` has an entirely positive
  95% interval `[0.2806, 2.0801]`, establishing that `B2` is stricter
  than `B1`, but its unrounded lower endpoint (`0.28055`) remains just
  inside the `+0.30` tolerance bound.

## Next steps

- Read [Measurement Models, Likelihood Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)
  for `RSM`, `PCM`, and `GMFRM` parameterizations, `MML` / `CML` / `JML`
  / `JML_jeffreys` likelihood mechanics, `EAP` vs `WLE` scoring, and
  standard error formulas.
- Continue to [Applied Workflows: Contrasts, Testlets, Fixed Bundles,
  and Item
  Calibration](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)
  for cohort population models, hierarchical random-testlet calibration
  ([`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)),
  fixed-calibration scoring bundles, item-only IRT, and multi-threaded
  batch estimation.
- See [Rater Diagnostics, FACETS Alignment, and Subscore
  Dependability](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md)
  for `FACETS` table mappings, scale compression vs halo diagnostics,
  cohort linking under `MML`, Monte Carlo interval recovery results, and
  domain subscore dependability.
- See [Generalizability and Decision
  Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md)
  to project `G` and `Phi` dependability across alternative numbers of
  raters, tasks, and composite weights, or browse the [Visualization and
  Diagnostic
  Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.md).
