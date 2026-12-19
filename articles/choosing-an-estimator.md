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

When every examinee receives many ratings and scores are well spread
across categories, all four estimators produce closely aligned
locations. In shorter or incomplete operational panels, however, their
behavior diverges in predictable ways. This guide **visualizes those
differences directly** and maps each estimator to the operational
situations where it fits best. For exact likelihood formulas and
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
JML_jeffreys, MML, and CML. JML estimates spread farther outward from
zero than CML, JML_jeffreys, and
MML.](choosing-an-estimator_files/figure-html/operational-four-way-1.png)

Look at the horizontal spread across the six raters (range from most
lenient to strictest):

- **`CML`** (0.84 logits), **`JML_jeffreys`** (0.81 logits), and
  **`MML`** (1.02 logits) cluster tightly together.
- **`JML`** (1.02 logits) stretches outward away from zero—the classic
  incidental-parameter dispersion inflation that occurs when each
  examinee has only a handful of ratings.

## 2. Why panel length changes the story: short vs. long rating designs

The gap between `JML` and the other estimators is driven primarily by
**how many ratings each examinee receives**, not by total sample size
alone. Compare two synthetic designs with the exact same `120` examinees
and true rater severities (`-0.75, -0.25, +0.25, +0.75` logits):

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
In the short 4-rating panel JML expands visibly outward relative to CML,
JML_jeffreys, and MML; in the 16-rating panel all four estimators
closely
align.](choosing-an-estimator_files/figure-html/panel-length-plot-1.png)

This single graphic explains the central practical rule:

- In **long panels** (many ratings per examinee), `JML`, `JML_jeffreys`,
  `MML`, and `CML` closely agree, so starting with `JML` for `FACETS`
  alignment carries little dispersion distortion.
- In **short panels** (few ratings per examinee), unpenalized `JML`
  inflates rater spread outward—and can cause nominal 95% contrast Wald
  intervals to undercover—whereas `MML`, `CML`, and `JML_jeffreys` stay
  calibrated.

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
- **`MML (EAP)`**: Pulls extreme scores inward toward the estimated
  normal population mean, yielding smaller MSE on average at the cost of
  inward shrinkage; **`MML (WLE)`** reduces inward bias across the
  interior while keeping finite estimates at extremes.
- **`JML_jeffreys`**: Yields finite penalized MLEs for extreme examinees
  directly inside joint calibration without an ad-hoc `xtreme` rule.

## 4. Which estimator should you use? Scenario-by-scenario guide

| Your study or operational scenario | Recommended estimator | Why it fits | Key caveat to check |
|----|----|----|----|
| Aligning with `FACETS` Tables 4, 6, 7, 13, 14 in a well-connected panel with many ratings per examinee | **`JML`** | Matches `FACETS` estimation objective, `Fair(M)`, plug-in `Infit`/`Outfit`, and `Person` benchmark anchors | Check ratings per examinee; short panels inflate facet dispersion |
| Operational cohort calibration with few ratings per examinee (e.g., 1–2 raters, 2–4 criteria) | **`MML`** *(default)* | Avoids `JML` incidental-parameter inflation and estimates cohort mean and SD directly | Assumes a normal (or latent-regression) ability distribution |
| Estimating population mean/SD, latent regression (`population_formula`), `GMFRM`, random testlets, or fixed scoring bundles | **`MML`** *(default)* | Only framework supporting population variance, [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md), [`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md), and `TAM` alignment | Inspect `quadrature_check` and `readiness$reason_codes` |
| Calibrating `RSM` or `PCM` without assuming normality of examinee ability (`eRm` alignment) | **`CML`** | Conditions out $`\theta_n`$ via examinee total scores; completely distribution-free for structural parameters | Cannot estimate population variance; requires unit weights |
| Extracting valid within-panel contrasts when rater panels are confounded with disjoint criteria | **`CML`** | Projects onto the identifiable conditional subspace for connected unit-weight additive `RSM` fits | Applies to additive `RSM` with free common steps; verify [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md) status |
| Sensitivity check on a small `JML` panel with extreme-total examinees | **`JML_jeffreys`** | Reduces short-panel dispersion inflation and gives finite extreme scores with Block-Schur SEs | Requires invertible joint information (disconnected/rank-deficient panels stop) |
| Benchmarking a new calibration against a known `Person` ability anchor scale (`FACETS` moderation) | **`JML`** | Supports `Facet = "Person"` anchors directly in ordinary `RSM`/`PCM` calibration | Audit single-anchor dependence with [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md) |

### Practical rule of thumb

1.  **Start with `model = "RSM", method = "JML"`** when your primary
    goal is `FACETS` alignment and examinees have enough ratings
    (`~10+`).
2.  **Run `method = "MML"` alongside it** (or as your primary choice)
    whenever examinees receive few ratings, when you need cohort mean/SD
    or `GMFRM` / testlets / fixed bundles, or when you want to verify
    that `JML` dispersion inflation is not altering rater contrasts.
3.  **Cross-check with `method = "CML"`** whenever you suspect a
    strongly skewed or bimodal examinee distribution and want
    confirmation that facet locations do not depend on the normal cohort
    prior.

### Example sensitivity statement for a manuscript

> **Example report.** Because our primary benchmark was `FACETS`, we
> calibrated the additive Rating Scale Model by Joint Maximum Likelihood
> (`JML`) and verified structural sensitivity against Marginal (`MML`)
> and Conditional (`CML`) Maximum Likelihood on the same retained
> ratings. On the operational incomplete design (mean 5.9 ratings per
> examinee), rater severity ordering was identical across estimators,
> while `JML` showed wider facet dispersion (1.02 logits) than `MML`
> (1.02) and `CML` (0.84), consistent with short-panel
> incidental-parameter inflation; substantive rater contrasts were
> checked under both `JML` and `MML`.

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
