# Applied Workflows: Contrasts, Testlets, Fixed Bundles, and Item Calibration

## End-to-end workflow and reference-plan reporting

> **New to `mfrmr`?** Start with [Get
> Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.html)
> for a step-by-step `FACETS`-aligned `RSM` + `JML` introduction. This
> guide covers broader operational workflows—missing-roster audits,
> cohort population models, confounded panel contrasts, two-group DFF
> reporting, fixed scoring bundles, random-testlet sensitivity, and
> item-only IRT—using the package’s `MML` and `CML` estimators.

`mfrmr` provides C++ likelihood estimation (`MML`, `CML`, `JML`, and
`JML_jeffreys`), examinee scoring (`EAP` and Warm’s `WLE`), element fit
diagnostics, `RajuSA-Welch` local and pairwise bias / differential facet
functioning (`DFF`), color-vision-safe `ggplot2` visualizations,
observed-score generalizability analysis, and reproducible reports. Use
[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
for Markdown, HTML, or Word and
[`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
for Excel worksheets. Run
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
for a complete pipeline or chain
[`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md)
with `step_mfrm_*()` to inspect each stage separately.

Each row of the bundled `example_core` dataset records one rater’s score
for one examinee on one analytic criterion (`1–4`). Inspect
[`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md)
for connectivity and inference readiness before interpreting intervals.
The Wright map places examinee ability, rater severity, and criterion
difficulty on one logit scale, and
[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
compiles model fit, agreement, separation, `G-Study` / `D-Study`
projections, and readiness warnings—explicitly withholding quantities
that the fitted model or rating design cannot identify.

``` r

library(mfrmr)
ratings <- load_mfrmr_data("example_core")
wf <- mfrm_analysis(ratings, "Person", c("Rater", "Criterion"), "Score")
glance(wf)[c("n_obs", "connected", "converged", "inference_status")]
#> # A tibble: 1 × 4
#>   n_obs connected converged inference_status
#>   <int> <lgl>     <lgl>     <chr>           
#> 1   768 TRUE      TRUE      ready
plot(wf, type = "wright")
```

![Wright map showing the distribution of 48 examinees alongside the four
raters, four criteria, and category steps on a common logit
scale.](mfrmr-workflow_files/figure-html/workflow-wright-1.png)

``` r

plan <- data.frame(Rater = c("R01", "R02"),
                   Criterion = c("Content", "Organization"))
report_file <- render_mfrm_report(
  wf, file = tempfile(fileext = ".html"), format = "html", reference_plan = plan
)
feedback <- render_mfrm_report(wf, rater = "R01")
```

Reference-plan `FairM` intervals hold calibration and the specified
common plan fixed. Access unformatted tables directly via
`summary(wf, reference_plan = plan)$report_tables`, or supply a named
rater-to-panel vector to `rater_panels` to compare observed rater
groups. See
[`?mfrm_analysis`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
and
[`?render_mfrm_report`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
for output options, and the [FACETS alignment
guide](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.html)
for table-by-table correspondence.

## Pre-estimation connectivity, missing assignments, and category bounds

Verify assignment connectivity before fitting a measurement model:

``` r

head(ratings, 4)
#>         Study Person Rater Criterion Score Group
#> 1 ExampleCore   P001   R01   Content     3     A
#> 2 ExampleCore   P002   R01   Content     3     A
#> 3 ExampleCore   P003   R01   Content     4     A
#> 4 ExampleCore   P004   R01   Content     3     A

conn <- check_mfrm_connectivity(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
)
conn$connected
#> [1] TRUE
conn$n_subsets
#> [1] 1
```

### Auditing missing ratings against an assignment roster

In incomplete operational designs, distinguish cells that were never
assigned from planned ratings that are missing. The bundled
`example_operational` dataset contains `282` observed scores with no
`NA` entries, while its companion schedule `example_operational_design`
identifies six additional ratings that were assigned but not returned:

``` r

field <- load_mfrmr_data("example_operational")
roster <- load_mfrmr_data("example_operational_design")
review <- describe_mfrm_data(field, "Person", c("Rater", "Criterion"), "Score",
                             expected_design = roster)
subset(review$missing_by_level, Facet == "Rater",
       select = c(Level, InputRows, MissingScores, ExpectedCells, AbsentCells,
                  ExcludedCells, MissingExpectedRate))
#>   Level InputRows MissingScores ExpectedCells AbsentCells ExcludedCells
#> 1   R01        47             0            48           1             0
#> 2   R02        56             0            57           1             0
#> 3   R03        50             0            51           1             0
#> 4   R04        47             0            48           1             0
#> 5   R05        44             0            45           1             0
#> 6   R06        38             0            39           1             0
#>   MissingExpectedRate
#> 1          0.02083333
#> 2          0.01754386
#> 3          0.01960784
#> 4          0.02083333
#> 5          0.02222222
#> 6          0.02564103
```

Each rater is short one planned rating—a larger share of workload for a
rater assigned `39` cells than for one assigned `57`. `AbsentCells`
counts planned cells with no matching input row; `ExcludedCells` counts
planned cells with input rows but no usable score. Because the criterion
breakdown partitions the same scheduled cells, do not sum rater and
criterion totals together.

### Preserving declared rubric bounds with unobserved categories

In small or lenient panels, an endpoint category of the rubric may go
unused by one rater or criterion. Below, `R1` uses only `1–4` on a `1–5`
rubric, and every rater assigns `4` on `Organization`:

``` r

panel <- expand.grid(Person = 1:5, Rater = c("R1", "R2"),
                     Criterion = c("Content", "Organization"))
panel$Score <- with(panel, ifelse(Criterion == "Organization", 4L,
                         ifelse(Rater == "R1", pmin(Person, 4L), Person)))
with(panel, table(Rater, factor(Score, levels = 1:5)))
#>      
#> Rater 1 2 3 4 5
#>    R1 1 1 1 7 0
#>    R2 1 1 1 6 1
with(panel, table(Criterion, factor(Score, levels = 1:5)))
#>               
#> Criterion       1  2  3  4  5
#>   Content       2  2  2  3  1
#>   Organization  0  0  0 10  0
```

Retain `rating_min = 1, rating_max = 5` whenever category `5` was
permitted by the rubric. A shared threshold ladder (`model = "RSM"` or
`step_facet = "Common"` in `GPCM`) pools transitions across the panel,
whereas an unrestricted rater-specific or criterion-specific ladder
cannot estimate finite steps for an unobserved endpoint or constant
criterion. Inspect `fit$steps` and `fit$readiness`, and supply a
narrower `category_support` table only when the scoring rules genuinely
restrict allowed categories for specific elements.

## Cohort ability distributions, formula interactions, and reporting tables

Mathematical definitions for `RSM`, `PCM`, and `GMFRM`, nested
[`anova()`](https://rdrr.io/r/stats/anova.html) likelihood-ratio
comparisons, and estimator objective functions are presented in
[Measurement Models, Likelihood Estimators, and Standard
Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html).
Up to six non-person facets (such as rater, criterion, task, occasion,
mode, and form) can enter `facets` and `slope_facet` when the rating
design separates their effects; if one form is administered exclusively
online and another exclusively on paper, form and mode effects are
collinear.

In
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
`formula = ~ Rater + Criterion` declares additive main effects. Adding a
two-way term such as `~ Rater + Criterion + Rater:Group` estimates
zero-margin rater severity shifts across groups without adding a group
main effect. Always inspect `fit$interactions$ObsCount` for cell
support: an empty rater-by-group cell leaves the full interaction
unidentified under `CML`, whereas `MML` links separated groups only
through a shared population assumption.

### Estimating cohort ability mean and dispersion

With centered facets and thresholds, additive `RSM` and `PCM` fits under
`MML` estimate the normal population mean and `SD` by default. Compare a
fixed `N(0, 1)` `PCM` calibration against models freeing the mean alone
and freeing both mean and `SD`:

``` r

cohort_pcm <- function(...) {
  fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
           model = "PCM", step_facet = "Criterion", method = "MML", ...)
}
fixed_n01   <- cohort_pcm(population_sd = 1)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
mean_only   <- cohort_pcm(population_formula = ~1, population_sd = 1)
#> Warning: Specification note (not an error): Population mean coefficients are
#> estimated with SD fixed at 1. Their intervals condition on that SD.
free_cohort <- cohort_pcm()
compare_mfrm(fixed_n01, mean_only, free_cohort, nested = TRUE)$lrt
#>   Simpler Complex FreeParamsSimpler FreeParamsComplex df        ChiSq    pValue
#> 1 Model_1 Model_2                14                15  1 2.427715e-06 0.9987568
#> 2 Model_2 Model_3                15                16  1 4.412349e-02 0.8336240
c(mean = unname(free_cohort$population$coefficients["(Intercept)"]),
  SD = free_cohort$population$sigma, variance = free_cohort$population$variance)
#>         mean           SD     variance 
#> 0.0001228726 0.9735993494 0.9478956932
confint(free_cohort, component = "population")
#>                       2.5%     97.5%
#> Pop:(Intercept) -0.2929403 0.2931861
#> Pop:SD           0.7312384 1.2159603
```

`Pop:SD` is reported in logits and population variance in squared
logits. When category counts are sparse or true ability spread is near
zero, inspect `summary(free_cohort)$readiness` alongside optimizer
convergence before reporting intervals. Format multi-model calibration
tables with
[`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md),
and extract conditional expected scores or parameter intervals with
standard `S3` generics:

``` r

predict(
  free_cohort,
  newdata = data.frame(theta = c(-1, 0, 1), Rater = "R01", Criterion = "Content"),
  type = "response"
)
#> [1] 2.216332 2.889307 3.439168
head(confint(free_cohort, component = "facets"), 4)
#>                  2.5%       97.5%
#> Rater:R01 -0.34505971 -0.02275367
#> Rater:R02 -0.47229041 -0.14568270
#> Rater:R03  0.01855573  0.34059119
#> Rater:R04  0.15005573  0.47658384
```

``` r

cat(format_mfrm_table(list(Fixed_N01 = fixed_n01, Free_Cohort = free_cohort), nested = TRUE))
```

## Signed rater contrasts, confounded panels, and short-assessment intervals

### Separating within-panel contrasts from confounded panel gaps

In `split-panels.rds`, two three-rater panels score the exact same 60
essays (one essay per examinee), but Panel A scores criteria `C1, C2`
while Panel B scores `C3, C4`. Rater-panel severity cannot be separated
from criterion difficulty, so a rank-deficiency warning is expected.
Evaluate the between-panel contrast (`PanelGap`) and two within-panel
contrasts (`A21`, `B21`) against a prespecified `±0.30` logit tolerance:

``` r

d <- readRDS(system.file("examples", "split-panels.rds", package = "mfrmr"))
f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
              method = "CML", rating_min = 1, rating_max = 5)
#> Warning: Additive facet design matrix is rank-deficient across (Rater,
#> Criterion): rank 7 < 8 free facet parameters (nullity = 1). Check for
#> confounded facets (e.g., nested/panel-mode-cohort collinearity) or supply
#> identifying anchors.
w <- list(PanelGap = c(A1 = -1, A2 = -1, A3 = -1, B1 = 1, B2 = 1, B3 = 1) / 3,
          A21 = c(A2 = 1, A1 = -1), B21 = c(B2 = 1, B1 = -1))
x <- mfrm_contrasts(f, w, "Rater", response_id = "Person", tolerance = .30)
print(x)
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

- **`PanelGap`** (`Not identified`): Has no unique estimate under
  disjoint criteria. Crossing at least one common criterion across
  panels is required; adding more essays under the same split leaves the
  rank deficit unchanged.
- **`A21`** (`Spans both limits`): Identified within Panel A, with a 95%
  interval `[-0.6639, 1.0840]` extending past both `-0.30` and `+0.30`;
  evaluate whether additional ratings per rater would yield sufficient
  precision.
- **`B21`** (`Includes upper limit`): Entirely positive
  (`[0.2806, 2.0801]`), but its unrounded lower bound (`0.28055`)
  remains below `+0.30`, so practical excess above the tolerance band is
  not yet established.

Intervals are pointwise (unadjusted for multiplicity). Full `CML`
extraction under confounded locations applies to connected additive
`RSM` fits with unit weights, free common thresholds, and verified
interior conditional information; likelihood boundaries still withhold
intervals (`summary(x)[c("Contrast", "Status", "NextCheck")]`).

### Finite-sample coverage in short ordinary-JML panels

In ordinary `JML`,
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
reports observed overlap and a joint-covariance Wald interval (or an
explicit withholding status). Even when identified, short panels can
exhibit undercoverage due to `JML` dispersion inflation: across `2,000`
simulated samples of `60` examinees scored by two three-rater panels
using all four five-category criteria with six shared essays, nominal
95% `JML` intervals covered the true `+0.70` logit panel gap in `1,808`
`RSM` samples (`90.4%`) and `1,819` criterion-step `PCM` samples
(`91.0%`).

## Which raters entered the group comparison?

Differential facet functioning (DFF) asks whether a particular rater
scores one group more strictly than another. Decide the group comparison
and the minimum exposure before looking at the tests. Here we keep just
two of R01’s group B examinees to illustrate the two software defaults.
Neither default guarantees adequate precision.

``` r

sheet <- load_mfrmr_data("example_bias")
selected <- sheet$Rater == "R01" & sheet$Group == "B"
keep_id <- unique(sheet$Person[selected])[1:2]
sheet <- sheet[!selected | sheet$Person %in% keep_id, ]
facets <- c("Rater", "Criterion")
cal <- fit_mfrm(sheet, "Person", facets, "Score", method = "MML",
                rating_min = 1, rating_max = 4)
start <- mfrm_workflow(sheet, "Person", facets, "Score", fit = cal)
direct <- analyze_dff(cal, "Rater", "Group", sheet, focal = "B")
workflow <- step_mfrm_diagnose(start, dff_group = "Group", dff_focal = "B")
direct$eligibility
#>   Level ReferenceGroup FocalGroup ObsRef ObsFocal PersonsRef PersonsFocal
#> 1   R01              A          B     48        8         12            2
#> 2   R02              A          B     48       48         12           12
#> 3   R03              A          B     48       48         12           12
#> 4   R04              A          B     48       48         12           12
#>   MinObs RepeatedWithinPerson Eligible        Reason
#> 1     10                 TRUE    FALSE below_min_obs
#> 2     10                 TRUE     TRUE              
#> 3     10                 TRUE     TRUE              
#> 4     10                 TRUE     TRUE
counts <- c("MinObs", "ElementsExcluded", "ElementsUnavailable",
            "ElementsTested", "AdjustmentN")
rbind(direct = summary(direct)$overview[counts],
      workflow = summary(workflow)$dff_overview[counts])
#>          MinObs ElementsExcluded ElementsUnavailable ElementsTested AdjustmentN
#> direct       10                1                   0              3           3
#> workflow      2                0                   0              4           4
```

R01 contributed eight group B ratings across four criteria. The workflow
requires two ratings per group, so it tests R01. The direct call
requires ten and excludes R01. The person counts use distinct IDs within
each rater and group. Counting separate performances would require a
performance ID.

The four marks on an essay can share a judge’s impression. The default
tests do not model this halo effect. Multiplicity adjustment cannot
compensate for invalid individual p-values. `RepeatedWithinPerson` marks
opportunities for dependence, including ratings from different tasks.
Where this dependence is unresolved, retain the contrasts and withhold
tests for the whole comparison. For the workflow use
`dff_repeated = "withhold"`.

``` r

guarded <- analyze_dff(cal, "Rater", "Group", sheet, focal = "B",
                       repeated = "withhold")
summary(guarded)$screening
#>   Level      Status                Reason InAdjustment RepeatedWithinPerson
#> 1   R01    excluded         below_min_obs        FALSE                 TRUE
#> 2   R02 unavailable repeated_person_level        FALSE                 TRUE
#> 3   R03 unavailable repeated_person_level        FALSE                 TRUE
#> 4   R04 unavailable repeated_person_level        FALSE                 TRUE
```

The support view keeps R01 visible. Group N counts distinct examinees in
the group. Shared counts those scored by this rater and at least one
other rater in the same group. The shaded columns count ratings at each
score. Use `print(direct, type = "support")` for the full table.

``` r

subset(summary(direct)$support, Level == "R01")
#>   Level Group GroupPersons Persons SharedPersons Ratings MinObs   CountStatus
#> 1   R01     A           24      12            12      48     10           met
#> 2   R01     B           24       2             2       8     10 below_min_obs
#>   Score_1 Score_2 Score_3 Score_4
#> 1       0      11      17      20
#> 2       1       2       3       2
plot(direct, type = "support", palette = "viridis", base_size = 9)
```

![R01 has two group B examinees and eight ratings, below the minimum of
ten.](mfrmr-workflow_files/figure-html/dff-support-1.png)

For a large panel, set `per_page` to keep both groups for each rater
together. Without paging the default plot displays at most 25 raters.
Paging includes all levels unless you set `top_n`, which applies once
before splitting. Select a page directly or save the result for editing.
The numbers and colour scale on a page stay the same either way.

``` r

pages <- plot(direct, type = "support", per_page = 2)
length(pages)
#> [1] 2
```

Run `print(pages)` to view the first page and press Return to advance in
an interactive R session. Use `ask = FALSE` in the plot call for
continuous output. A PDF device receives all pages without prompting.
For a workflow,
`plot(workflow, type = "dff_support", per_page = 2, draw = FALSE)`
returns the plots without drawing them. The contrast plot ranks eligible
raters by absolute contrast. The adjustment still covers the original
family of tests across all pages.

To reproduce the direct call, keep the split-element MML
likelihood-ratio test and Holm adjustment and set the workflow threshold
to ten. The code below checks the entire test table, including standard
errors and p-values.

``` r

matched <- step_mfrm_diagnose(start, dff_group = "Group", dff_focal = "B",
                              dff_min_obs = 10L)
summary(matched)$dff_screening
#>   Level      Status        Reason InAdjustment RepeatedWithinPerson
#> 1   R01    excluded below_min_obs        FALSE                 TRUE
#> 2   R02 not_flagged                       TRUE                 TRUE
#> 3   R03 not_flagged                       TRUE                 TRUE
#> 4   R04 not_flagged                       TRUE                 TRUE
direct$table[c("Level", "Contrast", "SE", "pValue", "pAdj")]
#>   Level   Contrast        SE    pValue      pAdj
#> 1   R02 -0.2326986 0.3923218 0.5525637 1.0000000
#> 2   R03 -0.3917566 0.4061607 0.3326247 0.9978742
#> 3   R04  0.2430995 0.4084750 0.5507619 1.0000000
r3 <- subset(direct$table, Level == "R03")
```

**Example report.** We compared rater severity for group B relative to
group A. Positive contrasts indicate greater severity for B. We required
at least ten ratings per group, excluding R01 (two group B examinees,
eight ratings). We tested the remaining 3 raters using split-element MML
likelihood-ratio tests and applied Holm adjustment across the 3
available tests. For R03 the estimated severity difference was -0.392
logits (model-based SE 0.406, unadjusted *p* = 0.333, adjusted *p* =
0.998). The estimate suggests less severity for group B. The uncertainty
precludes a conclusion of equal treatment.

### Eligibility and unavailable tests

For a separate illustration, keep the two-rating workflow threshold and
use the stratified Mantel-Haenszel (MH) mean-score test. Here R01 meets
the threshold, but no stratum for R01 contains both groups. That test is
unavailable and contributes no p-value to the adjustment. A tested rater
with no flag has a different status.

``` r

mh <- step_mfrm_diagnose(start, dff_group = "Group", dff_method = "mh")
summary(mh)$dff_screening
#>   Level      Status           Reason InAdjustment RepeatedWithinPerson
#> 1   R01 unavailable no_common_strata        FALSE                 TRUE
#> 2   R02 not_flagged                          TRUE                 TRUE
#> 3   R03 not_flagged                          TRUE                 TRUE
#> 4   R04 not_flagged                          TRUE                 TRUE
#>   SharedPlans SharedStrata UsableStrata UsableRef UsableFocal MirrorLevel
#> 1           2            0            0         0           0        <NA>
#> 2           3            3            3        12          12        <NA>
#> 3           3            3            3        12          16        <NA>
#> 4           2            2            2         8          12        <NA>
summary(mh)$dff_mh_persons
#>   Level Group Persons MatchedPersons UsablePersons
#> 1   R01     A      12              0             0
#> 2   R01     B       2              0             0
#> 3   R02     A      12              3             3
#> 4   R02     B      12              3             3
#> 5   R03     A      12              3             3
#> 6   R03     B      12              4             4
#> 7   R04     A      12              2             2
#> 8   R04     B      12              3             3
mh$diagnostics$dff[c("Level", "Contrast", "SE", "pValue", "pAdj")]
#> # A tibble: 4 × 5
#>   Level Contrast     SE pValue  pAdj
#>   <chr>    <dbl>  <dbl>  <dbl> <dbl>
#> 1 R01    NA      NA     NA        NA
#> 2 R02     0       0.330  1         1
#> 3 R03    -0.025   0.249  0.920     1
#> 4 R04     0.0357  0.319  0.911     1
```

Each stratum matches the exact total and the full set of rater and
criterion combinations, including repetitions. In `dff_mh_persons`,
compare `Persons` with `MatchedPersons` for each group. The latter
counts people in strata shared by both groups. `UsablePersons` further
requires variation in the rater’s scores in the stratum. For R01 both
groups have zero matched persons. The screening columns `UsableRef` and
`UsableFocal` count ratings that contribute after matching. Repeated
ratings from the same rater on one essay may still be dependent.

The matching total includes the rater being tested. If one rater scores
group B more strictly, matching on this total can also flag raters who
have kept their scoring unchanged. Check `MirrorLevel` in the screening
table. When the only shared plan for two raters is their own pair, with
one score each, a fixed total makes their contrasts equal and opposite.
Both flags then describe the same comparison. To assess which rater
changed, review common scripts scored by additional raters or use an
independent reference.

For the default severity direction, the MH contrast is a weighted mean
of group A scores minus group B scores within usable strata, in **score
points**. Positive values again indicate lower scores for group B. The
MML severity difference above is measured in **logits**. The two
magnitudes are on different scales. A nonsignificant test alone
establishes neither equivalence nor fairness.

## Fixed-calibration scoring, rater omission, and additional ratings

### Sensitivity of examinee classifications to omitting one rater

To audit whether individual pass/fail classifications depend on a single
examiner, freeze a pilot `MML` calibration with
[`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
and re-score examinees omitting one rater at a time:

``` r

pilot <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score", method = "MML")
bundle <- mfrm_calibration_bundle(pilot, "pilot-v1")
check <- score_mfrm_bundle(bundle, ratings, leave_one_out = "Rater", cut_scores = 0)
check$influence_summary
#>   Facet Level Affected Comparable Unavailable MeanAbsChange MaxAbsChange Higher
#> 1 Rater   R01       48         48           0     0.1504618    0.6071492      0
#> 2 Rater   R02       48         48           0     0.1294843    0.4431945      0
#> 3 Rater   R03       48         48           0     0.1696819    0.4606095      2
#> 4 Rater   R04       48         48           0     0.1784584    0.4940039      1
#>   Lower Changed
#> 1     1       1
#> 2     2       2
#> 3     1       3
#> 4     3       4
subset(check$influence, !Comparable | DecisionChanged,
       select = c(Level, Person, BaselineEstimate, Estimate, Change, Status))
#>     Level Person BaselineEstimate      Estimate      Change    Status
#> 17    R01   P017       0.16616258 -0.1921400299 -0.35830261 converged
#> 60    R02   P012       0.07561912 -0.2702325993 -0.34585172 converged
#> 83    R02   P035       0.07561912 -0.0309671379 -0.10658626 converged
#> 112   R03   P016      -0.10444797  0.0447540436  0.14920201 converged
#> 125   R03   P029       0.07561912 -0.0749925972 -0.15061172 converged
#> 135   R03   P039      -0.01449231  0.0447540436  0.05924636 converged
#> 155   R04   P011       0.25741964 -0.1191798645 -0.37659950 converged
#> 179   R04   P035       0.07561912 -0.0001383195 -0.07575744 converged
#> 181   R04   P037       0.07561912 -0.1191798645 -0.19479899 converged
#> 183   R04   P039      -0.01449231  0.1198413653  0.13433368 converged
```

Both baseline and leave-one-out scores use `WLE` on the frozen scale,
with unrounded values governing classification (equality enters the
higher category). If an examinee loses all ratings upon omission,
`Status` is `"no_usable_ratings"`. To test the influence of shared
examinees on a calibrated rater contrast instead, pass
`leave_one_out = "shared"` to
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

### Forecasting classification error reduction from an additional rating

When second-scoring capacity is limited,
[`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
forecasts conditional classification changes from adding a specified
second rater (`R04`) to an initial rater’s four criterion scores (`R01`)
under a fixed calibration and ability distribution:

``` r

first <- unique(ratings[ratings$Rater == "R01", c("Rater", "Criterion")])
second <- transform(first, Rater = "R04")
grid <- seq(-5.475, 5.475, by = 0.05)
paired <- classification_table(pilot, first, additional_plan = second,
    cut_scores = 0, theta = grid, theta_weights = dnorm(grid))$additional
paired$marginal
#>   ErrorBefore ErrorAfter  Corrected   Worsened         Up       Down   Changed
#> 1   0.1712524   0.128443 0.07904453 0.03623516 0.06208135 0.05319834 0.1152797
#>   ErrorReduction    Status SourceStatus OverBefore UnderBefore  OverAfter
#> 1     0.04280938 available        ready 0.08866628  0.08258611 0.07170309
#>   UnderAfter
#> 1 0.05673993
paired$by_score[, c("RawSum", "WLE", "Changed", "Corrected", "Worsened",
                    "ErrorReduction")]
#>    RawSum        WLE      Changed    Corrected     Worsened ErrorReduction
#> 1       4 -3.5512095 3.302602e-08 1.795612e-08 1.506990e-08   2.886220e-09
#> 2       5 -2.3530453 4.285705e-06 2.364751e-06 1.920954e-06   4.437970e-07
#> 3       6 -1.7329741 1.742019e-04 9.805240e-05 7.614952e-05   2.190288e-05
#> 4       7 -1.2759411 3.062407e-03 1.771328e-03 1.291079e-03   4.802494e-04
#> 5       8 -0.8905260 2.694396e-02 1.618448e-02 1.075948e-02   5.425004e-03
#> 6       9 -0.5391648 1.300640e-01 8.235126e-02 4.771272e-02   3.463854e-02
#> 7      10 -0.2005660 3.715041e-01 2.529323e-01 1.185718e-01   1.343605e-01
#> 8      11  0.1411486 3.175145e-01 2.287068e-01 8.880774e-02   1.398991e-01
#> 9      12  0.5016955 9.849892e-02 6.682537e-02 3.167356e-02   3.515181e-02
#> 10     13  0.9018753 1.658129e-02 1.076276e-02 5.818527e-03   4.944238e-03
#> 11     14  1.3784421 1.290706e-03 8.110002e-04 4.797054e-04   3.312947e-04
#> 12     15  2.0217609 3.355220e-05 2.057773e-05 1.297446e-05   7.603268e-06
#> 13     16  3.2457506 0.000000e+00 0.000000e+00 0.000000e+00   0.000000e+00
```

`ErrorReduction` subtracts the combined-plan classification error
probability from the initial-plan error probability at each initial raw
sum (`RawSum`); negative values indicate initial totals where adding the
specified rater increases expected errors under conditional
independence.

## Residual patterns, local dependence, and random-testlet models

For a single rating sheet that connects these diagnostics to decisions,
see
[`vignette("mfrmr-rating-dependence", package = "mfrmr")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.md).
It follows 30 double-scored and 30 singly scored essays through both
models.

### Within-criterion score spread and simulated residual PCA

Inspect category spread and residual–expected correlations by rater and
criterion on the saved operational `MML` calibration:

``` r

field_fit <- readRDS(system.file("examples", "operational-mml.rds",
                                 package = "mfrmr"))$fit
patterns <- summary(diagnose_mfrm(field_fit), rater_facet = "Rater",
                    criterion_facet = "Criterion")$rating_patterns
subset(patterns$by_criterion, Criterion == "Content")
#>    Level Criterion Persons RatingRows AtMinimum AtMaximum RowsWith3Plus
#> 1    R01   Content      15         15         0         5            15
#> 4    R02   Content      19         19         1         5            19
#> 7    R03   Content      17         17         4         1            17
#> 10   R04   Content      15         15         3         1            15
#> 13   R05   Content      15         15         1         3            15
#> 16   R06   Content      13         13         2         1            13
#>    BottomTwo TopTwo BottomTwoPercent TopTwoPercent   SDScore
#> 1          4     11         26.66667      73.33333 0.7988086
#> 4          8     11         42.10526      57.89474 0.9176629
#> 7          9      8         52.94118      47.05882 0.9195587
#> 10         8      7         53.33333      46.66667 0.8997354
#> 13         7      8         46.66667      53.33333 0.8997354
#> 16         8      5         61.53846      38.46154 0.8548504
#>    ResidualExpectedCorrelation CorrelationPersons CorrelationRows      Status
#> 1                   0.10981647                 15              15 descriptive
#> 4                  -0.03259852                 19              19 descriptive
#> 7                   0.23976542                 17              17 descriptive
#> 10                 -0.14130563                 15              15 descriptive
#> 13                  0.34928536                 15              15 descriptive
#> 16                 -0.03196859                 13              13 descriptive
```

To evaluate whether the first residual eigenvalue exceeds what a
single-ability additive model generates under the exact same incomplete
assignment, supply `pca_reps` to
[`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
(available for additive `MML` `RSM` and `PCM`):

``` r

pc <- diagnose_mfrm(field_fit, pca_reps = 99L, pca_seed = 11L,
                    rater_facet = "Rater", criterion_facet = "Criterion")
#> Warning: Some residual PCAs were unavailable. See pca_reference for usable
#> counts and reasons.
ref <- summary(pc)$pca_reference
ref[, c("Facet", "Eigenvalue", "Attempted", "Ready", "Usable",
        "Median", "Upper95", "UpperTail")]
#>       Facet Eigenvalue Attempted Ready Usable   Median  Upper95 UpperTail
#> 1     Rater         NA        99    99      0       NA       NA        NA
#> 2 Criterion   1.517579        99    99     99 1.487022 1.696032      0.36
ref$Reason[ref$Facet == "Rater"]
#> [1] "Residual correlations are unavailable for one or more columns or pairs. Check shared-person counts and residual variation; missing correlations are not replaced with zero."
criteria <- pc$residual_pca_by_facet$Criterion
criteria$pca$contribution[, 1]
#>      Content     Language Organization 
#>    37.914671     5.142542    56.942787
plot(pc, type = "residual_pca", facet = "Criterion")
```

![The first residual contrast separates Organization from Content and
Language. Content has a larger absolute loading than
Language.](mfrmr-workflow_files/figure-html/residual-loadings-1.png)

Compare `Usable` against `Attempted` replicates (use `999` draws when a
~`0.7` percentage-point Monte Carlo SE near the 5% tail is required),
and avoid column-mean imputation on unassigned cells in external PCA
checks.

### Within-performance residual pairs and hierarchical random-testlet fits

When a judge assigns multiple analytic criterion marks to the same
essay, a shared essay-level impression (halo) can induce positive
within-rater residual correlation relative to different raters scoring
the same essay:

``` r

paired_res <- summary(pc)$rating_patterns
paired_res$residual_pairs[, c("CriterionA", "CriterionB", "MatchedPersons",
                              "SameRater", "OtherRater", "Gap")]
#>   CriterionA   CriterionB MatchedPersons    SameRater  OtherRater         Gap
#> 1    Content     Language             44  0.004812176 -0.25089969  0.25571186
#> 2    Content Organization             44 -0.233142400 -0.27412771  0.04098531
#> 3   Language Organization             44 -0.231407067 -0.02868821 -0.20271886
paired_res$residual_gap
#>   Pairs UsablePairs        Gap Requested Attempted Converged Ready Usable
#> 1     3           3 0.03132611        99        99        99    99     99
#>        Median   Upper95 AtLeastObserved UpperTail Reason
#> 1 -0.03178115 0.1475243              28      0.29
```

Treating locally dependent criterion marks as conditionally independent
narrows examinee uncertainty intervals.
[`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
estimates one-stage (`testlet = "Rater"` when each rater scores one
essay per examinee) or two-stage (`testlet = c("Task", "Rater")` across
repeated tasks) random-testlet `RSM` and `PCM` models by
dimension-reduced `MML`.

Load the one-stage fit for `example_core` to score a new examinee. To
reproduce the calibration, replace the loading step with the commented
call to
[`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md).
Refit whenever the ratings change.

``` r

fit_testlet <- readRDS(system.file("examples", "core-testlet.rds",
                                  package = "mfrmr", mustWork = TRUE))
# fit_testlet <- fit_mfrm_testlet(ratings, "Person", "Rater",
#                                 c("Rater", "Criterion"), "Score", model = "RSM")
fit_testlet$variance_components
#>               Component     Estimate        SD    ModelSE SandwichSE AtBoundary
#> 1        PopulationMean -0.003198402        NA 0.15119014 0.15081979      FALSE
#> 2        PersonVariance  0.964916127 0.9823014 0.24971225 0.19583152      FALSE
#> 3 TestletVariance:Rater  0.040015447 0.2000386 0.06227811 0.05707378      FALSE
fit_testlet$readiness
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> NULL

new_ratings <- data.frame(Person = "new-01", Rater = "R01",
                          Criterion = c("Content", "Organization"), Score = c(2, 1))
predict(fit_testlet, newdata = new_ratings, type = "person")
#>   Person ObsCount  Estimate        SD     Lower     Upper    LogLik
#> 1 new-01        2 -1.057762 0.6833567 -2.397116 0.2815928 -2.844653
predict(fit_testlet, newdata = new_ratings, type = "fair_score")
#>   Person ObsCount Estimate   PlugIn    Lower    Upper
#> 1 new-01        2 1.872965 1.828151 1.285125 2.700944
```

Compare examinee cut-score decisions and rater contrasts between the
additive `MML` calibration (`pilot`) and the random-testlet calibration
(`fit_testlet`) on the same data:

``` r

sensitivity <- compare_mfrm(pilot, fit_testlet, cut_scores = c(pass = 0),
    facet_contrasts = list(pair = c(R01 = 1, R02 = -1)), tolerance = .30)
sensitivity$score_summary
#>   Total Comparable Unavailable MeanAbsChange MaxAbsChange FirstMeanSD
#> 1    48         48           0   0.008047438   0.01906906   0.3126137
#>   SecondMeanSD Changed
#> 1     0.328249       0
sensitivity$classification
#>   Label CutScore Total Comparable Unavailable Up Down Changed StableBelow
#> 1  pass        0    48         48           0  0    0       0          23
#>   StableAbove
#> 1          25
subset(sensitivity$persons, !Comparable | DecisionChanged)
#>  [1] Person          ObsCount        FirstEAP        SecondEAP      
#>  [5] Change          FirstSD         SecondSD        Comparable     
#>  [9] SecondCategory  FirstCategory   DecisionChanged
#> <0 rows> (or 0-length row.names)
sensitivity$contrasts[, c("Contrast", "FirstLower", "FirstUpper",
                          "SecondLower", "SecondUpper", "DecisionChanged")]
#>   Contrast FirstLower FirstUpper SecondLower SecondUpper DecisionChanged
#> 1     pair -0.1371917   0.386061  -0.1490288   0.4036051           FALSE
```

In `200` simulated four-judge `RSM` calibrations with true
judge-within-person variance `0.31` $`\text{logit}^2`$ (`24,000` new
examinees scored by three judges on four criteria), additive `MML` 95%
intervals covered true ability for `84.4%` of examinees (mean width
`1.30` logits) versus `94.3%` under the one-stage testlet model (mean
width `1.74` logits), while point RMSE stayed nearly identical (`0.460`
vs `0.457`). Across `18,000` new examinees in a three-task,
two-judge-per-task design with both task and judge-within-task variance,
ability coverage rose from `69–70%` (additive `MML`) to `90–91%`
(task-only testlet) and `94–95%` (two-stage testlet). Always track both
total planned examinees and intervals returned when evaluating scoring
models.

## Item response calibration without raters

When each examinee responds once to each test item with no human rater
facet, pass `facets = "Item"`.

### Binary Rasch, polytomous RSM/PCM, and 2PL/GPCM specifications

With binary scores (`0/1`), `model = "RSM"` with `method = "CML"`
estimates item difficulties conditional on examinee total scores:

``` r

set.seed(42)
items <- paste0("I", 1:8)
responses <- expand.grid(Person = 1:400, Item = items, stringsAsFactors = FALSE)
theta <- rnorm(400)
difficulty <- seq(-1.4, 1.4, length.out = 8)
eta <- theta[responses$Person] - difficulty[match(responses$Item, items)]
responses$Score <- rbinom(nrow(responses), 1, plogis(eta))
rasch <- fit_mfrm(responses, "Person", "Item", "Score",
                  model = "RSM", method = "CML", rating_min = 0, rating_max = 1)
rasch$facets[, c("Level", "Estimate", "ModelSE")]
#>   Level     Estimate   ModelSE
#> 1    I1 -1.504868166 0.1211615
#> 2    I2 -0.908276532 0.1083694
#> 3    I3 -0.365557145 0.1028928
#> 4    I4 -0.084839656 0.1021239
#> 5    I5  0.008355469 0.1021647
#> 6    I6  0.645964467 0.1063636
#> 7    I7  0.827896709 0.1088404
#> 8    I8  1.381324854 0.1201001
```

For multi-point items (`0–3`), compare shared thresholds (`RSM`) against
item-specific thresholds (`PCM`), or free item discriminations on a
fixed `N(0, 1)` ability scale to fit `2PL` and `GPCM` models:

``` r

points <- responses
points$Score <- rbinom(nrow(points), 3, plogis(eta))
rsm <- fit_mfrm(points, "Person", "Item", "Score", model = "RSM",
                method = "MML", rating_min = 0, rating_max = 3)
pcm <- fit_mfrm(points, "Person", "Item", "Score", model = "PCM",
                step_facet = "Item", method = "MML", rating_min = 0, rating_max = 3)
rsm$steps[, c("Step", "Estimate")]
#>     Step   Estimate
#> 1 Step_1 -1.1110219
#> 2 Step_2  0.0293147
#> 3 Step_3  1.0817072
subset(pcm$steps, ScaleLevel == "I1", select = c(Step, Estimate))
#>     Step   Estimate
#> 1 Step_1 -1.5121075
#> 2 Step_2  0.3246792
#> 3 Step_3  1.1874283
```

``` r

scale_spec <- list(noncenter_facet = "Item",
                   gpcm_mml_identification = "unconstrained_slopes")
two_pl <- fit_mfrm(responses, "Person", "Item", "Score", model = "GPCM",
                   method = "MML", step_facet = "Item", slope_facet = "Item",
                   population_sd = 1, spec = scale_spec, rating_min = 0, rating_max = 1)
gpcm <- fit_mfrm(points, "Person", "Item", "Score", model = "GPCM",
                 method = "MML", step_facet = "Item", slope_facet = "Item",
                 population_sd = 1, spec = scale_spec, rating_min = 0, rating_max = 3)
two_pl$slopes[, c("Level", "Estimate", "ModelSE")]
#>   Level  Estimate   ModelSE
#> 1    I1 0.9974912 0.2435031
#> 2    I2 0.6905228 0.1847641
#> 3    I3 0.6934955 0.1755316
#> 4    I4 0.7739881 0.1862126
#> 5    I5 1.0679580 0.2316363
#> 6    I6 0.9106547 0.2090032
#> 7    I7 0.9277064 0.2119767
#> 8    I8 1.0923522 0.2546684
predict(gpcm, data.frame(theta = 0, Item = "I1"), type = "probs")
#>                0         1         2         3
#> [1,] 0.006982057 0.1183699 0.3578828 0.5167652
```

### Item-level Fisher information at a cut score

[`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)
evaluates total test information, per-item information share, and
conditional `SE` when omitting each item (`SEWithout`) across
$`\theta`$:

``` r

precision <- compute_information(two_pl, c(-3, 3), 61L, by = "Item")
subset(precision$test_information, Theta == 0)
#>    Theta Information        SE ExpectedScore
#> 31     0    1.339984 0.8638736      3.905823
subset(precision$level_information, Theta == 0,
       select = c(Level, Information, InformationShare, SEWithout))
#>     Level Information InformationShare SEWithout
#> 241    I1   0.1459697       0.10893393 0.9151562
#> 242    I2   0.1007256       0.07516928 0.8982952
#> 243    I3   0.1173469       0.08757335 0.9043806
#> 244    I4   0.1496874       0.11170834 0.9165843
#> 245    I5   0.2849601       0.21265937 0.9735738
#> 246    I6   0.1845653       0.13773696 0.9303156
#> 247    I7   0.1787320       0.13338367 0.9279761
#> 248    I8   0.1779969       0.13283510 0.9276825
plot(precision, type = "level_information")
```

![Item information curves show where each binary item provides the most
precision along the ability
scale.](mfrmr-workflow_files/figure-html/item-precision-1.png)

``` r

plot(precision, type = "ccc")
```

![Category probabilities for the binary items vary with ability. The
threshold and steepness differ across
items.](mfrmr-workflow_files/figure-html/item-curves-1.png)

## Multi-threaded batch estimation and parameter conventions

[`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md)
executes Monte Carlo or bootstrap replications across C++ worker threads
without R-level loop overhead:

``` r

set.seed(42)
rep_scores <- replicate(5L, sample(1:4, nrow(ratings), replace = TRUE))
batch_summary <- mfrm_batch_fit(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  score_matrix = rep_scores,
  method = "CML",
  model = "RSM",
  rating_min = 1,
  rating_max = 4,
  threads = 1L,
  return_fits = FALSE
)
batch_summary
#>   Replicate RetainedRows OmittedRows RepeatedRows Converged Iterations
#> 1         1          768           0            0      TRUE          5
#> 2         2          768           0            0      TRUE          4
#> 3         3          768           0            0      TRUE          4
#> 4         4          768           0            0      TRUE          4
#> 5         5          768           0            0      TRUE          4
#>      LogLik   MaxAbsGrad InferenceReady QuadratureStatus Error
#> 1 -923.7045 8.704149e-14           TRUE      not_checked  <NA>
#> 2 -926.1138 1.021018e-10           TRUE      not_checked  <NA>
#> 3 -924.4776 5.914098e-10           TRUE      not_checked  <NA>
#> 4 -926.0465 3.320494e-10           TRUE      not_checked  <NA>
#> 5 -919.2218 7.477929e-10           TRUE      not_checked  <NA>
```

### Publication tables and ggplot2 figure notes

Format single or multi-model outputs for manuscripts with
[`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md).
Diagnostic figures returned by
[`plot()`](https://rdrr.io/r/graphics/plot.default.html) omit titles and
captions by default so manuscript captions can carry study context;
customize labels via
[`ggplot2::labs()`](https://ggplot2.tidyverse.org/reference/labs.html)
(rename `colour`, `shape`, and `linetype` together on
`category_curves`), inspect `attr(p, "mfrm_notes")`, or pass
`show_notes = TRUE` to render diagnostic footnotes on the figure canvas.
See [Measurement Models, Likelihood Estimators, and Standard
Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.html)
for facet sign conventions (`Sign = -1`), posterior vs plug-in fit mean
squares, and standard error definitions.
