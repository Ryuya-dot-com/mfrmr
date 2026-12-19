# Cut-Score Accuracy, Second-Scoring Plans, and Sensitivity

High-stakes performance assessments often turn continuous latent
estimates into discrete pass/fail or placement decisions. Before
committing staffing to double scoring, program directors need concrete
answers to four operational questions:

1.  **Baseline decision quality**: Under our current rating plan, what
    are the classification accuracy, consistency, false-pass
    (overclassification), and false-fail (underclassification) rates?
2.  **Targeted second scoring**: If we add a second rater only for
    borderline essays, which initial raw sums actually benefit?
3.  **Robustness to operational drift and dependence**: How much of the
    projected error reduction disappears if the second rater is stricter
    (`severity_shift`) or shares an essay-level impression
    (`shared_fraction`)?
4.  **Combined planning and audit**: How do latent-scale cut-score
    precision (`Information`, `LatentSE`) and observed-score D-study
    coefficients (`G`, `Phi`) compare side by side, and do any
    individual pass/fail decisions hinge on a single rater?

> **Units check across functions:**
> `classification_table(..., cut_scores = 0)` specifies true ability
> cutoffs in **logits**, whereas
> `mfrm_analysis(..., cut_scores = c(2.5, 3.0))` specifies cutoffs on
> the **`Fair(M)` rubric scale**.

## 1. Baseline classification accuracy and consistency (`classification_table()`)

Calibrate `example_core` with `MML` so the fitted cohort ability
distribution (`theta_weights = "fitted"`) can weight conditional
classification probabilities across the examinee population. Compare a
one-rater plan (`R01` across all four criteria, 4 ratings per examinee)
against a logit cutoff of `cut_scores = 0`:

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_core")
fit_mml <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "MML"
)

plan_one_rater <- unique(ratings[ratings$Rater == "R01", c("Rater", "Criterion")])
add_second_rater <- unique(ratings[ratings$Rater == "R04", c("Rater", "Criterion")])
plan_two_raters <- rbind(plan_one_rater, add_second_rater)

cls_base <- classification_table(
  fit_mml,
  rating_plan = plan_one_rater,
  cut_scores = 0,
  theta_weights = "fitted"
)
#> Lee uses equally spaced sum cuts (6) independent of the logit values. Supply score_cuts to set the decision rule.
cls_base$cuts[, c("Cut", "TrueCut", "ScoreCut", "ExpectedSumAtTrueCut", "SEMAtTrueCut")]
#>    Cut TrueCut ScoreCut ExpectedSumAtTrueCut SEMAtTrueCut
#> 1 Cut1       0        6             6.542948    0.6048162
cls_base$marginal
#>          Method  Accuracy Consistency Overclassification Underclassification
#> 1       lee_sum 0.7976333   0.7718881         0.16628143          0.03608530
#> 2 rudner_normal 0.8135983   0.7407944         0.09083271          0.09556901
#>      Status SourceStatus
#> 1 available        ready
#> 2 available        ready
```

[`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
reports two complementary methods side by side:

- **Lee’s exact summed-score convolution (`lee_sum`)**: Computes exact
  probabilities over attainable integer summed scores (zero-based from
  `rating_min`). Inspect `ScoreCut` versus `ExpectedSumAtTrueCut` in
  `cls_base$cuts` and supply `score_cuts` explicitly whenever your
  operational policy uses a specific integer pass threshold.
- **Rudner’s normal approximation (`rudner_normal`)**: Evaluates
  classification around `operational_cuts` on the latent logit scale
  using conditional ability SEM.

## 2. Forecasting error reduction from targeted second scoring (`additional_plan`)

Instead of double-scoring every examinee, supply `additional_plan` to
evaluate adding `R04`’s four criterion marks to `R01`’s initial four
marks. When both `score_cuts` and `combined_score_cuts` are omitted,
paired decisions use `WLE` at each attainable total against
`operational_cuts`:

``` r

cls_paired <- classification_table(
  fit_mml,
  rating_plan = plan_one_rater,
  additional_plan = add_second_rater,
  cut_scores = 0,
  theta_weights = "fitted"
)
cls_paired$additional$marginal
#>   ErrorBefore ErrorAfter  Corrected  Worsened         Up       Down   Changed
#> 1   0.1757617  0.1321794 0.08085396 0.0372716 0.06358341 0.05454215 0.1181256
#>   ErrorReduction    Status SourceStatus OverBefore UnderBefore OverAfter
#> 1     0.04358236 available        ready 0.09110076  0.08466097 0.0738302
#>   UnderAfter
#> 1 0.05834917
by_score <- cls_paired$additional$by_score
by_score[, c("RawSum", "WLE", "Probability", "Changed", "Corrected", "Worsened", "ErrorReduction")]
#>    RawSum        WLE Probability      Changed    Corrected     Worsened
#> 1       4 -3.5512095  0.01007379 3.766141e-08 2.044798e-08 1.721343e-08
#> 2       5 -2.3530453  0.02839429 4.674675e-06 2.575621e-06 2.099054e-06
#> 3       6 -1.7329741  0.05085110 1.840496e-04 1.034346e-04 8.061496e-05
#> 4       7 -1.2759411  0.07401256 3.162763e-03 1.826291e-03 1.336472e-03
#> 5       8 -0.8905260  0.09527004 2.739147e-02 1.642239e-02 1.096908e-02
#> 6       9 -0.5391648  0.11249143 1.308836e-01 8.269180e-02 4.819179e-02
#> 7      10 -0.2005660  0.12375635 3.717543e-01 2.524641e-01 1.192903e-01
#> 8      11  0.1411486  0.12728293 3.184311e-01 2.291118e-01 8.931929e-02
#> 9      12  0.5016955  0.12158718 9.953259e-02 6.747621e-02 3.205638e-02
#> 10     13  0.9018753  0.10591788 1.697869e-02 1.101547e-02 5.963215e-03
#> 11     14  1.3784421  0.08098520 1.349198e-03 8.475163e-04 5.016820e-04
#> 12     15  2.0217609  0.04993582 3.615955e-05 2.217379e-05 1.398575e-05
#> 13     16  3.2457506  0.01944143 0.000000e+00 0.000000e+00 0.000000e+00
#>    ErrorReduction
#> 1    3.234550e-09
#> 2    4.765675e-07
#> 3    2.281967e-05
#> 4    4.898195e-04
#> 5    5.453302e-03
#> 6    3.450001e-02
#> 7    1.331738e-01
#> 8    1.397926e-01
#> 9    3.541984e-02
#> 10   5.052258e-03
#> 11   3.458343e-04
#> 12   8.188039e-06
#> 13   0.000000e+00
```

Across the whole cohort, adding `R04` lowers total classification error
from 17.6% to 13.2% (a net `ErrorReduction` of 4.4 percentage points:
8.1% corrected minus 3.7% worsened).

Plotting `Corrected`, `Worsened`, and net `ErrorReduction` by initial
`RawSum` shows **where** double scoring pays off:

``` r

plot_score <- rbind(
  data.frame(RawSum = by_score$RawSum, Metric = "Corrected", Value = 100 * by_score$Corrected),
  data.frame(RawSum = by_score$RawSum, Metric = "Worsened", Value = 100 * by_score$Worsened),
  data.frame(RawSum = by_score$RawSum, Metric = "Net error reduction", Value = 100 * by_score$ErrorReduction)
)
plot_score$Metric <- factor(
  plot_score$Metric,
  levels = c("Corrected", "Worsened", "Net error reduction")
)

ggplot2::ggplot(
  plot_score,
  ggplot2::aes(x = RawSum, y = Value, colour = Metric, shape = Metric, linetype = Metric)
) +
  ggplot2::geom_hline(yintercept = 0, linetype = "dashed", colour = "#64748b") +
  ggplot2::geom_line(linewidth = 0.85) +
  ggplot2::geom_point(size = 2.3) +
  ggplot2::scale_x_continuous(breaks = by_score$RawSum) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.80) +
  ggplot2::scale_shape_manual(values = c(16, 17, 15)) +
  ggplot2::scale_linetype_manual(values = c("solid", "dashed", "dotdash")) +
  ggplot2::labs(
    x = "Initial raw total across 4 criteria (R01; range 4-16)",
    y = "Conditional probability (%)",
    colour = NULL,
    shape = NULL,
    linetype = NULL
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Bar and point chart of classification probabilities by initial
four-criterion raw sum from 4 to 16 when adding rater R04 to rater R01.
Corrected and net error-reduction gains concentrate tightly at
borderline raw sums 9, 10, 11, and 12 while remaining near zero in the
tails.](cut-scores-and-rescoring_files/figure-html/by-score-plot-1.png)

Almost all net benefit occurs in the narrow borderline band (`RawSum`
`9`–`12`, peaking at `RawSum` = 11 with 14.0 percentage points of error
reduction). Examinees in the upper or lower tails gain virtually nothing
from a second rater.

## 3. Stress-testing forecasts: dependence and severity shift

The baseline forecast assumes conditional independence between the two
rating blocks and zero operational drift from the pilot. Use
`shared_fraction` (positive shared-quantile coupling between the initial
and additional totals) and `severity_shift` (logit harshness shift on
one or both blocks) to test how fragile those projected gains are:

``` r

run_scenario <- function(label, sf = 0, shift = 0) {
  out <- classification_table(
    fit_mml,
    rating_plan = plan_one_rater,
    additional_plan = add_second_rater,
    cut_scores = 0,
    theta_weights = "fitted",
    shared_fraction = sf,
    severity_shift = shift
  )$additional$marginal
  cbind(Scenario = label, out[, c("ErrorBefore", "ErrorAfter", "ErrorReduction", "OverAfter", "UnderAfter")])
}

scenarios <- rbind(
  run_scenario("Baseline (independent, no shift)", sf = 0, shift = 0),
  run_scenario("Shared impression (shared_fraction = 0.30)", sf = 0.30, shift = 0),
  run_scenario("Stricter 2nd rater (additional = +0.40 logit)", sf = 0, shift = c(additional = 0.40)),
  run_scenario("Combined (shared = 0.30, additional = +0.40)", sf = 0.30, shift = c(additional = 0.40))
)
knitr::kable(scenarios, digits = 3, row.names = FALSE)
```

| Scenario | ErrorBefore | ErrorAfter | ErrorReduction | OverAfter | UnderAfter |
|:---|---:|---:|---:|---:|---:|
| Baseline (independent, no shift) | 0.176 | 0.132 | 0.044 | 0.074 | 0.058 |
| Shared impression (shared_fraction = 0.30) | 0.176 | 0.145 | 0.031 | 0.079 | 0.066 |
| Stricter 2nd rater (additional = +0.40 logit) | 0.176 | 0.141 | 0.035 | 0.041 | 0.100 |
| Combined (shared = 0.30, additional = +0.40) | 0.176 | 0.154 | 0.022 | 0.048 | 0.105 |

Notice how `severity_shift = c(additional = 0.40)` shifts errors away
from false passes (`OverAfter`) toward false fails (`UnderAfter`) while
cutting the net `ErrorReduction` roughly in half under the combined
stress test. When pilot calibration uncertainty itself is a concern, set
`calibration_reps` (for example `100L` or more) and `calibration_seed`
to inspect exploratory bootstrap percentiles around the expected change
in error rate.

## 4. Pairing latent cut-score precision with D-study reliability (`mfrm_plan_comparison()`)

[`mfrm_plan_comparison()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)
puts **known-panel latent precision** (`Information`, `LatentSE`,
`ExpectedAverageSE` at each candidate cutoff) right beside
**observed-score D-study projections** (`G`, `Phi`, `AbsSEM`) on the
same table:

``` r

plan_cmp <- mfrm_plan_comparison(
  fit_mml,
  plans = list(
    OneRater_4Crit  = plan_one_rater,
    TwoRaters_4Crit = plan_two_raters
  ),
  cut = c(-0.5, 0.0, 0.5)
)
plan_cmp$comparison[, c("Plan", "CutLogit", "TotalRatingsPerPerson", "LatentSE", "ExpectedAverageSE", "G", "Phi")]
#>              Plan CutLogit TotalRatingsPerPerson  LatentSE ExpectedAverageSE
#> 1  OneRater_4Crit     -0.5                     4 0.6050581         0.4131835
#> 2  OneRater_4Crit      0.0                     4 0.6048162         0.4133487
#> 3  OneRater_4Crit      0.5                     4 0.6338246         0.3944309
#> 4 TwoRaters_4Crit     -0.5                     8 0.4383797         0.2851409
#> 5 TwoRaters_4Crit      0.0                     8 0.4276969         0.2922631
#> 6 TwoRaters_4Crit      0.5                     8 0.4376258         0.2856321
#>           G       Phi
#> 1 0.6740774 0.6319370
#> 2 0.6740774 0.6319370
#> 3 0.6740774 0.6319370
#> 4 0.8042792 0.7684059
#> 5 0.8042792 0.7684059
#> 6 0.8042792 0.7684059
```

Moving from one rater to two raters cuts `LatentSE` at $`\theta = 0`$
from 0.605 to 0.428 logits while raising observed-score $`\Phi`$ from
0.632 to 0.768.

## 5. Auditing live examinee cutoffs and single-rater influence

On operational scores, inspect both how sensitive pass rates are to the
choice of `Fair(M)` cutoff (`plot(wf, type = "cut_sensitivity")`) and
whether omitting any single rater flips individual classifications under
a frozen calibration
([`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md) +
`score_mfrm_bundle(..., leave_one_out = "Rater")`):

``` r

wf_op <- mfrm_analysis(
  ratings, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "JML", cut_scores = c(2.5, 3.0)
)
plot(wf_op, type = "cut_sensitivity", palette = "viridis")
```

![Cut-score sensitivity curves across candidate Fair(M) cutoffs showing
pass rates and borderline examinee counts under ModelSE versus
RealSE.](cut-scores-and-rescoring_files/figure-html/cut-and-loo-audit-1.png)

``` r


bundle <- mfrm_calibration_bundle(fit_mml, version = "pilot-v1")
loo_check <- score_mfrm_bundle(bundle, ratings, leave_one_out = "Rater", cut_scores = 0)
loo_check$influence_summary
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
```

> **Example report.** Using a calibrated `MML` Rating Scale Model and
> the fitted cohort ability distribution, a single-rater four-criterion
> plan (`R01`) yielded a projected classification error rate of 17.6% at
> a `0`-logit cut score. Adding a second rater (`R04`) lowered total
> error to 13.2% (net reduction 4.4 percentage points), with gains
> concentrated among examinees whose initial four-criterion sum fell
> between `9` and `12`. Under a sensitivity scenario combining
> `shared_fraction = 0.30` and a `+0.40`-logit harshness shift on the
> additional ratings, projected error reduction narrowed to 2.2
> percentage points.

## Where to go next

- **[Generalizability and Decision
  Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md)**:
  Full variance-component decomposition, fixed rubric weights, and
  nested D-study allocations.
- **[When Ratings on the Same Essay Move
  Together](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.md)**:
  Trace how accounting for within-essay rater halo shifts individual
  cut-score classifications.
- **[Fair Average Scores & FACETS Table
  7](https://ryuya-dot-com.github.io/mfrmr/articles/fair-average-guide.md)**:
  Translate logit cutoffs onto common weighted `reference_plan` rubric
  scales.
