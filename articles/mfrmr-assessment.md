# Rater Diagnostics, FACETS Alignment, and Subscore Dependability

## Workflow calibration and FACETS table correspondence

> **Matching `FACETS` numerically vs. using the default `MML`
> workflow:** Pass `model = "RSM", method = "JML"` whenever you want
> direct numerical alignment with `FACETS` Tables 4, 6, 7, 13, and 14
> (see [Get
> Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.md)).
> The table-mapping example below uses the
> [`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
> default (`method = "MML"`), which produces the same table layout and
> also supports cohort population estimation and `TAM` alignment.

Start with `example_core`, where each row records one score (`1–4`) from
a `Rater` for a `Person` on an analytic `Criterion`.
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
fits the shared-step rating scale model (`RSM`), computes element fit
diagnostics, and runs an observed-score generalizability study:

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_core")
head(ratings[c("Person", "Rater", "Criterion", "Score")], 3)
#>   Person Rater Criterion Score
#> 1   P001   R01   Content     3
#> 2   P002   R01   Content     3
#> 3   P003   R01   Content     4

wf <- mfrm_analysis(ratings, person = "Person", facets = c("Rater", "Criterion"),
                    score = "Score")
glance(wf)[c("n_obs", "n_person", "connected", "converged", "inference_status")]
#> # A tibble: 1 × 5
#>   n_obs n_person connected converged inference_status
#>   <int>    <int> <lgl>     <lgl>     <chr>           
#> 1   768       48 TRUE      TRUE      ready
```

Verify `connected = TRUE` before comparing measures across rating
subsets. `inference_status = "ready"` indicates that numerical
connectivity, Hessian, and boundary checks passed; when
`"review_required"` appears, inspect `summary(wf)$readiness` before
interpreting confidence intervals.

### Mapping FACETS Tables 4, 6, 7, 13, and 14 to mfrmr

| FACETS report table | Corresponding `mfrmr` accessor or function |
|----|----|
| **Table 6** (vertical ruler / Wright map) | `plot(wf, type = "wright")` (add `person_display = "stars", persons_per_star = 3, yardstick = 2` for Table 6 star frequencies, or `reference_plan` for panel-specific `FairAverage` ticks). |
| **Table 7** (element measures, `Fair(M)`, separation, `Infit`/`Outfit`) | `tidy(wf, "raters")` and `tidy(wf, "persons")`; [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md) for separation/strata and unrounded fit screening; [`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md) for `FairM` and `FairZ`; `mfrmr_output_guide(7)` ([column-by-column Table 7 guide](https://ryuya-dot-com.github.io/mfrmr/articles/fair-average-guide.md)). |
| **Table 4** (unexpected responses) | `augment(wf)` or `diagnose_mfrm(fit)$unexpected` returning observed/expected scores, standardized residuals, and original input row indices (`.row_id` / `InputRow`). |
| **Tables 13 & 14** (local cell bias and pairwise contrasts) | `estimate_bias(fit, interaction_facets = c("Rater", "Criterion"), df_method = "facets")`, [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md), and `mfrmr_output_guide(13)` / `mfrmr_output_guide(14)`. |

``` r

plot(wf, type = "wright", person_display = "stars", persons_per_star = 3, yardstick = 2)

panel <- data.frame(Rater = c("R01", "R04"), Criterion = "Content", Weight = c(1, 2))
p <- plot(wf, type = "wright", reference_plan = panel, draw = FALSE)
attr(p, "mfrm_fair_average")[c("Logit", "FairAverage")]
```

When comparing numerical values against [FACETS Table
7](https://www.winsteps.com/facetman64/table7.htm), [Table
4](https://www.winsteps.com/facetman64/table4.htm), or [Table
14](https://www.winsteps.com/facetman64/table14.htm), match the
estimator (`method = "JML"`), scale origin and facet orientation,
retained rows, and extreme-score rules.

``` r

tidy(wf, "raters")[c("term", "estimate", "fair_m", "infit_mnsq", "outfit_mnsq", "flag")]
#> # A tibble: 4 × 6
#>   term  estimate fair_m infit_mnsq outfit_mnsq flag      
#>   <chr>    <dbl>  <dbl>      <dbl>       <dbl> <chr>     
#> 1 R01     -0.183   2.64      0.976       0.967 Acceptable
#> 2 R02     -0.307   2.72      0.848       0.907 Acceptable
#> 3 R03      0.179   2.38      0.903       0.900 Acceptable
#> 4 R04      0.312   2.29      0.967       0.949 Acceptable
```

`R04` exhibits higher overall severity (`estimate`) and lower
model-adjusted expected rubric score (`fair_m`) than `R02`. Always
interpret location (`estimate`) separately from consistency
(`infit_mnsq`, `outfit_mnsq`).

### Equal-workload D-study comparisons, residual review, and CSV pipelines

Use `tidy(wf, "d_study")` to compare candidate allocations at identical
per-examinee rating counts (`G` for relative ordering, `Phi` for
fixed-standard decisions):

``` r

plans <- tidy(wf, "d_study")
plans[plans$TotalRatingsPerPerson == 12L & plans$Rater %in% c(3L, 4L),
      c("Rater", "Criterion", "TotalRatingsPerPerson", "G", "Phi")]
#>    Rater Criterion TotalRatingsPerPerson         G       Phi
#> 16     4         3                    12 0.8624325 0.8313667
#> 21     3         4                    12 0.8596264 0.8280097
```

Extract large standardized residuals via `augment(wf)` to trace
unexpected scores back to original records, and export standalone HTML
summary and individual rater-feedback reports:

``` r

rows <- augment(wf)
unexpected <- rows[rows$UnexpectedFlag,
                   c(".row_id", "Person", "Rater", "Criterion", "Observed", "Expected", "StdResidual")]
unexpected <- unexpected[order(-abs(unexpected$StdResidual)), ]
head(unexpected, 3)
#> # A tibble: 3 × 7
#>   .row_id Person Rater Criterion    Observed Expected StdResidual
#>     <int> <chr>  <chr> <chr>           <dbl>    <dbl>       <dbl>
#> 1      71 P023   R02   Content             2     3.80       -4.27
#> 2     199 P007   R01   Organization        1     3.10       -2.75
#> 3     628 P004   R02   Accuracy            1     3.08       -2.69
ratings[head(unexpected$.row_id, 3), c("Person", "Rater", "Criterion", "Score")]
#>     Person Rater    Criterion Score
#> 71    P023   R02      Content     2
#> 199   P007   R01 Organization     1
#> 628   P004   R02     Accuracy     1

report_file <- tempfile(fileext = ".html")
render_mfrm_report(wf, format = "html", file = report_file)
rater_file <- tempfile(fileext = ".html")
invisible(render_mfrm_report(wf, rater = "R04", format = "html", file = rater_file))
```

When importing external CSV spreadsheets, preserve character IDs
(including leading zeroes), leave missing ratings blank or `NA`, declare
`rating_min` and `rating_max` from the rubric, and save intermediate
`step_mfrm_*()` stages. Note that a connected design can identify Rasch
calibration while still lacking sufficient crossed replication to
identify `G-Study` variance components:

``` r

csv_file <- tempfile(fileext = ".csv")
csv_example <- data.frame(Examinee = ratings$Person, Judge = ratings$Rater,
                          Dimension = ratings$Criterion, Rating = ratings$Score)
csv_example$Rating[2L] <- NA
utils::write.csv(csv_example, csv_file, row.names = FALSE, na = "")
own <- utils::read.csv(csv_file,
  colClasses = c(Examinee = "character", Judge = "character", Dimension = "character"),
  na.strings = c("", "NA"))

spec <- mfrm_workflow(own, "Examinee", c("Judge", "Dimension"), "Rating",
                      rater_facet = "Judge", rating_min = 1, rating_max = 4)
#> Warning: Omitted 1 rating row(s). First row: 2. Missing IDs: 0, missing scores:
#> 1, missing weights: 0, zero weights: 0.
calibrated <- step_mfrm_measure(spec)
#> Warning: Omitted 1 rating row(s). First row: 2. Missing IDs: 0, missing scores:
#> 1, missing weights: 0, zero weights: 0.
reviewed <- step_mfrm_diagnose(calibrated)
planned <- step_mfrm_gtheory(reviewed)
glance(planned)[c("n_obs", "connected", "inference_status", "phi_coef")]
#> # A tibble: 1 × 4
#>   n_obs connected inference_status phi_coef
#>   <int> <lgl>     <chr>               <dbl>
#> 1   767 TRUE      ready               0.862
```

``` r

criterion_levels <- unique(own$Dimension)
assigned <- criterion_levels[(match(own$Examinee, unique(own$Examinee)) - 1L) %%
                               length(criterion_levels) + 1L]
limited <- own[own$Dimension == assigned, ]
limited_fit <- mfrm_analysis(limited, "Examinee", c("Judge", "Dimension"), "Rating",
                             rater_facet = "Judge", rating_min = 1, rating_max = 4)
#> Warning: G-Study unavailable: The G-Study variance components are not
#> identifiable from these assignments. Add shared ratings or revise the
#> facet/nesting design.
glance(limited_fit)[c("connected", "inference_status")]
#> # A tibble: 1 × 2
#>   connected inference_status
#>   <lgl>     <chr>           
#> 1 TRUE      review_required
summary(limited_fit)$gtheory_reason
#> [1] "The G-Study variance components are not identifiable from these assignments. Add shared ratings or revise the facet/nesting design."
limited_report <- tempfile(fileext = ".html")
render_mfrm_report(limited_fit, format = "html", file = limited_report)
```

## Rater fit screening and across-criterion score patterns

`Infit` and `Outfit` mean-square screening flags depend on both the
chosen interval (`[0.70, 1.30]` by default, inclusive of endpoints,
evaluated on unrounded values) and how examinee ability enters residual
calculation (`fit_method = "posterior"` by default under `MML` vs
`"plugin"`):

``` r

screen_data <- mfrmr::load_mfrmr_data("example_bias")
screen_fit <- mfrmr::fit_mfrm(screen_data, "Person", c("Rater", "Criterion"), "Score",
                              method = "MML")
screen_diag <- mfrmr::diagnose_mfrm(screen_fit, fit_method = "plugin")
screen <- summary(screen_diag)$fit_screen
subset(screen, Facet == "Rater", c(Level, RatingRows, Infit, Outfit, Flagged))
#>    Level RatingRows     Infit    Outfit Flagged
#> 49   R01         96 0.9042873 0.8762687   FALSE
#> 50   R02         96 1.0972248 1.0711055   FALSE
#> 51   R03         96 0.6905973 0.6824206    TRUE
#> 52   R04         96 0.7780246 0.7729135   FALSE
```

Here plug-in mean squares flag one rater under `[0.70, 1.30]` and none
under `[0.50, 1.50]`. Always report both the fit basis and the screening
bounds when comparing summaries, and remember that opposing deviations
on two criteria can leave overall `Infit` near `1.0`.

To audit flat-profile scoring (assigning identical marks across all
analytic criteria on the same performance), inspect `AllEqualUnits`
relative to `MultiCriterionUnits`:

``` r

patterns <- summary(screen_diag, rater_facet = "Rater", criterion_facet = "Criterion")
patterns$rating_patterns$units[c("Level", "AllEqualUnits", "MultiCriterionUnits")]
#>   Level AllEqualUnits MultiCriterionUnits
#> 1   R01             1                  24
#> 2   R02             0                  24
#> 3   R03             1                  24
#> 4   R04             0                  24
```

Pass `unit` when examinees contribute multiple tasks or occasions so
multi-criterion counts group within individual performances.

## Local rater-by-criterion bias and FACETS Table 13 alignment

Suppose one examiner (`R04`) averaged `1.75` out of `4` on `Accuracy`
across `24` scored students (`42` total points) in a 48-student,
four-rater, four-criterion design (`example_bias`, `384` total marks).
Before concluding that `R04` applied the `Accuracy` rubric differently,
condition on the examinees `R04` actually rated and `R04`’s overall
strictness across all criteria.

Compare the conditional local bias estimate under shared thresholds
(`RSM`) and criterion-specific thresholds (`PCM`) using ordinary `JML`
(matching `FACETS 4.5.3` with additive effects, unit weights, centered
facets, and `Bias = Difficulty` orientation where positive `BiasSize` =
harsher local scoring and negative `ObsExpAvg` = fewer rubric points
awarded than expected):

``` r

marks <- load_mfrmr_data("example_bias")
accuracy <- lapply(c("RSM", "PCM"), function(model) {
  fit <- fit_mfrm(marks, person = "Person", facets = c("Rater", "Criterion"),
                  score = "Score", method = "JML", model = model,
                  rating_min = 1L, rating_max = 4L,
                  step_facet = if (model == "PCM") "Criterion")
  cells <- estimate_bias(fit, facet_a = "Rater", facet_b = "Criterion",
                         method = "local", p_adjust = "holm")$table
  row <- subset(cells, LevelA == "R04" & LevelB == "Accuracy")
  data.frame(Model = model, N = row$ObsCount, Given = row$ObsScore / row$ObsCount,
             Expected = row$ExpScore / row$ObsCount, Gap = row$ObsExpAvg,
             Logits = row$BiasSize, SE = row$BiasSE, df = row$df, Holm_p = row$pAdj)
})
knitr::kable(do.call(rbind, accuracy), digits = 4, row.names = FALSE)
```

| Model |   N | Given | Expected |     Gap | Logits |    SE |  df | Holm_p |
|:------|----:|------:|---------:|--------:|-------:|------:|----:|-------:|
| RSM   |  24 |  1.75 |   2.2189 | -0.4689 | 1.1021 | 0.333 |  23 | 0.0489 |
| PCM   |  24 |  1.75 |   2.2029 | -0.4529 | 1.0337 | 0.327 |  23 | 0.0698 |

Applying Holm’s multiplicity adjustment across **all 16**
rater–criterion cells (`df = 23` for `R04 × Accuracy`) yields
`pAdj = 0.0489` under `RSM` and `0.0698` under `PCM` for nearly
identical raw gaps (`-0.47` vs `-0.45` points). Under identical rows and
constraints, `FACETS 4.5.3` reported local shifts of `+1.1021` and
`+1.0337` logits (recomputing from printed `FACETS` shifts, SEs, and
`df` reproduces the exact same two 5% decisions; [FACETS Table
13](https://www.winsteps.com/facetman64/table13.htm)). On a crossed
five-category 48-person benchmark, `FairM` also agreed with two-decimal
`FACETS` Table 7 output to within `0.005` rubric points. Note that Table
14 local pairwise contrasts condition on the main calibration, whereas
overall rater differences require joint estimation covariance via
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
([Table 7](https://www.winsteps.com/facetman64/table7.htm) · [Table
14](https://www.winsteps.com/facetman64/table14.htm)).

### Statistical power of short-panel local bias screens

An empty flag table in a short panel does not prove absence of local
bias. In a simulation planting a true `1.0`-logit severity shift in one
`24`-rating rater–criterion cell (`500` trials per condition across two
assignments and two models), the Holm-adjusted screen flagged the
planted cell in only `4.4%` to `9.6%` of trials. Across `503` completed
paired `FACETS` runs (`9` of `512` sparsely linked panels did not
complete under default settings), `mfrmr` and `FACETS` agreed in all
`503` cases. Use companion simulation power checks ([`mfrmplanr`
bias-screen
planning](https://ryuya-dot-com.github.io/mfrmplanr/#plan-a-rater-by-criterion-bias-screen))
when sizing operational bias audits.

## Distinguishing location bias, scale compression, and halo

Individual rater-feedback cards separate three distinct rating patterns
that overall `Infit` alone can miss:

- **Location bias**: Systematic upward or downward shift in average
  observed-minus-expected scores on a specific criterion
  (`Top Pairwise Bias Contrasts`, quantified jointly via
  `estimate_bias(..., method = "joint")`).
- **Scale compression (central tendency)**: Pulling low expected
  performances upward and high expected performances downward within a
  domain, indicated by negative residual–expected score correlations in
  the **Central tendency screen**. Note that estimating examinee
  abilities induces a negative baseline correlation even under true
  model data (no fixed $`-1/(K-1)`$ offset applies across incomplete
  designs), so compare against design-matched raters on shared scripts.
- **Criterion halo**: Correlated standardized residuals across distinct
  criteria on the same performance (**Criterion halo screen**). Always
  inspect matched-person counts and compare within-rater residual
  correlations against between-rater correlations on co-rated
  performances before attributing positive correlation to halo.

In a two-round (`80` examinees per round) four-rater, four-criterion
illustration where `R04` compressed the high-minus-low criterion
difficulty gap from `1.80` to `0.45` logits with unit slopes, `R04`’s
overall `Infit MnSq` remained unflagged (`1.05` and `0.99`), whereas the
pairwise criterion screen flagged the compressed pair in both rounds
(`pAdj` `0.0021` and `9e-8`, joint interaction estimates `-1.09` and
`-1.77` logits against truth `-1.35`).

## Linking rater panels through shared performances and cohort models

Suppose Panel A (`R01, R02`) and Panel B (`R03, R04`) primarily score
separate student cohorts, linked by three shared examinees (`P012`,
`P024`, `P036`) scored by both panels:

``` r

panel_data <- mfrmr::load_mfrmr_data("example_core")
panel_data <- subset(panel_data, Person %in% c("P012", "P024", "P036") |
  (Group == "A") == (Rater %in% c("R01", "R02")))
panels <- list(B_minus_A = c(R01 = -.5, R02 = -.5, R03 = .5, R04 = .5))
panel_jml <- mfrmr::fit_mfrm(panel_data, "Person", c("Rater", "Criterion"), "Score", method = "JML")
comparison <- mfrmr::mfrm_contrasts(panel_jml, panels, "Rater", response_id = "Person")
comparison$estimates[c("Contrast", "Estimate", "SE", "Lower", "Upper", "SharedResponses", "Status")]
#>    Contrast Estimate        SE     Lower    Upper SharedResponses   Status
#> 1 B_minus_A 1.327247 0.4794712 0.3875008 2.266993               3 provided
comparison$overlap[c("Person", "Side", "Ratings", "ScoreTotal", "MaximumTotal")]
#>   Person     Side Ratings ScoreTotal MaximumTotal
#> 1   P012 negative       8         24           32
#> 2   P024 negative       8         30           32
#> 3   P036 negative       8         30           32
#> 4   P012 positive       8         17           32
#> 5   P024 positive       8         28           32
#> 6   P036 positive       8         26           32
```

The three shared performances yield an estimated panel difference of
`+1.33` logits (`95% CI [0.39, 2.27]`, incorporating inter-rater
covariance). If a single bridge performance receives all-maximum scores
from one panel, likelihood separation occurs and
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
withholds both point estimate and interval
(`Status = "no_finite_contrast_mle"`). In short connected `JML` panels
(`2,000` samples of `60` students, two three-rater panels, all four
five-category criteria, six shared performances, true gap `+0.70`), mean
`JML` point estimates averaged ~`0.10` logit high and nominal 95% Wald
intervals covered `+0.70` in `1,808` `RSM` (`90.40%`) and `1,819` `PCM`
(`90.95%`) samples.

Under `MML`, panel linking can also be evaluated under a common
population mean (`~ 1`) versus distinct cohort means (`~ Group`):

``` r

cohorts <- unique(panel_data[c("Person", "Group")])
mml_comparison <- lapply(list(common = ~ 1, by_group = ~ Group), function(population) {
  f <- mfrmr::fit_mfrm(panel_data, "Person", c("Rater", "Criterion"), "Score", method = "MML",
    population_formula = population, person_data = cohorts, person_id = "Person")
  list(panel = mfrmr::mfrm_contrasts(f, panels, "Rater", response_id = "Person")$estimates[
    c("Estimate", "Lower", "Upper", "SharedResponses")], population = f$population$table)
})
mml_comparison
#> $common
#> $common$panel
#>   Estimate     Lower    Upper SharedResponses
#> 1 1.114878 0.5874915 1.642263               3
#> 
#> $common$population
#>          Term   Estimate   ModelSE SandwichSE
#> 1 (Intercept) -0.0520541 0.1579507  0.1569572
#> 2          SD  0.9780798 0.1445754  0.1236536
#> 
#> 
#> $by_group
#> $by_group$panel
#>   Estimate     Lower    Upper SharedResponses
#> 1 1.077854 0.2740641 1.881644               3
#> 
#> $by_group$population
#>          Term    Estimate   ModelSE SandwichSE
#> 1 (Intercept) -0.02347267 0.2868526  0.2993394
#> 2      GroupB -0.05842375 0.4895877  0.4826107
#> 3          SD  0.97755261 0.1446047  0.1235562
```

Allowing a cohort mean difference widens the panel-difference interval
from `[0.59, 1.64]` to `[0.27, 1.88]` logits to reflect uncertainty in
the estimated `-0.06` logit cohort ability gap.

## Estimator selection and finite-sample recovery evidence

Match the analysis specification to the operational decision:

| Operational question | Baseline model and diagnostic | Key sensitivity check |
|----|----|----|
| Overall rater severity differences | `RSM` via `MML` or `CML`; read [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md) intervals alongside `Infit`/`Outfit` | Compare `PCM` when criteria use step transitions differently, and check `compare_methods = "CML"` |
| Facet-specific discrimination differences | Fixed-slope `PCM` vs `GPCM` freeing `slope_facet`; inspect slope intervals and `category_curves` | Verify quadrature stability (`quad_points`) and whether freeing slopes alters substantive classifications |
| Local rater-by-criterion bias, compression, or halo | [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md) (`Table 13/14`), central-tendency screen, and matched-person residual pairs | Cross-check flagged cells against co-rated scripts and design-matched simulated residual references |
| Subscore reporting and rater-count allocation | Domain `GPCM` slopes paired with multivariate [`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md) / [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md) (`G` vs `Phi`) | Verify variance-component identifiability and equal-workload `dstudy_frontier` trade-offs |

Compare `MML` and `CML` facet and `WLE` examinee estimates on identical
ratings within a workflow:

``` r

sensitivity <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure(person_score = "WLE", compare_methods = "CML")
summary(sensitivity)$method_comparison[
  c("Method", "ScoreMethod", "InferenceStatus", "PersonMAD", "RaterMaxDiff")]
#> # A tibble: 2 × 5
#>   Method ScoreMethod InferenceStatus PersonMAD RaterMaxDiff
#>   <chr>  <chr>       <chr>               <dbl>        <dbl>
#> 1 MML    WLE         ready             0           0       
#> 2 CML    WLE         ready             0.00150     0.000723
```

### Summary of Monte Carlo interval recovery studies

Across a `7,000`-fit study (`14` conditions × `500` repetitions; `6`
raters, `4` criteria, `5` categories `0–4`, `31`-point `MML` with
`N(0, 1)` ability; `100%` interval availability across all `500`
repetitions per condition, MCSE ~`1.0` percentage point near `95%`):

| Simulation design | Recovery finding | Practical implication |
|----|----|----|
| `RSM` with `30`, `120`, or `480` examinees and `4` vs `12` ratings per examinee | `ModelSE` 95% coverage for `R6 - R1` (truth `1.30` logits) was `94.6%–97.0%`. At `N = 120`, dropping from `12` to `4` ratings raised examinee `WLE` RMSE from `0.341` to `0.590` logits (mean width `1.31` to `2.35`). | Connected sparse overlaps can calibrate rater contrasts accurately while leaving individual examinee scores wide. |
| `RSM` (`N = 120`) with one low-exposure rater (`R6`: `4` examinees × `2` criteria = `8` ratings) | `R6` severity RMSE was `0.292` logits with `94.2%` coverage and mean interval width `1.13` logits. | Inspect per-rater exposure counts and interval width rather than relying on point ranks. |
| `GPCM` (`N = 120`, criterion slopes) at `12` vs `4` ratings per examinee | `C4` slope (truth `1.35`) RMSE rose from `0.123` to `0.347`; log-scale `ModelSE` coverage dropped from `96.4%` to `91.6%` (`458/500`, 95% MC interval `[88.8%, 93.7%]`). | Audit slope SEs and category transition counts before freeing slopes in sparse designs. |
| `RSM` (`N = 120`, `12` ratings) with unmodeled person-by-rater random effect (`SD = 0.6`) | `R6 - R1` exhibited `-0.203` logit bias; coverage dropped to `54.4%` (`ModelSE`) and `73.0%` (`SandwichSE`). | Model within-performance dependence explicitly ([`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)); cluster SEs do not remove point bias. |

In a companion `1,000`-dataset sparse `RSM` comparison (`60` examinees,
`6` raters, `4` criteria, `8` ratings per examinee), mean examinee RMSE
and `ModelSE` coverage were `0.535` / `92.0%` (`JML` with `0.3` extreme
adjustment), `0.425` / `96.1%` (`JML_jeffreys`), `0.422` / `95.1%`
(`MML`/`WLE`), and `0.435` / `94.5%` (`CML`/`WLE`). In a
two-slope-family `GPCM` study (`N = 60`, `2` tasks × `2` raters × `2`
criteria, `3` categories), doubling ratings per examinee from `4` to `8`
cut task-slope RMSE (truth `0.80`) from `0.191` to `0.097` and raised
coverage from `183/200` to `194/200`.

Before reporting intervals on operational data, audit (1) per-element
exposure and direct/indirect overlap, (2) category transition counts for
every level carrying free steps or slopes, and (3) whether rater
assignment was independent of expected examinee performance.

## Reference-plan score sensitivity, saved-calibration WLE, and subscore dependability

Nested `RSM`, `PCM`, and `GMFRM` likelihood-ratio tests and
identification constraints are covered in [Measurement Models,
Likelihood Estimators, and Standard
Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md).
When deciding whether freeing rater or criterion discrimination slopes
alters operational examinee decisions, compare model-expected rubric
scores on an explicit common `reference_plan` and verify out-of-sample
`WLE` scoring from a saved calibration object:

``` r

pcm_fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                    model = "PCM", step_facet = "Criterion", population_sd = 1)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
gpcm <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                 model = "GPCM", step_facet = "Criterion", slope_facet = "Rater",
                 spec = list(gpcm_mml_identification = "fixed_standard_normal"))
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable. The facet origins are also constrained. The
#> fixed cohort mean restricts the calibration. To allow an overall location shift
#> under a fixed population, specify a free unanchored facet with noncenter_facet.
dual <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                 model = "GPCM", step_facet = "Criterion",
                 slope_facet = c("Rater", "Criterion"),
                 spec = list(slope_reference = "Criterion",
                             gpcm_mml_identification = "fixed_standard_normal"))
anova(pcm_fit, dual)$comparison_basis$lrt_status
#> [1] "computed"
plan <- unique(ratings[c("Rater", "Criterion")])
plan_scores <- function(fit) {
  fair_average_table(fit, reference_plan = plan)$reference_scores[c("Person", "Estimate")]
}
paired <- merge(plan_scores(pcm_fit), plan_scores(dual), by = "Person",
                suffixes = c("_pcm", "_gmfrm"))
paired <- paired[complete.cases(paired), ]
paired$Change <- paired$Estimate_gmfrm - paired$Estimate_pcm
summary(paired$Change)
#>       Min.    1st Qu.     Median       Mean    3rd Qu.       Max. 
#> -4.018e-02 -1.412e-02 -7.721e-05 -2.699e-04  1.130e-02  6.012e-02
with(paired, table(PCM = Estimate_pcm >= 2.5, GMFRM = Estimate_gmfrm >= 2.5))
#>        GMFRM
#> PCM     FALSE TRUE
#>   FALSE    22    0
#>   TRUE      0   26
```

``` r

fit_file <- tempfile(fileext = ".rds")
saveRDS(dual, fit_file)
new_ratings <- ratings[ratings$Person == ratings$Person[1L], ]
new_ratings$Person <- "New-01"
predict(readRDS(fit_file), newdata = new_ratings, type = "wle")
#>   Person  Estimate        SE    Status
#> 1 New-01 0.6813057 0.3233523 converged
```

### Visualizing GMFRM slopes, conditional curves, and D-study frontiers

Inspect jointly estimated `GPCM` discrimination slopes (distinct from
`FACETS` Table 7 post-hoc diagnostic discriminations; see [GMFRM Slope
Identification and
Boundaries](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-slope-boundaries.md)
and [Category Probability
Surfaces](https://ryuya-dot-com.github.io/mfrmr/articles/probability-surfaces.md))
alongside conditional category curves and the equal-workload D-study
frontier:

``` r

plot(gpcm, type = "slopes")
```

![Estimated GPCM discrimination slopes for the four raters on the fixed
standard normal
scale.](mfrmr-assessment_files/figure-html/fitted-contexts-1.png)

``` r

plot(gpcm, type = "category_curves",
     newdata = data.frame(Rater = c("R01", "R04"), Criterion = "Content"))
```

![Conditional category probabilities for Content at different ability
levels, comparing raters R01 and
R04.](mfrmr-assessment_files/figure-html/fitted-category-curves-1.png)

``` r

common <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score")
planning <- step_mfrm_gtheory(common, target_g = 0.80, target_phi = 0.85,
                              d_study_grid = expand.grid(Rater = 1:5, Criterion = 2:4))
plot(planning, type = "dstudy_frontier")
```

![The G target of 0.80 is met at four raters and two criteria. The Phi
target of 0.85 is met at five raters and three
criteria.](mfrmr-assessment_files/figure-html/frontier-1.png)

### Domain discrimination, quadrature verification, and multivariate subscore dependability

When a rubric reports domain subscores—such as `ContentOrganization`
(`Content`, `Organization`) and `LanguageAccuracy` (`Language`,
`Accuracy`)—compare pooled versus within-domain `GPCM` criterion slopes,
verify adaptive quadrature stability (`31` vs `55` points), and evaluate
subscore and composite dependability (`60%` / `40%` weights) via
multivariate
[`step_mfrm_gtheory()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_gtheory.md):

``` r

domains <- list(ContentOrganization = c("Content", "Organization"),
                LanguageAccuracy = c("Language", "Accuracy"))

fit_criterion_slopes <- function(data, points = 31L) {
  fit_mfrm(data, "Person", c("Rater", "Criterion"), "Score",
           model = "GPCM", method = "MML", step_facet = "Common",
           slope_facet = "Criterion",
           spec = list(gpcm_mml_identification = "unconstrained_slopes",
                       slope_type = "ability_only",
                       noncenter_facet = c("Person", "Criterion")),
           control = list(mml_integration = "adaptive", quad_points = points))
}

pooled <- fit_criterion_slopes(ratings)
by_domain <- lapply(domains, function(criteria) {
  fit_criterion_slopes(ratings[ratings$Criterion %in% criteria, ])
})
fits <- c(list(Pooled = pooled), by_domain)
vapply(fits, function(fit) summary(fit)$readiness$status, character(1))
#>              Pooled ContentOrganization    LanguageAccuracy 
#>             "ready"             "ready"             "ready"
lapply(fits, function(fit) fit$slopes[c("Level", "Estimate", "ModelSE")])
#> $Pooled
#>          Level  Estimate   ModelSE
#> 1     Accuracy 0.8802090 0.1474991
#> 2      Content 0.9169468 0.1531756
#> 3     Language 1.2140590 0.1861104
#> 4 Organization 0.8999854 0.1494263
#> 
#> $ContentOrganization
#>          Level  Estimate   ModelSE
#> 1      Content 1.0373105 0.1799857
#> 2 Organization 0.9363035 0.1685322
#> 
#> $LanguageAccuracy
#>      Level  Estimate   ModelSE
#> 1 Accuracy 0.7503169 0.1443851
#> 2 Language 1.2004297 0.1986280
```

``` r

pooled_finer <- fit_criterion_slopes(ratings, points = 55L)
summary(pooled_finer)$readiness
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> character(0)
merge(pooled$slopes[c("Level", "Estimate")],
      pooled_finer$slopes[c("Level", "Estimate")],
      by = "Level", suffixes = c("_31_points", "_55_points"))
#>          Level Estimate_31_points Estimate_55_points
#> 1     Accuracy          0.8802090          0.8802090
#> 2      Content          0.9169468          0.9169468
#> 3     Language          1.2140590          1.2140590
#> 4 Organization          0.8999854          0.8999854
max(abs(fitted(pooled, type = "probs") - fitted(pooled_finer, type = "probs")))
#> [1] 7.064349e-12
```

``` r

wide <- stats::reshape(ratings[c("Person", "Rater", "Criterion", "Score")],
                       idvar = c("Person", "Rater"), timevar = "Criterion",
                       direction = "wide")
for (domain in names(domains)) {
  wide[[domain]] <- rowMeans(wide[paste0("Score.", domains[[domain]])])
}
multivariate <- step_mfrm_gtheory(wf, g_data = wide, g_facets = "Rater",
                                 g_scores = names(domains), g_weights = c(.6, .4))
tables <- summary(multivariate)$report_tables
tables[["Subscore generalizability"]][c("Score", "G", "Phi")]
#>                 Score         G       Phi
#> 1 ContentOrganization 0.8128267 0.8028766
#> 2    LanguageAccuracy 0.8251814 0.8112034
components <- tables[["Subscore variance-covariance components"]]
person_components <- components[components$Component == "Person", ]
person_components[c("ScoreA", "ScoreB", "Estimate", "CovarianceStatus")]
#>                ScoreA              ScoreB  Estimate   CovarianceStatus
#> 1 ContentOrganization ContentOrganization 0.3098035 invalid_covariance
#> 2    LanguageAccuracy ContentOrganization 0.3426603 invalid_covariance
#> 3    LanguageAccuracy    LanguageAccuracy 0.3739103 invalid_covariance
plot(multivariate, type = "gstudy")
```

![Generalizability and dependability of the two analytic domain
subscores and their weighted composite at observed rating
counts.](mfrmr-assessment_files/figure-html/multivariate-1.png)

## References

- Brennan, R. L. (2001). *Generalizability Theory*. Springer.
  <doi:10.1007/978-1-4757-3456-0>
- Eckes, T. (2015). *Introduction to Many-Facet Rasch Measurement*.
  Peter Lang. <doi:10.1007/978-3-662-45601-5>
- Linacre, J. M. (1989). *Many-Facet Rasch Measurement*. MESA Press.
- Uto, M., & Ueno, M. (2020). A generalized many-facet Rasch model and
  its Bayesian estimation using Hamiltonian Monte Carlo.
  *Behaviormetrika*, 47, 469–496. <doi:10.1007/s41237-020-00115-7>
