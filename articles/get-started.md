# Get Started: FACETS-Aligned Many-Facet Rasch Analysis

`mfrmr` places examinees, raters, rubric criteria, and rating categories
on a common logit scale from ordered rating data.

> **Choose your starting path**
>
> - **New to `mfrmr` or looking for `FACETS` alignment?** Follow this
>   page from top to bottom. We start with the Rating Scale Model
>   (`model = "RSM"`) estimated by Joint Maximum Likelihood
>   (`method = "JML"`), which aligns directly with `FACETS` Tables 4, 6,
>   7, 13, and 14.
> - **Migrating from `FACETS`?** Keep [Rater Diagnostics, FACETS
>   Alignment, and
>   Subscores](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md)
>   open alongside this guide, or run
>   [`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
>   in R for offline table-by-table lookup.
> - **Looking for exact equations, `MML` / `CML` likelihoods, or
>   standard-error formulas?** Jump to [Models, Estimators, and Standard
>   Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md).

## 1. Prepare your rating sheet

Every estimation and diagnostic function in `mfrmr` expects a
**long-format** data frame where **each row is one observed rating**
assigned by one rater to one examinee on one criterion or task. The
bundled `example_core` dataset contains 768 ratings from 48 examinees,
four raters (`R01`–`R04`), and four analytic criteria (`Accuracy`,
`Content`, `Language`, `Organization`) scored on a 1–4 rubric.

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_core")
head(ratings, 6)
#>         Study Person Rater Criterion Score Group
#> 1 ExampleCore   P001   R01   Content     3     A
#> 2 ExampleCore   P002   R01   Content     3     A
#> 3 ExampleCore   P003   R01   Content     4     A
#> 4 ExampleCore   P004   R01   Content     3     A
#> 5 ExampleCore   P005   R01   Content     2     A
#> 6 ExampleCore   P006   R01   Content     3     A
```

When importing your own spreadsheet from CSV, preserve leading zeroes in
ID columns and leave missing ratings blank or `NA`:

``` r

my_ratings <- read.csv(
  "ratings.csv",
  colClasses = c(Person = "character", Rater = "character", Criterion = "character"),
  na.strings = c("", "NA")
)
```

Before calibrating operational data, verify three input rules:

1.  **One row per observed rating**: Omit unassigned cells rather than
    coding them as zero. To audit missing submissions against a planned
    schedule, pass the roster to
    `describe_mfrm_data(..., expected_design = roster)`.
2.  **Declared rubric bounds**: If a rubric permits scores 1 through 5,
    pass `rating_min = 1, rating_max = 5` even if score 5 never appeared
    in the sample. Letting the modeled range shrink to observed scores
    changes threshold definitions and expected scores.
3.  **Separate performance IDs when needed**: If examinees submit
    multiple essays or recordings, keep the script/recording column
    outside `facets` unless task difficulty is estimated across crossed
    assignments, and pass it to `response_id` in connectivity and
    contrast checks.

### Sign convention and the additive Rating Scale Model

Under the additive Rating Scale Model (`model = "RSM"`), all criteria
share one set of category step thresholds $`\tau_k`$
($`\sum_k \tau_k = 0`$):

``` math
\log \frac{P(X_{nij} = k)}{P(X_{nij} = k - 1)} = \theta_n - \beta_i - \delta_j - \tau_k.
```

By default, every non-person facet enters with `Sign = -1` and is
centered to mean zero:

- **Person ability ($`\theta_n`$)**: Larger positive values mean
  stronger examinee performance and higher expected scores.
- **Rater severity ($`\beta_i`$)**: Larger positive values mean
  **stricter** scoring (lower expected scores for the same performance);
  negative values mean more lenient scoring.
- **Criterion difficulty ($`\delta_j`$)**: Larger positive values mean
  **harder** rubric criteria.

## 2. Run your first FACETS-aligned analysis (`RSM` + `JML`)

[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
runs the complete workflow in one call: connectivity audit, many-facet
calibration, generalizability study (`G-Study` / `D-Study`), and rater
diagnostics. Specify `model = "RSM", method = "JML"` to match standard
`FACETS` calibration (the function’s own default is `method = "MML"`,
covered in Section 6):

``` r

wf <- mfrm_analysis(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)

glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
#> # A tibble: 1 × 5
#>   n_obs n_person connected converged inference_status
#>   <int>    <int> <lgl>     <lgl>     <chr>           
#> 1   768       48 TRUE      TRUE      ready
raters <- tidy(wf, "raters")[c("term", "estimate", "std.error", "fair_m", "infit_mnsq", "outfit_mnsq", "flag")]
raters
#> # A tibble: 4 × 7
#>   term  estimate std.error fair_m infit_mnsq outfit_mnsq flag      
#>   <chr>    <dbl>     <dbl>  <dbl>      <dbl>       <dbl> <chr>     
#> 1 R01     -0.196    0.0973   2.64      1.05        1.04  Acceptable
#> 2 R02     -0.329    0.0977   2.73      0.923       1.04  Acceptable
#> 3 R03      0.191    0.0972   2.39      0.964       0.970 Acceptable
#> 4 R04      0.333    0.0976   2.29      1.04        1.02  Acceptable
plot(wf, type = "wright", palette = "okabe_ito")
```

![Wright map of example_core calibrated by RSM and JML, placing 48
examinees, four raters, four rubric criteria, shared step thresholds,
and the Fair Average scale on a common logit
axis.](get-started_files/figure-html/first-analysis-1.png)

### How to read the key output columns

| Column | What it measures | What to look for |
|----|----|----|
| `connected` | Whether all examinees and facets link on one common scale | Must be `TRUE` before comparing elements across subsets |
| `inference_status` | Overall numerical readiness (`"ready"` or `"review_required"`) | If `"review_required"`, inspect `summary(wf)$readiness` before trusting intervals |
| `estimate` | Calibrated location in logits (`Sign = -1` for non-person facets) | Positive = stricter rater / harder criterion; `0` = facet average |
| `std.error` | Model standard error (`ModelSE`; `RealSE` inflates for misfit $`> 1`$) | Smaller values indicate higher precision |
| `fair_m` | Model-adjusted expected score on the original rubric (`FACETS` `Fair(M)`) | Translates logits back to rubric points holding other facets at zero |
| `infit_mnsq`, `outfit_mnsq` | Consistency around a rater’s average severity (`Infit` weights on-target ratings; `Outfit` is sensitive to outliers) | Near `1.0` matches model expectations; `> 1.3` suggests noisy/erratic scoring, `< 0.7` suggests overly predictable/muted scoring (illustrative screening bounds) |
| `flag` | Combined workflow screening label | Uses unrounded `Infit` and `ZSTD`; treat flags as review prompts, not automatic exclusions |

On `example_core`, `R04` (+0.333 logits) is 0.662 logits stricter than
`R02` (-0.329 logits). Translated back onto the 1–4 rubric via `fair_m`,
an average performance is expected to receive 2.73 points from `R02`
versus 2.29 points from `R04`, while all four raters show acceptable
consistency (`Infit` near `1.0`).

To generate a standalone HTML summary or an individual rater feedback
sheet—or to look up `FACETS` Table 7 / 13 / 14 terms offline—use:

``` r

render_mfrm_report(wf, file = "assessment-summary.html", format = "html")
render_mfrm_report(wf, rater = "R04", file = "rater-R04.html", format = "html")
mfrmr_output_guide(7)
```

## 3. Incomplete designs, Fair Average scores, and connectivity

In operational assessments, each examinee is usually rated by only a
subset of judges. Raw averages (`ObsAvg`) then mix examinee ability with
rater assignment luck. In `example_operational` (48 examinees, 6 raters,
3 criteria, 282 ratings),
[`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md)
adjusts examinee scores for the severity of their assigned raters and
criteria:

``` r

op <- load_mfrmr_data("example_operational")
fit_op <- fit_mfrm(
  op,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)

fair_op <- fair_average_table(fit_op, facets = c("Person", "Rater"))
person_fair <- head(fair_op$raw_by_facet$Person, 5)
person_fair
#>    Facet Level ObsCount   ObsAvg   ExpAvg    FairM    FairZ     Measure
#> 1 Person  P001        5 3.000000 3.000000 2.755956 2.755956  0.44895870
#> 2 Person  P002        6 3.333333 3.333333 3.072687 3.072687  0.95383034
#> 3 Person  P003        6 2.833333 2.833333 2.512961 2.512961  0.07566026
#> 4 Person  P004        6 3.000000 3.000000 2.689148 2.689148  0.34626534
#> 5 Person  P005        6 2.666667 2.666667 2.345246 2.345246 -0.18663305
#>          SE
#> 1 0.5741120
#> 2 0.5848174
#> 3 0.5149447
#> 4 0.5268119
#> 5 0.5104359
```

Examinees `P001` and `P004` share the exact same raw average
(`ObsAvg = 3.000`), yet `FairM` separates them (2.756 vs 2.689) after
adjusting for who rated them and on which criteria. For a deeper guide
to `Fair(M)` vs. `Fair(Z)`, common weighted `reference_plan` scores, and
column-by-column `FACETS` Table 7 reconciliation, see [Interpreting Fair
Average Scores and Reconciling FACETS Table
7](https://ryuya-dot-com.github.io/mfrmr/articles/fair-average-guide.md).

### Checking assignment links before calibration

Incomplete designs need enough overlap to place all raters on one scale.
Two raters who score the same examinee on *different* essays link
through examinee ability under a single-ability model, yet share zero
identical performances. Passing `response_id` to
[`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
separates person-level linkage from performance-level linkage and checks
the location design rank:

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
connected component at the person level (`deficit = 0`). At the response
level (`unit = "response"`), however, only `A` and `B` scored the same
essay (`p1`, Essay `1`).

## 4. Element fit, unexpected ratings, and local bias (`FACETS` Tables 4, 7, 13, 14)

Use
[`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
on any fitted model to screen element fit (`[0.70, 1.30]` default bounds
evaluated on **unrounded** values) and extract unexpected individual
ratings (`FACETS` Table 4):

``` r

diag_op <- diagnose_mfrm(fit_op)
s_op <- summary(diag_op, rater_facet = "Rater", criterion_facet = "Criterion")
subset(
  s_op$fit_screen,
  Facet == "Rater",
  select = c(Level, Persons, RatingRows, Infit, Outfit, InfitZSTD, Flagged)
)
#>    Level Persons RatingRows     Infit    Outfit   InfitZSTD Flagged
#> 49   R01      16         47 0.8565740 0.8276824 -0.80712323   FALSE
#> 50   R02      19         56 1.1171340 1.2354090  0.65345565   FALSE
#> 51   R03      17         50 1.1345026 1.0690802  0.68930838   FALSE
#> 52   R04      16         47 1.0971383 1.1204987  0.48339253   FALSE
#> 53   R05      15         44 0.7931697 0.7632655 -1.06693456   FALSE
#> 54   R06      13         38 0.9883219 0.9829954 -0.05124974   FALSE
head(diag_op$unexpected, 4)
#>     Person Rater    Criterion Score Expected StdResidual
#> 90    P016   R02 Organization     4 1.519357    4.043597
#> 69    P012   R03 Organization     4 1.811571    3.101151
#> 183   P032   R04     Language     2 1.128562    2.530149
#> 70    P013   R02      Content     2 3.548294   -2.529106
```

An acceptable overall `Infit` can still mask a localized interaction on
one rubric dimension.
[`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
runs the `FACETS` Table 13 / 14 conditional residual bias screen
(`df_method = "facets"` uses the `FACETS` integer-truncated degrees of
freedom):

``` r

marks <- load_mfrmr_data("example_bias")
fit_bias <- fit_mfrm(
  marks,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)
bias <- estimate_bias(
  fit_bias,
  interaction_facets = c("Rater", "Criterion"),
  df_method = "facets"
)

bias_r04 <- subset(
  bias$table,
  LevelA == "R04" & LevelB == "Accuracy",
  select = c(ObsCount, ObsExpAvg, BiasSize, Lower95, Upper95, df, pValue, NTested, pAdj)
)
bias_r04
#>    ObsCount  ObsExpAvg BiasSize   Lower95  Upper95 df      pValue NTested
#> 13       24 -0.4689232 1.102137 0.4133376 1.790936 23 0.003055538      16
#>          pAdj
#> 13 0.04888861
```

On `Accuracy` (24 ratings), `R04` scored 0.469 rubric points below model
expectation (`ObsExpAvg` = -0.4689), corresponding to a +1.1021 logit
local severity shift (`pValue` = 0.0031, Holm-adjusted across all 16
cells `pAdj` = 0.0489). Treat a local bias flag as a cue to review
sample scripts and rubric descriptors for that cell, rather than
applying an automatic score adjustment.

To test whether a rater scores one **examinee group** more strictly than
another (Differential Facet Functioning, DFF), use
[`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
or pass `dff_group` to
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md);
see [Applied
Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html#which-raters-entered-the-group-comparison).

## 5. Compare raters directly with signed contrasts

To test whether the severity gap between two raters or two panels
exceeds a prespecified practical `tolerance` (in logits), pass zero-sum
contrast weights to
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).
Contrast standard errors automatically incorporate the joint estimation
covariance between levels:

``` r

weights <- list(
  R04_vs_R02 = c(R04 = 1, R02 = -1),
  R03_vs_R01 = c(R03 = 1, R01 = -1)
)
contrasts <- mfrm_contrasts(
  wf$fit,
  contrasts = weights,
  facet = "Rater",
  tolerance = 0.30
)
print(contrasts)
#> R04_vs_R02 is due for review. R03_vs_R01 is inconclusive at this tolerance.
#> JML | Rater | logits | 95% | model Wald | Pointwise (unadjusted)
#> Tolerance [-0.3, 0.3] logits. Decisions use unrounded limits.
#>    Contrast Decision       Interpretation Estimate     SE  Lower  Upper
#>  R04_vs_R02   review      Above tolerance   0.6622 0.1415 0.3848 0.9397
#>  R03_vs_R01     hold Includes upper limit   0.3868 0.1387 0.1149 0.6588
#> Shared performances unverified. Check task and response IDs.
#> R04_vs_R02 - Review the positive direction of the contrast.
#> R03_vs_R01 - Compare both endpoints with the upper tolerance limit.
```

Read `Decision` together with `Interpretation` and `NextCheck`:

- **`R04_vs_R02` (`review` — `Above tolerance`)**: The entire 95%
  confidence interval lies strictly above `+0.30` logits, flagging a
  practically meaningful severity difference for review.
- **`R03_vs_R01` (`hold` — `Includes upper limit`)**: The interval is
  strictly positive (establishing that `R03` is stricter than `R01`),
  yet its lower bound still sits inside the `±0.30` tolerance band, so
  practical excess is not established.

When two rater panels score disjoint sets of criteria
(`split-panels.rds`),
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
explicitly withholds unidentified contrasts (`Not identified`) while
still reporting intervals for identified within-panel comparisons; see
[Applied
Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.html#signed-rater-contrasts-confounded-panels-and-short-assessment-intervals).

## 6. When to move beyond `RSM` + `JML`

Starting with `model = "RSM", method = "JML"` gives a clean,
`FACETS`-aligned baseline. Use the tables below to decide when another
estimator or model better fits your study.

### Choosing an estimator (`method`)

| Estimator | Best suited for | Keep in mind |
|----|----|----|
| `method = "JML"` | **Default starting point for `FACETS` alignment** (Tables 4, 6, 7, 13, 14) and standard multi-facet calibration with adequate ratings per examinee | Can inflate facet dispersion when each examinee has very few ratings; sample spread of finite estimates only |
| `method = "MML"` *(function default)* | Estimating cohort ability mean and SD (`logits` / `logits^2`), small panels where `JML` inflates spread, `GMFRM`, random testlets, fixed scoring bundles ([`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)), and `TAM` alignment | Assumes a normal (or latent-regression) ability distribution; scores examinees via `EAP` or Warm’s `WLE` |
| `method = "CML"` | Distribution-free `RSM` / `PCM` calibration (`eRm` alignment) and extracting identifiable within-panel contrasts in confounded `RSM` panels | Does not estimate population variance; requires unit weights |
| `method = "JML_jeffreys"` | Small-panel sensitivity checks needing finite extreme-score estimates with Jeffreys/Firth bias reduction | Requires invertible joint information |

See [Choosing an Estimator: JML, MML, CML, and Jeffreys-Penalized
JML](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)
for side-by-side plots of short vs. long panels, extreme scores, and
scenario recommendations.

### Choosing a measurement model

| Assessment question | Specification | Where to read next |
|----|----|----|
| Common step spacings across criteria (standard `FACETS` baseline) | `fit_mfrm(..., model = "RSM")` | This guide |
| Criteria (or tasks) use distinct rating-scale step spacings | `fit_mfrm(..., model = "PCM", step_facet = "Criterion")` | [Models & Estimators](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md) |
| Raters and criteria both affect category spacing | `step_formula = ~ Rater + Criterion` or `~ Rater:Criterion` with MML | [Choosing Rater and Criterion Steps](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.md) |
| Raters or criteria differ in discrimination sharpness (`GMFRM`) | `fit_mfrm(..., model = "GPCM", step_facet = ..., slope_facet = ..., method = "MML")` | [GMFRM in Practice](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.md) · [Models & Estimators](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md) |
| Multiple criterion marks by one rater on one essay move together (halo / local dependence) | [`check_mfrm_testlet_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.md) then [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md) | [When Ratings on the Same Essay Move Together](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.md) |
| Rater severity drifts across scoring sessions or days | [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md) or `mfrm_analysis(..., occasion = "Wave")` | [Anchoring & Rater Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md) · [Models & Estimators](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md) |
| How many raters, tasks, or fixed rubric weights are needed for target reliability? | [`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md) and [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md) | [Generalizability and Decision Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md) |

> **What if `inference_status` is `"review_required"`?**
>
> Inspect `summary(wf)$readiness` (or `summary(fit)$readiness`). Point
> estimates remain visible for diagnosis, while confidence intervals and
> hypothesis tests are withheld whenever connectivity, rank, likelihood
> boundary, quadrature, or information checks fail. See [Troubleshooting
> Readiness Checks and Withheld
> Inference](https://ryuya-dot-com.github.io/mfrmr/articles/troubleshooting-readiness.md)
> for a code-by-code lookup dictionary.

## Next steps

- **[R User’s Companion: Pipelines, S3 Methods, and Reproducible
  Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.md)**:
  Reshape wide spreadsheets, chain `mfrm_workflow() |> step_mfrm_*()`,
  extract
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md) /
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md)
  /
  [`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md)
  tables, compare `JML` / `MML` / `CML` side by side, customize
  `ggplot2` plots, and automate batch reports.
- **[Choosing an
  Estimator](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)**
  and **[Anchoring, Wave Linking, and Rater
  Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md)**:
  Visual comparisons of `JML` / `MML` / `CML` / `JML_jeffreys`, plus
  practical linking, anchor-drift screening, and benchmark sensitivity.
- **[Fair Average Scores & FACETS Table
  7](https://ryuya-dot-com.github.io/mfrmr/articles/fair-average-guide.md)**
  and **[Rater Diagnostics, FACETS Alignment, and
  Subscores](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md)**:
  Reconcile `Fair(M)`, `Fair(Z)`, and `FACETS` Tables 4, 6, 7, 13, and
  14, build CSV pipelines, and check compression vs. halo patterns.
- **[Models, Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)**:
  Exact `RSM` / `PCM` / `GMFRM` equations, `JML` / `MML` / `CML`
  likelihoods, `EAP` vs `WLE`, and `ModelSE` / `RealSE` / `SandwichSE`
  definitions.
- **[Applied
  Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)**:
  Group fairness
  ([`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)),
  confounded panels, fixed scoring bundles, random-testlet sensitivity,
  and item-only IRT.
- **[Generalizability and Decision
  Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md)**
  and **[Visualization
  Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.md)**:
  Plan numbers of raters and fixed rubric weights, and explore
  interactive category probability curves.
