# Choosing an Estimator: JML, MML, CML, and Jeffreys-Penalized JML

[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
and
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
support four maximum-likelihood estimators on the same data and model
formula:

- **`"JML"`**: Joint Maximum Likelihood (aligned with `FACETS`)
- **`"MML"`**: Marginal Maximum Likelihood (package default; aligned
  with `TAM`)
- **`"CML"`**: Conditional Maximum Likelihood (aligned with `eRm`)
- **`"JML_jeffreys"`**: Jeffreys/Firth-penalized Joint Maximum
  Likelihood

Compare estimators on the same retained ratings. Panel size, rater
assignment, category use, and the assumptions about examinees all affect
how you should interpret differences. For exact likelihood formulas and
standard-error derivations, see [Models, Estimators, and Standard
Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md).

## 1. Visual comparison on an incomplete operational panel (`example_operational`)

In `example_operational` (`48` examinees, `6` raters, `3` criteria,
`282` ratings; mean `5.9` ratings per examinee), fit the exact same
additive Rating Scale Model (`model = "RSM"`) with all four estimators
and plot rater severities with pointwise 95% model Wald intervals:

``` r

library(mfrmr)

op <- load_mfrmr_data("example_operational")
methods <- c("JML", "JML_jeffreys", "MML", "CML")

op_fits <- lapply(methods, function(m) {
  fit_mfrm(
    op, "Person", c("Rater", "Criterion"), "Score",
    model = "RSM", method = m, rating_min = 1, rating_max = 4
  )
})
names(op_fits) <- methods

op_raters <- do.call(rbind, lapply(methods, function(m) {
  r <- subset(op_fits[[m]]$facets, Facet == "Rater")
  data.frame(
    Estimator = factor(m, levels = methods),
    Rater = r$Level,
    Estimate = r$Estimate,
    SE = r$ModelSE,
    Lower = r$Estimate - 1.96 * r$ModelSE,
    Upper = r$Estimate + 1.96 * r$ModelSE
  )
}))

# Order raters by MML severity for readable display
rater_order <- op_raters$Rater[op_raters$Estimator == "MML"][
  order(op_raters$Estimate[op_raters$Estimator == "MML"])
]
op_raters$Rater <- factor(op_raters$Rater, levels = rater_order)

ggplot2::ggplot(
  op_raters,
  ggplot2::aes(x = Estimate, y = Rater, colour = Estimator, shape = Estimator)
) +
  ggplot2::geom_vline(xintercept = 0, linetype = "dashed", colour = "#64748b") +
  ggplot2::geom_errorbar(
    ggplot2::aes(xmin = Lower, xmax = Upper),
    orientation = "y", width = 0.22,
    position = ggplot2::position_dodge(width = 0.62)
  ) +
  ggplot2::geom_point(size = 2.4, position = ggplot2::position_dodge(width = 0.62)) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.85) +
  ggplot2::scale_shape_manual(values = c(16, 17, 15, 18)) +
  ggplot2::labs(
    x = "Calibrated rater severity (logits, 95% model Wald CI)",
    y = "Rater",
    colour = "Estimator",
    shape = "Estimator"
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Dot-and-whisker comparison of calibrated severity and 95 percent model
Wald intervals for six raters in example_operational across JML,
JML_jeffreys, MML, and CML. Raters appear in the same display order in
each comparison. The table gives the estimated order for each
method.](choosing-an-estimator_files/figure-html/operational-four-way-1.png)

The plot orders raters by their MML estimates for ease of comparison. To
see whether the fitted order changes, sort the unrounded severity
estimates within each method. The range spans the two endpoints of that
order. For a comparison that keeps the same raters across methods, use a
signed contrast.

``` r

comparison <- do.call(rbind, lapply(methods, function(m) {
  fit <- op_fits[[m]]
  r <- subset(fit$facets, Facet == "Rater")
  gap <- mfrm_contrasts(
    fit, list(R06_minus_R01 = c(R06 = 1, R01 = -1)), facet = "Rater"
  )$estimates
  data.frame(
    Method = m, Ratings = nrow(fit$encoding$retained_data),
    Order = paste(r$Level[order(r$Estimate)], collapse = " "),
    Range = diff(range(r$Estimate)), Difference = gap$Estimate,
    Lower = gap$Lower, Upper = gap$Upper, Status = gap$Status
  )
}))
knitr::kable(comparison, digits = 3, col.names = c(
  "Method", "Ratings", "Least to most severe", "Range", "R06 − R01",
  "Lower", "Upper", "Status"
))
```

| Method | Ratings | Least to most severe | Range | R06 − R01 | Lower | Upper | Status |
|:---|---:|:---|---:|---:|---:|---:|:---|
| JML | 282 | R01 R02 R05 R04 R06 R03 | 1.018 | 1.002 | 0.160 | 1.844 | provided |
| JML_jeffreys | 282 | R01 R02 R05 R04 R06 R03 | 0.813 | 0.799 | 0.036 | 1.561 | provided |
| MML | 282 | R01 R02 R04 R03 R05 R06 | 1.023 | 1.023 | 0.358 | 1.688 | provided |
| CML | 282 | R01 R02 R05 R04 R06 R03 | 0.843 | 0.833 | 0.065 | 1.600 | provided |

Values are in logits. Positive differences indicate greater estimated
severity for R06. The last two numeric columns give the pointwise 95%
model Wald interval for that contrast, using the covariance between
raters. Check the status before interpreting an interval. The point
estimates alone cannot establish the population ranking.

## 2. Comparing two rating designs

Each simulation has 120 examinees and the same generating rater
severities (−0.75, −0.25, +0.25, +0.75 logits). The simulations draw
separate examinee abilities. They also differ in which raters score each
examinee and in the number of criteria.

- **Short panel (`4` ratings per examinee)**: Each examinee is scored by
  `2` raters on `2` criteria.
- **Long panel (`16` ratings per examinee)**: Each examinee is scored by
  all `4` raters on `4` criteria.

Simulate the short and long panels in R

``` r

simulate_design <- function(seed, n_person, n_crit) {
  set.seed(seed)
  theta <- rnorm(n_person, 0, 1)
  true_b <- c(R01 = -0.75, R02 = -0.25, R03 = 0.25, R04 = 0.75)
  crits <- paste0("C", seq_len(n_crit))
  true_d <- seq(-0.3, 0.3, length.out = n_crit)
  names(true_d) <- crits
  steps <- c(-0.8, 0, 0.8)

  grid <- expand.grid(
    Person = sprintf("P%03d", seq_len(n_person)),
    Rater = names(true_b),
    Criterion = crits,
    stringsAsFactors = FALSE
  )
  if (n_crit == 2L) {
    pairs <- combn(names(true_b), 2)
    assign_pair <- pairs[, rep(seq_len(ncol(pairs)), length.out = n_person)]
    p_idx <- match(grid$Person, sprintf("P%03d", seq_len(n_person)))
    grid <- grid[grid$Rater == assign_pair[1, p_idx] | grid$Rater == assign_pair[2, p_idx], ]
  }
  p_idx <- match(grid$Person, sprintf("P%03d", seq_len(n_person)))
  eta <- theta[p_idx] - true_b[grid$Rater] - true_d[grid$Criterion]
  cum_steps <- c(0, cumsum(steps))
  logits <- outer(eta, 0:3) - rep(1, length(eta)) %o% cum_steps
  probs <- exp(logits - apply(logits, 1, max))
  probs <- probs / rowSums(probs)
  grid$Score <- 1L + rowSums(runif(nrow(grid)) >= t(apply(probs, 1, cumsum))[, 1:3])
  list(data = grid, truth = true_b)
}

short_design <- simulate_design(202601, n_person = 120L, n_crit = 2L)
long_design  <- simulate_design(202602, n_person = 120L, n_crit = 4L)
```

``` r

fit_panel_four <- function(dat, label) {
  do.call(rbind, lapply(methods, function(m) {
    f <- fit_mfrm(
      dat, "Person", c("Rater", "Criterion"), "Score",
      model = "RSM", method = m, rating_min = 1, rating_max = 4
    )
    r <- subset(f$facets, Facet == "Rater")
    data.frame(
      Design = label,
      Estimator = factor(m, levels = methods),
      Rater = factor(r$Level, levels = c("R01", "R02", "R03", "R04")),
      Estimate = r$Estimate,
      Lower = r$Estimate - 1.96 * r$ModelSE,
      Upper = r$Estimate + 1.96 * r$ModelSE
    )
  }))
}

len_df <- rbind(
  fit_panel_four(short_design$data, "Short panel (4 ratings / examinee)"),
  fit_panel_four(long_design$data,  "Long panel (16 ratings / examinee)")
)
len_df$Design <- factor(
  len_df$Design,
  levels = c("Short panel (4 ratings / examinee)", "Long panel (16 ratings / examinee)")
)

truth_df <- expand.grid(
  Design = levels(len_df$Design),
  Rater = factor(names(short_design$truth), levels = c("R01", "R02", "R03", "R04")),
  stringsAsFactors = FALSE
)
truth_df$Design <- factor(truth_df$Design, levels = levels(len_df$Design))
truth_df$Truth <- unname(short_design$truth[as.character(truth_df$Rater)])

ggplot2::ggplot(
  len_df,
  ggplot2::aes(x = Estimate, y = Rater, colour = Estimator, shape = Estimator)
) +
  ggplot2::geom_vline(xintercept = 0, linetype = "dashed", colour = "#64748b") +
  ggplot2::geom_errorbar(
    ggplot2::aes(xmin = Lower, xmax = Upper),
    orientation = "y", width = 0.20,
    position = ggplot2::position_dodge(width = 0.58)
  ) +
  ggplot2::geom_point(size = 2.2, position = ggplot2::position_dodge(width = 0.58)) +
  ggplot2::geom_point(
    data = truth_df,
    ggplot2::aes(x = Truth, y = Rater),
    inherit.aes = FALSE,
    shape = 5, size = 3.6, stroke = 1.0, colour = "#0f172a"
  ) +
  ggplot2::facet_wrap(~ Design) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.85) +
  ggplot2::scale_shape_manual(values = c(16, 17, 15, 18)) +
  ggplot2::labs(
    x = "Rater severity (logits; open diamonds mark generating truth)",
    y = "Rater",
    colour = "Estimator",
    shape = "Estimator"
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(
    legend.position = "bottom",
    strip.background = ggplot2::element_rect(fill = "#f8fafc", colour = "#cbd5e1")
  )
```

![Two-panel comparison of rater severity estimates across JML,
JML_jeffreys, MML, and CML relative to true severities (open diamonds).
The designs assign four or sixteen ratings per
examinee.](choosing-an-estimator_files/figure-html/panel-length-plot-1.png)

Compare each estimate with the open diamond for that rater. Each panel
shows a single realization of its design. To isolate the effect of panel
length, hold the other design features constant. To evaluate coverage,
repeat the simulation and track how often each method returns an
interval and how often the interval includes the generating value. See
[Simulation
studies](https://ryuya-dot-com.github.io/mfrmr/articles/simulation-and-batch.md).

## 3. How estimators handle examinee scores and extreme totals

Estimators also differ sharply in how they treat examinees who receive
all-minimum or all-maximum scores (perfect zeros or perfect top scores).
Take `example_core` and set one examinee (`P001`) to all `1`s and one
examinee (`P048`) to all `4`s, then compare examinee ability estimates
across scoring methods:

``` r

ext <- load_mfrmr_data("example_core")
ext$Score[ext$Person == "P001"] <- 1L
ext$Score[ext$Person == "P048"] <- 4L

f_jml0   <- fit_mfrm(ext, "Person", c("Rater", "Criterion"), "Score", method = "JML", xtreme = 0)
f_jml03  <- fit_mfrm(ext, "Person", c("Rater", "Criterion"), "Score", method = "JML", xtreme = 0.3)
f_jeff   <- fit_mfrm(ext, "Person", c("Rater", "Criterion"), "Score", method = "JML_jeffreys")
f_mml    <- fit_mfrm(ext, "Person", c("Rater", "Criterion"), "Score", method = "MML", person_score = "EAP")
f_mml_w  <- fit_mfrm(ext, "Person", c("Rater", "Criterion"), "Score", method = "MML", person_score = "WLE")

raw_totals <- aggregate(Score ~ Person, ext, sum)
names(raw_totals)[2] <- "RawTotal"

extract_person <- function(fit, label) {
  d <- merge(raw_totals, fit$person[, c("Person", "Estimate")], by = "Person")
  d$Scoring <- label
  d
}

p_df <- rbind(
  extract_person(f_jml03, "JML (xtreme = 0.3)"),
  extract_person(f_jeff,  "JML_jeffreys"),
  extract_person(f_mml,   "MML (EAP)"),
  extract_person(f_mml_w, "MML (WLE)")
)
p_df$Scoring <- factor(
  p_df$Scoring,
  levels = c("JML (xtreme = 0.3)", "JML_jeffreys", "MML (EAP)", "MML (WLE)")
)

# Check how many rows enter calibration in JML (xtreme = 0) vs MML
c(
  JML_xtreme0_CalRows = f_jml0$summary$CalibrationRows,
  JML_xtreme0_TotalRows = f_jml0$summary$N,
  MML_TotalRows = f_mml$summary$N
)
#>   JML_xtreme0_CalRows JML_xtreme0_TotalRows         MML_TotalRows 
#>                   736                   768                   768

ggplot2::ggplot(
  p_df,
  ggplot2::aes(x = RawTotal, y = Estimate, colour = Scoring, shape = Scoring)
) +
  ggplot2::geom_line(linewidth = 0.7, alpha = 0.85) +
  ggplot2::geom_point(size = 2.0, alpha = 0.85) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.85) +
  ggplot2::scale_shape_manual(values = c(16, 17, 15, 18)) +
  ggplot2::labs(
    x = "Examinee raw total score across 16 ratings (16 = all minimum, 64 = all maximum)",
    y = "Estimated examinee ability (logits)",
    colour = "Scoring method",
    shape = "Scoring method"
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Examinee ability estimates plotted against raw total score across JML
(xtreme = 0.3), JML_jeffreys, MML EAP, and MML WLE. At the extreme
totals (16 and 64), JML_jeffreys and MML EAP shrink inward toward finite
estimates while JML (xtreme = 0.3) places extreme examinees farther into
the
tails.](choosing-an-estimator_files/figure-html/extreme-scores-1.png)

Notice the three distinct behaviors at the extremes (`RawTotal = 16` and
`64`):

- **`JML (xtreme = 0)`**: Unanchored extreme examinees contribute `0`
  `CalibrationRows` (736 of 768 rows used) and have no finite unadjusted
  MLE. Setting `xtreme = 0.3` (matching `FACETS`) supplies an adjusted
  finite score after calibration.
- **`MML (EAP)`**: Uses the fitted ability distribution to estimate
  scores at both extremes. `MML (WLE)` uses the calibrated item and
  facet parameters with a weighted likelihood. These two estimates
  answer different scoring questions.
- **`JML_jeffreys`**: Yields finite penalized MLEs for extreme examinees
  directly inside joint calibration without an ad-hoc `xtreme` rule.

## 4. Which estimator should you use? Scenario-by-scenario guide

| Your study or operational scenario | Recommended estimator | Why it fits | Key caveat to check |
|----|----|----|----|
| Aligning with `FACETS` Tables 4, 6, 7, 13, 14 in a well-connected panel with many ratings per examinee | **`JML`** | Matches `FACETS` estimation objective, `Fair(M)`, plug-in `Infit`/`Outfit`, and `Person` benchmark anchors | Check ratings per examinee; short panels can inflate facet dispersion |
| Operational cohort calibration with few ratings per examinee (e.g., 1–2 raters, 2–4 criteria) | **`MML`** *(default)* | Integrates over an assumed ability distribution | If different raters see different populations, compare plausible population models |
| Estimating population mean/SD, latent regression (`population_formula`), `GMFRM`, or random testlets | **`MML`** *(default)* | Supports population estimation and [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md) | Inspect `quadrature_check` and `readiness$reason_codes` |
| Scoring with a fixed calibration | Use a compatible calibration | All four RSM fits above can be saved with [`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md) | Verify the scoring design, category bounds, and calibration version |
| Calibrating `RSM` or `PCM` without assuming normality of examinee ability (`eRm` alignment) | **`CML`** | Conditions out $`\theta_n`$ via examinee total scores under the specified response model | Cannot estimate population variance; requires unit weights |
| Extracting valid within-panel contrasts when rater panels are confounded with disjoint criteria | **`CML`** | Projects onto the identifiable conditional subspace for connected unit-weight additive `RSM` fits | Applies to additive `RSM` with free common steps; verify [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md) status |
| Sensitivity check on a small `JML` panel with extreme-total examinees | **`JML_jeffreys`** | Reduces short-panel dispersion inflation and gives finite extreme scores with Block-Schur SEs | Requires invertible joint information (disconnected/rank-deficient panels stop) |
| Benchmarking a new calibration against a known `Person` ability anchor scale (`FACETS` moderation) | **`JML`** | Supports `Facet = "Person"` anchors directly in ordinary `RSM`/`PCM` calibration | Audit single-anchor dependence with [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md) |

### Choosing a comparison

For a FACETS comparison, align the retained ratings, scale direction,
category bounds, anchors, and extreme-score settings. Inspect the
assignment and category counts before interpreting JML estimates. A
fixed number of ratings per examinee cannot guarantee accurate
intervals.

For MML, consider whether the ability distribution could differ between
groups of examinees assigned to different raters. Where the design
supports it, compare a common population with a model using
`population_formula`. For unit-weight RSM or PCM data, CML can help
assess sensitivity to the assumed ability distribution. Check that each
method identifies the contrast you need.

### Example sensitivity statement for a manuscript

> We fitted an additive rating scale model to the same 282 ratings using
> joint maximum likelihood (JML) and marginal maximum likelihood (MML).
> The highest estimated severity was for R03 under JML and R06 under
> MML. The respective severity ranges were 1.018 and 1.023 logits. For
> an exploratory comparison of R06 with R01, the estimated difference
> (R06 minus R01) was 1.002 logits (95% CI \[0.160, 1.844\]) under JML
> and 1.023 logits (95% CI \[0.358, 1.688\]) under MML. Both intervals
> are pointwise model Wald intervals.

## Where to go next

- **[Models, Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)**:
  Exact objective functions for `MML`, `CML`, `JML`, and `JML_jeffreys`,
  plus `ModelSE`, `RealSE`, `SandwichSE`, and `WLE_SE`.
- **[Anchoring, Wave Linking, and Rater
  Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md)**:
  Linking waves on a common scale and auditing benchmark anchors.
- **[R User’s
  Companion](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.md)**:
  Programmatic multi-estimator loops using
  [`lapply()`](https://rdrr.io/r/base/lapply.html),
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md),
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
  and [`anova()`](https://rdrr.io/r/stats/anova.html).
