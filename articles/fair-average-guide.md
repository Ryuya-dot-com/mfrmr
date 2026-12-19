# Interpreting Fair Average Scores and Reconciling FACETS Table 7

Logit measures are indispensable for estimation and statistical testing,
but stakeholders, program directors, and scoring committees usually
think on the original rubric scale (for example, `1` to `4` points).
**Fair Average** scores (`FairM`, `FairZ`, and common-plan
`reference_scores`) translate calibrated logit measures back into
expected rubric scores so examinees and raters can be compared without
assignment-luck distortion.

This guide explains how to read `FairM` and `FairZ` accurately, when to
use an explicit `reference_plan`, how every column corresponds to
`FACETS` Table 7, and which pitfalls to avoid when reporting Fair
Averages.

## 1. Why observed averages mislead on incomplete panels

In `example_operational` (`48` examinees, `6` raters, `3` criteria,
`282` ratings), each examinee is scored by only a subset of raters. Fit
a `FACETS`-aligned `RSM` + `JML` model and compare raw observed averages
(`ObsAvg`) against model-adjusted `FairM`:

``` r

library(mfrmr)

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
person_tbl <- fair_op$raw_by_facet$Person
rater_tbl  <- fair_op$raw_by_facet$Rater

head(person_tbl[, c("Level", "ObsCount", "ObsAvg", "FairM", "FairZ", "Measure")], 6)
#>   Level ObsCount   ObsAvg    FairM    FairZ     Measure
#> 1  P001        5 3.000000 2.755956 2.755956  0.44895870
#> 2  P002        6 3.333333 3.072687 3.072687  0.95383034
#> 3  P003        6 2.833333 2.512961 2.512961  0.07566026
#> 4  P004        6 3.000000 2.689148 2.689148  0.34626534
#> 5  P005        6 2.666667 2.345246 2.345246 -0.18663305
#> 6  P006        5 3.400000 3.106048 3.106048  1.01033106
rater_tbl[, c("Level", "ObsCount", "ObsAvg", "FairM", "FairZ", "Measure")]
#>   Level ObsCount   ObsAvg    FairM    FairZ     Measure
#> 1   R01       47 2.765957 2.729126 2.880981 -0.64335855
#> 2   R02       56 2.625000 2.542482 2.696065 -0.35687814
#> 3   R03       50 2.300000 2.088763 2.228928  0.37432032
#> 4   R04       47 2.297872 2.170712 2.314885  0.23506013
#> 5   R05       44 2.159091 2.294416 2.443406  0.03222091
#> 6   R06       38 2.026316 2.097861 2.238502  0.35863532
```

Two patterns jump out immediately:

- **Examinee tie-breaking (`P001` vs. `P004`)**: Both examinees have an
  identical raw average (`ObsAvg = 3.000`), yet `FairM` places `P001`
  (2.756) above `P004` (2.689) after accounting for which raters and
  criteria each examinee faced.
- **Rater ranking reversal (`R05` vs. `R04`, `R06` vs. `R03`)**: By raw
  average alone, `R05` (2.159) looks stricter than `R04` (2.298), and
  `R06` (2.026) looks noticeably stricter than `R03` (2.300). After
  controlling for who each rater scored, `R05` (`FairM` = 2.294) is
  actually **more lenient** than `R04` (2.171), while `R06` (2.098) and
  `R03` (2.089) are virtually tied.

Visualize how `FairM` adjusts `ObsAvg` across all `48` examinees and `6`
raters:

``` r

scatter_df <- rbind(
  data.frame(
    Facet = "Examinees (higher FairM = higher ability)",
    Level = person_tbl$Level,
    ObsAvg = person_tbl$ObsAvg,
    FairM = person_tbl$FairM,
    Direction = ifelse(person_tbl$FairM >= person_tbl$ObsAvg, "Adjusted up", "Adjusted down")
  ),
  data.frame(
    Facet = "Raters (lower FairM = stricter scoring)",
    Level = rater_tbl$Level,
    ObsAvg = rater_tbl$ObsAvg,
    FairM = rater_tbl$FairM,
    Direction = ifelse(rater_tbl$FairM >= rater_tbl$ObsAvg, "Adjusted up", "Adjusted down")
  )
)

ggplot2::ggplot(
  scatter_df,
  ggplot2::aes(x = ObsAvg, y = FairM, colour = Direction, shape = Direction)
) +
  ggplot2::geom_abline(slope = 1, intercept = 0, linetype = "dashed", colour = "#64748b") +
  ggplot2::geom_point(size = 2.4, alpha = 0.9) +
  ggplot2::facet_wrap(~ Facet) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.75) +
  ggplot2::scale_shape_manual(values = c(16, 17)) +
  ggplot2::coord_equal(xlim = c(1.2, 3.8), ylim = c(1.2, 3.8)) +
  ggplot2::labs(
    x = "Observed raw average (ObsAvg)",
    y = "Model-adjusted Fair Average (FairM)",
    colour = NULL,
    shape = NULL
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(
    legend.position = "bottom",
    strip.background = ggplot2::element_rect(fill = "#f8fafc", colour = "#cbd5e1")
  )
```

![Two-panel scatter plot comparing observed average score on the
horizontal axis against FairM on the vertical axis for 48 examinees and
6 raters. Points above the diagonal were adjusted upward after
accounting for stricter assigned raters or weaker assigned examinees;
points below were adjusted
downward.](fair-average-guide_files/figure-html/obs-vs-fair-plot-1.png)

### Reading direction: Examinee `FairM` vs. Rater `FairM`

- **For an examinee**, higher `FairM` means **stronger performance**
  (expected rubric score if rated by an average rater on an average
  criterion). `FairM > ObsAvg` means the examinee faced
  stricter-than-average raters or harder-than-average criteria.
- **For a rater**, **lower `FairM` means stricter scoring** (expected
  rubric score that this rater would award to an average examinee on an
  average criterion).

## 2. Why Fair Average is nonlinear (logit-to-score compression)

`FairM` is **not** a constant additive correction to raw scores. Because
the rating scale is bounded between `rating_min` (`1`) and `rating_max`
(`4`), the mapping from latent ability $`\theta`$ to expected score
follows an S-shaped test characteristic curve. The same logit gap
between the most lenient rater (`R01`) and the strictest rater (`R03`)
produces a much larger score difference in the middle of the ability
distribution than near the floor or ceiling:

``` r

theta_grid <- seq(-3.5, 3.5, by = 0.1)
mean_crit_ref <- mean(subset(fit_op$facets, Facet == "Criterion")$Estimate)

# Average expected score across criteria for lenient R01, strict R03, and zero-origin FairM
curve_for_rater <- function(rater_level, label) {
  nd <- expand.grid(
    theta = theta_grid,
    Rater = rater_level,
    Criterion = unique(op$Criterion),
    stringsAsFactors = FALSE
  )
  nd$Expected <- predict(fit_op, newdata = nd, type = "response")
  agg <- aggregate(Expected ~ theta, nd, mean)
  agg$Profile <- label
  agg
}

# Average across all six raters and three criteria represents the mean reference curve
nd_all <- expand.grid(
  theta = theta_grid,
  Rater = unique(op$Rater),
  Criterion = unique(op$Criterion),
  stringsAsFactors = FALSE
)
nd_all$Expected <- predict(fit_op, newdata = nd_all, type = "response")
mean_curve <- aggregate(Expected ~ theta, nd_all, mean)
mean_curve$Profile <- "Panel average (FairM reference)"

curve_df <- rbind(
  curve_for_rater("R01", "Lenient rater (R01)"),
  mean_curve,
  curve_for_rater("R03", "Strict rater (R03)")
)
curve_df$Profile <- factor(
  curve_df$Profile,
  levels = c("Lenient rater (R01)", "Panel average (FairM reference)", "Strict rater (R03)")
)

ggplot2::ggplot(
  curve_df,
  ggplot2::aes(x = theta, y = Expected, colour = Profile, linetype = Profile)
) +
  ggplot2::geom_line(linewidth = 0.9) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.80) +
  ggplot2::scale_linetype_manual(values = c("dashed", "solid", "dotdash")) +
  ggplot2::labs(
    x = "Examinee ability (logits)",
    y = "Model-expected rubric score (1-4 scale)",
    colour = NULL,
    linetype = NULL
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Expected score curves across person ability from minus 3.5 to plus 3.5
logits for the most lenient rater R01, the average rater reference
(FairM), and the strictest rater R03. Vertical separation is largest
near the middle of the scale and compresses near scores 1 and
4.](fair-average-guide_files/figure-html/nonlinear-fair-curve-1.png)

## 3. `Fair(M)` vs. `Fair(Z)` and invariance to origin shifts (`umean` / `uscale`)

Both `FairM` and `FairZ` appear in `FACETS` Table 7 and
[`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md):

- **`FairM` (mean reference)**: Holds every other facet at its
  **observed finite-element mean** in the calibration.
- **`FairZ` (zero reference)**: Holds every other facet at **exact `0`
  logits**.

When all non-person facets are centered at zero, examinee `FairM` and
`FairZ` are identical—but notice that **rater `FairM` and `FairZ`
already differ** above (`R01`: `2.729` vs. `2.881`) because the cohort’s
mean examinee ability is not zero!

Now watch what happens when a non-zero external anchor shifts the
`Criterion` mean away from zero (for example, anchoring
`Content = +0.60`, which moves the `Criterion` mean to `+1.003` logits):

``` r

anc <- data.frame(Facet = "Criterion", Level = "Content", Anchor = 0.60)
fit_anc <- fit_mfrm(
  op, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "JML", anchors = anc
)

fair_anc <- fair_average_table(fit_anc, facets = "Person")
head(fair_anc$raw_by_facet$Person[, c("Level", "ObsAvg", "FairM", "FairZ", "Measure")], 5)
#>   Level   ObsAvg    FairM    FairZ   Measure
#> 1  P001 3.000000 2.755956 3.344517 1.4514903
#> 2  P002 3.333333 3.072687 3.561013 1.9563619
#> 3  P003 2.833333 2.512961 3.145359 1.0781919
#> 4  P004 3.000000 2.689148 3.292838 1.3487969
#> 5  P005 2.666667 2.345246 2.989093 0.8158985
```

`FairM` stays **completely invariant** (`P001` remains 2.756), whereas
`FairZ` jumps to 3.345 because `0` logits is no longer the criterion
average. For this reason, report **`FairM`** (or an explicit
`reference_plan`) rather than `FairZ` whenever anchors or non-centered
facets are present.

Similarly, applying `FACETS`-style linear measure rescaling via `umean`
and `uscale` shifts `Measure` and `SE` while leaving `FairM` untouched:

``` r

fair_scaled <- fair_average_table(fit_op, facets = "Rater", umean = 50, uscale = 10)
fair_scaled$raw_by_facet$Rater[, c("Level", "Measure", "SE", "FairM")]
#>   Level  Measure       SE    FairM
#> 1   R01 43.56641 1.945869 2.729126
#> 2   R02 46.43122 1.797840 2.542482
#> 3   R03 53.74320 1.954466 2.088763
#> 4   R04 52.35060 2.034984 2.170712
#> 5   R05 50.32221 2.226887 2.294416
#> 6   R06 53.58635 2.423906 2.097861
```

## 4. Putting every examinee on an identical `reference_plan`

Observed-design `FairM` evaluates each examinee at facet means using
that examinee’s own step-group mix (and, under `GMFRM`, an
observation-weighted geometric reference slope). When rubric criteria
carry explicit policy weights—or when comparing `RSM`, `PCM`, and
`GMFRM` scores on the exact same yardstick—supply an explicit
**`reference_plan`** and request conditional intervals with
`fair_se = TRUE`:

``` r

plan <- data.frame(
  Rater     = c("R01", "R04", "R01", "R04"),
  Criterion = c("Content", "Content", "Language", "Language"),
  Weight    = c(0.30, 0.30, 0.20, 0.20)
)

fair_plan <- fair_average_table(fit_op, reference_plan = plan, fair_se = TRUE)
head(fair_plan$reference_scores[, c("Person", "Estimate", "Lower", "Upper", "Status", "Uncertainty")], 6)
#>   Person Estimate    Lower    Upper               Status
#> 1   P001 2.984422 2.295067 3.531913 jml_plug_in_estimate
#> 2   P002 3.260353 2.592893 3.697368 jml_plug_in_estimate
#> 3   P003 2.759395 2.143564 3.324536 jml_plug_in_estimate
#> 4   P004 2.923802 2.289068 3.455342 jml_plug_in_estimate
#> 5   P005 2.596481 2.001904 3.188114 jml_plug_in_estimate
#> 6   P006 3.288437 2.533506 3.747819 jml_plug_in_estimate
#>                           Uncertainty
#> 1 conditional_normal_ability_interval
#> 2 conditional_normal_ability_interval
#> 3 conditional_normal_ability_interval
#> 4 conditional_normal_ability_interval
#> 5 conditional_normal_ability_interval
#> 6 conditional_normal_ability_interval
```

Every examinee’s `Estimate` is now the exact weighted expected score on
the same four-cell panel (`60% Content`, `40% Language`, balanced across
`R01` and `R04`), with pointwise 95% conditional intervals (`Lower`,
`Upper`) transformed from the examinee’s ability interval while holding
calibration parameters and plan weights fixed.

## 5. Reconciling column by column with `FACETS` Table 7

Use `mfrmr_output_guide(7)` offline at any time to map `FACETS` Table 7
columns to `mfrmr` fields:

``` r

mfrmr_output_guide(7)[, c("Term", "Output", "Column", "Reading")]
#>               Term     Output     Column
#> 1          Measure fit$facets   Estimate
#> 2       Model S.E. fit$facets    ModelSE
#> 3        Real S.E. fit$facets     RealSE
#> 4  Fair(M) Average fit$facets      FairM
#> 5  Fair(Z) Average fit$facets      FairZ
#> 6       Infit MnSq fit$facets  InfitMnSq
#> 7      Outfit MnSq fit$facets OutfitMnSq
#> 8       Infit Zstd fit$facets  InfitZSTD
#> 9      Outfit Zstd fit$facets OutfitZSTD
#> 10   Estim. Discrm       <NA>       <NA>
#>                                                                                                                                                                                                                                           Reading
#> 1                                                                                                       Element location in logits. A larger value means greater severity for a negatively oriented rater facet. Check Sign and the scale origin.
#> 2                                                                                                             Model-based uncertainty of the facet location, in logits. The workbook leaves the estimated SE blank for locations fixed by design.
#> 3                                                                                                                                               Location SE inflated for excess misfit. A person-clustered sandwich SE is a separate calculation.
#> 4                                                                                                                   Expected rubric score using mean reference locations for the other facets. Match the reference population and step-group mix.
#> 5                                                                                                                              Expected rubric score using zero reference locations for the other facets. Anchors can separate this from Fair(M).
#> 6  Weights residuals by model information. Values above one indicate more variation than predicted. Match the set of active ratings. Use summary() on the result of diagnose_mfrm() to check each mean square and ZSTD before and after rounding.
#> 7                                                                                                                          Averages squared standardized residuals. An unexpected rating far from the element's location can have a large effect.
#> 8                                                                                                                                                        Standardized Infit. Compare the transformation and person-scoring basis across programs.
#> 9                                                                                                                                                                            Standardized Outfit. Use OutfitMnSq to judge the size of the misfit.
#> 10                                                                                  FACETS estimates this diagnostic after calibration. GMFRM slopes in mfrmr are jointly fitted model parameters. There is no direct column for this diagnostic.
```

### Column-by-column correspondence

| `FACETS` Table 7 column | `mfrmr` location | Notes for exact numerical alignment |
|----|----|----|
| `Obs Average` | `fair_average_table(fit)$raw_by_facet[[...]]$ObsAvg` | Weighted raw average over retained diagnostic rows |
| `Fair(M) Average` | `fit$facets$FairM`, `fit$person$FairM`, `tidy(wf, ...)$fair_m` | Matches two-decimal `FACETS` Table 7 `Fair(M)` when model, sign, origin, and rows match |
| `Fair(Z) Average` | `fit$facets$FairZ`, `fit$person$FairZ` | Evaluates expectations at exact `0` logits for other facets |
| `Measure` | `fit$facets$Estimate`, `fit$person$Estimate` | Apply `umean` and `uscale` in [`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md) if `FACETS` uses non-default `Umean`/`Uscale` |
| `Model S.E.` | `fit$facets$ModelSE`, `fit$person$ModelSE` | Inverse-information SE under conditional independence |
| `Real S.E.` | `fit$facets$RealSE`, `fit$person$RealSE` | `ModelSE * sqrt(max(1, InfitMnSq))` (always plug-in `InfitMnSq`) |
| `Infit MnSq` / `Zstd` | `fit$facets$InfitMnSq` / `InfitZSTD` | Set `fit_method = "plugin"` in [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md) when comparing against `FACETS` |
| `Outfit MnSq` / `Zstd` | `fit$facets$OutfitMnSq` / `OutfitZSTD` | Unrounded values govern `mfrmr` screening flags |
| `Estim. Discrm` | *Not reported (`NA`)* | `FACETS` prints a post-hoc residual approximation; in `mfrmr`, estimate discrimination explicitly with `model = "GPCM"` ([GMFRM in Practice](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.md)) |

### Five-item checklist for matching `FACETS` Table 7 numerically

If your `mfrmr` numbers differ slightly from a `FACETS` Table 7
printout, verify these five settings first:

1.  **Estimator**: Use `method = "JML"` (not the `MML` default).
2.  **Orientation and origin**: Confirm facet signs (`Sign = -1` by
    default; `spec = list(positive_facets = ...)` if a facet is positive
    in `FACETS`), non-centered facet (`noncenter_facet`), anchors, and
    any `umean` / `uscale`.
3.  **Retained rows and extremes**: Confirm identical missing-code
    handling, observation weights, and extreme-score policy
    (`xtreme = 0.3` matches `FACETS`’s default extreme adjustment).
    Check
    `fit_op$summary[c("N", "CalibrationRows", "FitDiagnosticRows")]`.
4.  **Declared category bounds**: Supply `rating_min` and `rating_max`
    explicitly if any permitted rubric score never occurred in the data.
5.  **Fit-statistic basis and Wilson–Hilferty correction**: Use plug-in
    fit (`fit_method = "plugin"`) and match
    `control = list(whexact = ...)` when comparing `ZSTD`.

Use
[`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
with a fitted calibration to write an Excel workbook. Table 7 contains
measures, Table 13 contains local bias estimates, and Table 14 contains
pairwise contrasts. Inspect unexpected responses separately with
`diagnose_mfrm(fit_op)$unexpected`.

``` r

if (requireNamespace("openxlsx", quietly = TRUE)) {
  workbook <- export_facets_tables(fit_op, file = tempfile(fileext = ".xlsx"))
  openxlsx::getSheetNames(workbook)
}
#> [1] "Table 7 - Measures"       "Table 13 - Local bias"   
#> [3] "Table 14 - Pairwise bias"
```

## 6. Common interpretation pitfalls and example report

- **Conditional intervals exclude calibration uncertainty**:
  `fair_se = TRUE` intervals hold rater, criterion, step, and anchor
  values fixed; they measure examinee-score uncertainty on the stated
  plan, not total multi-stage calibration uncertainty.
- **Plug-in `FairM` vs. testlet-marginalized fair scores**: Under
  `MML (EAP)`, `FairM` plugs each examinee’s `EAP` into the
  expected-score curve (it is not the posterior mean of the transformed
  score). Under
  [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md),
  `predict(fit_t, type = "fair_score")` additionally marginalizes over
  new random block effects.
- **Test rater differences on logits, not `FairM`**: Because `FairM` is
  nonlinear and bounded, test whether two raters differ beyond a
  practical tolerance on the logit scale with
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md),
  then use `FairM` to communicate the practical magnitude in rubric
  points.
- **Check `cut_scores` units across functions**:
  `mfrm_analysis(..., cut_scores = c(2.5, 3.0))` expects cutoffs on the
  **`Fair(M)` rubric scale**, whereas
  `classification_table(..., cut_scores = 0)` expects true ability
  cutoffs in **logits**.

> **Example report.** Because examinees in the operational panel were
> rated by different subsets of six raters (mean 5.9 ratings per
> examinee), we reported `Fair(M)` expected scores alongside raw
> averages from a `FACETS`-aligned `RSM` + `JML` calibration
> (`Sign = -1` for raters and criteria). Although `P001` and `P004`
> shared an observed mean of `3.00` on the 1–4 scale, their rater- and
> criterion-adjusted `Fair(M)` scores separated (2.76 vs. 2.69). Across
> raters, `Fair(M)` ranged from 2.09 (`R03`, strictest) to 2.73 (`R01`,
> most lenient), reversing the raw-average ordering of `R04` and `R05`.

## Where to go next

- **[Rater Diagnostics, FACETS Alignment, and
  Subscores](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md)**:
  Full walkthrough of `FACETS` Tables 4, 6, 7, 13, and 14, local bias,
  and CSV reporting.
- **[Choosing an
  Estimator](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)**:
  Visual comparison of `JML`, `MML`, `CML`, and `JML_jeffreys`.
- **[Models, Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)**:
  Exact expected-score equations and standard-error definitions.
