# Anchoring, Wave Linking, and Rater Drift in Practice

When a performance assessment runs across multiple sessions, semesters,
or cohorts, separate free calibrations cannot be compared directly
because each calibration centers its own facets at zero. **Anchoring**
fixes selected baseline locations (raters, criteria, tasks, or benchmark
scripts) so new cohorts and new raters are calibrated on the baseline
logit scale.

Anchoring only works when the anchored elements themselves have not
drifted. Fixing a rater whose severity shifted silently absorbs that
drift into examinee scores and other facets. This guide walks through
the full operational workflow:

1.  **Screen** candidate anchors for wave-to-wave drift before fixing
    them
    ([`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)).
2.  **Link** the new wave using only stable anchors
    ([`make_anchor_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md),
    `fit_mfrm(..., anchors = ...)`, and
    [`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md)).
3.  **Audit** benchmark-script (`Facet = "Person"`) anchors and their
    influence on rater contrasts
    ([`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)).
4.  **Model** ordered multi-wave rater drift directly
    ([`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)).

## 1. Screen candidate anchors before fixing them (`detect_anchor_drift()`)

Split `example_core` into two cohorts (`Wave1` = Group A, `Wave2` =
Group B) and introduce a realistic operational failure: in Wave 2, rater
`R04` becomes noticeably stricter (scoring one point lower where
possible), while `R01`, `R02`, `R03`, and the four criteria remain
unchanged.

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_core")
wave1 <- subset(ratings, Group == "A")
wave2 <- subset(ratings, Group == "B")

# Simulate rater R04 becoming stricter in Wave 2
is_r04 <- wave2$Rater == "R04"
wave2$Score[is_r04] <- pmax(1L, wave2$Score[is_r04] - 1L)

fit_w1 <- fit_mfrm(
  wave1, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "JML", rating_min = 1, rating_max = 4
)
fit_w2 <- fit_mfrm(
  wave2, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "JML", rating_min = 1, rating_max = 4
)
```

Compare Wave 2 against Wave 1 using
[`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)
under two alignment rules: `alignment = "mean"` (default) versus
`alignment = "median"` (robust to a single drifting element):

``` r

drift_mean <- detect_anchor_drift(
  list(Wave1 = fit_w1, Wave2 = fit_w2),
  facets = "Rater",
  alignment = "mean"
)
drift_median <- detect_anchor_drift(
  list(Wave1 = fit_w1, Wave2 = fit_w2),
  facets = "Rater",
  alignment = "median"
)

drift_mean$table[, c("Level", "EstRef", "EstWaveAligned", "Drift", "SE", "pValue", "Flagged")]
#>     Level     EstRef EstWaveAligned      Drift        SE       pValue Flagged
#> R01   R01 -0.1381592     -0.6714004 -0.5332412 0.1792417 2.930040e-03    TRUE
#> R02   R02 -0.2393334     -0.8408713 -0.6015380 0.1833167 1.032878e-03    TRUE
#> R03   R03  0.1004671     -0.1224696 -0.2229367 0.1743142 2.009195e-01   FALSE
#> R04   R04  0.2770255      1.6347414  1.3577159 0.2216913 9.105204e-10    TRUE
drift_median$table[, c("Level", "EstRef", "EstWaveAligned", "Drift", "SE", "pValue", "Flagged")]
#>   Level     EstRef EstWaveAligned      Drift        SE      pValue Flagged
#> 1   R01 -0.1381592     -0.2933115 -0.1551523 0.1769137 0.321210642   FALSE
#> 2   R02 -0.2393334     -0.4627824 -0.2234490 0.1878475 0.207468880   FALSE
#> 3   R03  0.1004671      0.2556194  0.1551523 0.1746336 0.319746156   FALSE
#> 4   R04  0.2770255      2.0128303  1.7358049 0.2392734 0.000244081    TRUE
```

``` r

plot_df <- rbind(
  transform(drift_mean$table, Alignment = "Mean alignment"),
  transform(drift_median$table, Alignment = "Median alignment")
)
plot_df$Lower <- plot_df$Drift - 1.96 * plot_df$SE
plot_df$Upper <- plot_df$Drift + 1.96 * plot_df$SE

ggplot2::ggplot(
  plot_df,
  ggplot2::aes(x = Drift, y = Level, colour = Alignment, shape = Alignment)
) +
  ggplot2::geom_vline(xintercept = 0, linetype = "dashed", colour = "#64748b") +
  ggplot2::geom_vline(xintercept = c(-0.5, 0.5), linetype = "dotted", colour = "#94a3b8") +
  ggplot2::geom_errorbar(
    ggplot2::aes(xmin = Lower, xmax = Upper),
    orientation = "y", width = 0.18,
    position = ggplot2::position_dodge(width = 0.45)
  ) +
  ggplot2::geom_point(size = 2.6, position = ggplot2::position_dodge(width = 0.45)) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.75) +
  ggplot2::labs(
    x = "Aligned Wave 2 minus Wave 1 severity shift (logits)",
    y = "Rater",
    colour = NULL,
    shape = NULL
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Comparison of Wave 2 minus Wave 1 rater drift estimates and 95 percent
intervals under mean alignment versus median alignment. Mean alignment
pulls stable raters R01 and R02 negative, whereas median alignment
isolates the large positive drift on
R04.](anchoring-and-drift_files/figure-html/drift-plot-1.png)

Notice the operational lesson:

- Under **`alignment = "mean"`**, `R04`’s large positive shift drags the
  four-rater average upward, making genuinely stable raters (`R01`,
  `R02`) appear to drift negatively and triggering false flags.
- Under **`alignment = "median"`**, only `R04` (+1.74 logits,
  $`p = 0.0002`$) is flagged, while `R01`–`R03` stay inside the `±0.50`
  logit reference band.

> **Important assumption:**
> [`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)
> requires independent wave samples for inferential SEs and p-values. If
> the same examinees appear in both waves, the function withholds
> inference by default because cross-wave person covariance is not
> modeled.

## 2. Link Wave 2 on stable anchors only

Once `R04` is identified as drifting, exclude `R04` from the anchor set
so `R04` is freely re-estimated on the Wave 1 scale while `R01`–`R03`
and the four criteria hold the scale fixed.

### Explicit linking with `make_anchor_table()` and `fit_mfrm()`

``` r

stable_anchors <- make_anchor_table(fit_w1, facets = c("Rater", "Criterion"))
stable_anchors <- subset(stable_anchors, !(Facet == "Rater" & Level == "R04"))
stable_anchors
#> # A tibble: 7 × 3
#>   Facet     Level        Anchor
#>   <chr>     <chr>         <dbl>
#> 1 Rater     R01          -0.138
#> 2 Rater     R02          -0.239
#> 3 Rater     R03           0.100
#> 4 Criterion Accuracy      0.220
#> 5 Criterion Content      -0.525
#> 6 Criterion Language      0.142
#> 7 Criterion Organization  0.162

fit_w2_linked <- fit_mfrm(
  wave2, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "JML", rating_min = 1, rating_max = 4,
  anchors = stable_anchors
)

# Inspect anchored vs freely estimated locations and anchor application audit
tidy(fit_w2_linked, component = "facets", se_type = "model")[
  c("facet", "term", "estimate", "std.error", "inference_status")
]
#> # A tibble: 8 × 5
#>   facet     term         estimate std.error inference_status
#>   <chr>     <chr>           <dbl>     <dbl> <chr>           
#> 1 Rater     R01            -0.138    NA     fixed_by_design 
#> 2 Rater     R02            -0.239    NA     fixed_by_design 
#> 3 Rater     R03             0.100    NA     fixed_by_design 
#> 4 Rater     R04             2.09      0.188 ready           
#> 5 Criterion Accuracy        0.220    NA     fixed_by_design 
#> 6 Criterion Content        -0.525    NA     fixed_by_design 
#> 7 Criterion Language        0.142    NA     fixed_by_design 
#> 8 Criterion Organization    0.162    NA     fixed_by_design
summary(fit_w2_linked)$anchor_application
#> $individual
#>       Facet        Level     Anchor  Status
#> 1     Rater          R01 -0.1381592 applied
#> 2     Rater          R02 -0.2393334 applied
#> 3     Rater          R03  0.1004671 applied
#> 4 Criterion     Accuracy  0.2204724 applied
#> 5 Criterion      Content -0.5248544 applied
#> 6 Criterion     Language  0.1424213 applied
#> 7 Criterion Organization  0.1619607 applied
#> 
#> $group
#> NULL
```

Two details are worth checking every time you anchor:

1.  **Zero SE vs missing SE for fixed elements**: In `fit$facets`, a
    fixed element carries `ModelSE = 0` because it is not a free
    parameter. In
    [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md)
    and
    [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
    fixed elements are tagged `fixed_by_design` with `NA` estimated SEs
    so they are never mistaken for infinitely precise estimates.
    Remember that uncertainty from the Wave 1 calibration is **not**
    propagated into Wave 2 intervals.
2.  **Centering scope (`centering_scope = "auto"`)**: By default,
    applying anchors to a facet sets its origin automatically and leaves
    all remaining elements on that facet free (`R04` here is freely
    estimated at +2.089 logits). Unobserved anchor levels raise an error
    with candidate spellings unless `on_unmatched_anchor = "warn"` is
    set.

### One-step linking and drift table with `anchor_to_baseline()`

[`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md)
automates extracting anchors, inheriting facet sign conventions and
category bounds from `baseline_fit`, and quantifying each non-reference
element’s shift on the linked scale via `drift_reference`:

``` r

ref_elements <- rbind(
  data.frame(Facet = "Rater", Level = c("R01", "R02", "R03")),
  data.frame(Facet = "Criterion", Level = c("Accuracy", "Content", "Language", "Organization"))
)

linked_wave2 <- anchor_to_baseline(
  wave2,
  baseline_fit = fit_w1,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  anchor_facets = c("Rater", "Criterion"),
  drift_reference = ref_elements
)
linked_wave2$drift[, c("Facet", "Level", "Baseline", "NewFree", "Drift", "SE_Diff", "Flag", "Status")]
#>       Facet        Level   Baseline  NewFree    Drift   SE_Diff Flag
#> 1     Rater          R01 -0.1381592       NA       NA        NA   NA
#> 2     Rater          R02 -0.2393334       NA       NA        NA   NA
#> 3     Rater          R03  0.1004671       NA       NA        NA   NA
#> 4     Rater          R04  0.2770255 2.088988 1.811963 0.1876276 TRUE
#> 5 Criterion     Accuracy  0.2204724       NA       NA        NA   NA
#> 6 Criterion      Content -0.5248544       NA       NA        NA   NA
#> 7 Criterion     Language  0.1424213       NA       NA        NA   NA
#> 8 Criterion Organization  0.1619607       NA       NA        NA   NA
#>                    Status
#> 1        reference_anchor
#> 2        reference_anchor
#> 3        reference_anchor
#> 4 conditional_on_baseline
#> 5        reference_anchor
#> 6        reference_anchor
#> 7        reference_anchor
#> 8        reference_anchor
```

### Group-mean anchors (`group_anchors`)

When you want a cohort of new raters or a subset of tasks to share a
known **mean** location without fixing every individual element, pass
`group_anchors` (`data.frame(Facet, Level, Group, GroupValue)`) to
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).
Every declared member of an anchor group must be observed in the
retained ratings; partially observed groups are rejected rather than
silently re-centered.

## 3. Benchmark scripts (`Facet = "Person"`) and sensitivity audits

In rater training and `FACETS` moderation studies, judges often score
pre-calibrated benchmark scripts whose true or reference abilities are
known. Under ordinary unpenalized `RSM` / `PCM` `JML`, you can anchor
individual abilities directly with `Facet = "Person"` (or set
`include_person = TRUE` in
[`make_anchor_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md)
/
[`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md)):

``` r

benchmarks <- data.frame(
  Facet  = "Person",
  Level  = c("P001", "P002", "P003"),
  Anchor = c(-1.0, 0.0, 1.0)
)

fit_bench <- fit_mfrm(
  ratings, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "JML",
  anchors = benchmarks
)

subset(
  fit_bench$person,
  ScoreMethod == "fixed_anchor",
  select = c(Person, Estimate, ModelSE, ScoreMethod)
)
#>   Person Estimate ModelSE  ScoreMethod
#> 1   P001       -1      NA fixed_anchor
#> 2   P002        0      NA fixed_anchor
#> 3   P003        1      NA fixed_anchor
```

With fixed person abilities under `centering_scope = "auto"`, the first
active non-person facet (`Rater` here) is automatically freed from
zero-centering so rater severities are estimated directly on the
benchmark scale (name another facet in
`spec = list(noncenter_facet = ...)` if needed).

### Checking whether one benchmark script drives your conclusion (`mfrm_anchor_sensitivity()`)

Because every benchmark value is treated as exact, audit whether
releasing any single benchmark script materially changes your target
rater contrast:

``` r

sens <- mfrm_anchor_sensitivity(
  fit_bench,
  contrasts = list(R04_vs_R02 = c(R04 = 1, R02 = -1)),
  facet = "Rater",
  tolerance = 0.30
)
sens[, c("ReleasedID", "AnchorTheta", "Estimate", "SE", "Change", "Status")]
#>   ReleasedID AnchorTheta  Estimate        SE       Change   Status
#> 1       <NA>          NA 0.6706325 0.1423971  0.000000000 provided
#> 2       P001          -1 0.6642952 0.1417653 -0.006337294 provided
#> 3       P002           0 0.6739487 0.1427590  0.003316202 provided
#> 4       P003           1 0.6622925 0.1415218 -0.008339916 provided
```

The first row (`ReleasedID = NA`) shows the baseline contrast (0.671
logits); each subsequent row frees one benchmark script and refits all
free parameters. Small `Change` values confirm that the contrast is not
driven by a single benchmark script.

## 4. Modeling ordered multi-wave rater drift directly (`fit_mfrm_drift()`)

When raters score across ordered sessions, days, or waves without a
separate pre-designated baseline anchor table,
[`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)
estimates a non-Bayesian dynamic Markov random-walk model
($`\beta_{i,t} = \beta_{i,t-1} + \varepsilon_{i,t}`$,
$`\varepsilon_{i,t} \sim N(0, \sigma_{\text{drift}, i}^2)`$; generalized
from Uto, 2023) using normal quadrature, analytical Louis information,
and Laplace Empirical Bayes with Kass–Steffey hyperparameter variance
propagation (`TotalSE` vs `ConditionalSE`):

``` r

combined_waves <- rbind(
  transform(wave1, Wave = "Wave1"),
  transform(wave2, Wave = "Wave2")
)

drift_model <- fit_mfrm_drift(
  combined_waves,
  person = "Person",
  rater = "Rater",
  time = "Wave",
  score = "Score",
  facets = "Criterion",
  model = "RSM"
)

drift_tbl <- as.data.frame(drift_model, component = "severity")
drift_tbl[, c("Rater", "Time", "Estimate", "TotalSE", "ChangeFromBaseline", "AbsZ", "FlaggedDrift")]
#>   Rater  Time   Estimate   TotalSE ChangeFromBaseline       AbsZ FlaggedDrift
#> 1   R01 Wave1 -0.1655853 0.1748664         0.00000000 0.00000000        FALSE
#> 2   R01 Wave2 -0.1607351 0.1755687         0.00485019 0.04702798        FALSE
#> 3   R02 Wave1 -0.2807872 0.1756647         0.00000000 0.00000000        FALSE
#> 4   R02 Wave2 -0.2923753 0.1762349        -0.01158811 0.11051461        FALSE
#> 5   R03 Wave1  0.1231569 0.1989093         0.00000000 0.00000000        FALSE
#> 6   R03 Wave2  0.2676082 0.2028885         0.14445130 0.65102165        FALSE
#> 7   R04 Wave1  0.2323198 0.2024602         0.00000000 0.00000000        FALSE
#> 8   R04 Wave2  1.9404062 0.2552612         1.70808647 6.09983299         TRUE
plot(drift_model, type = "trajectory", palette = "viridis")
```

![Rater severity trajectories across Wave 1 and Wave 2 estimated by the
dynamic Markov drift model. Raters R01, R02, and R03 remain nearly flat
while R04 rises sharply in Wave
2.](anchoring-and-drift_files/figure-html/markov-drift-1.png)

Unlike mean-aligned wave comparisons, the dynamic model separates
genuine severity drift on `R04` (`ChangeFromBaseline` = +1.708 logits,
`AbsZ` = 6.10, `FlaggedDrift = TRUE`) from stable raters (`R01`–`R03`,
all `FlaggedDrift = FALSE`).

## 5. Choosing the right linking or drift tool

| Operational question | Function | Key safeguard |
|----|----|----|
| Check whether candidate anchors shifted between two independent waves | `detect_anchor_drift(..., alignment = "median")` | Use `"median"` alongside `"mean"` so one drifting element does not contaminate stable ones |
| Calibrate Wave 2 on stable Wave 1 facet locations | [`make_anchor_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md) + `fit_mfrm(..., anchors = ...)` or [`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md) | Exclude drifting elements; check `summary(fit)$anchor_application` for unobserved levels |
| Place new raters on a pre-calibrated benchmark-script scale (`FACETS` style) | `fit_mfrm(..., method = "JML", anchors = ...)` with `Facet = "Person"` | Audit single-benchmark influence with [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md) |
| Constrain a subset mean without fixing individual elements | `fit_mfrm(..., group_anchors = ...)` | All declared group members must be observed in retained rows |
| Track severity trajectories across ordered days or sessions | [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md) or `mfrm_analysis(..., occasion = "Wave")` | Report `TotalSE` (includes hyperparameter uncertainty) and check `checks$NumericalReady` |

## Where to go next

- **[Choosing an Estimator: JML, MML, CML, and Jeffreys-Penalized
  JML](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)**:
  Visual comparison of how `JML`, `MML`, `CML`, and `JML_jeffreys`
  behave across short vs long panels and extreme scores.
- **[Applied
  Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)**:
  Freeze an `MML` calibration into a versioned
  [`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  to score new examinees without refitting.
- **[Rater Diagnostics, FACETS Alignment, and
  Subscores](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md)**:
  Linking cohorts under `MML` and mapping `FACETS` Tables 4, 6, 7, 13,
  and 14.
