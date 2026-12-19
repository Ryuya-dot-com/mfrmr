# R User's Companion: Pipelines, S3 Methods, and Reproducible Workflows

If you are already comfortable with base R pipes (`|>`), data frames,
`ggplot2`, and standard modeling generics
([`coef()`](https://rdrr.io/r/stats/coef.html),
[`confint()`](https://rdrr.io/r/stats/confint.html),
[`predict()`](https://rdrr.io/r/stats/predict.html),
[`anova()`](https://rdrr.io/r/stats/anova.html)), this companion shows
how to integrate `mfrmr` cleanly into an existing R script or Quarto
project.

> **How this page fits with the other guides**
>
> - Start with [Get
>   Started](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.md)
>   if you want a first walkthrough of `RSM` + `JML`, `FairM`, `Infit`,
>   and local bias.
> - Use **this page** as a practical R reference for data reshaping,
>   pipeable stages, programmatic extraction, side-by-side estimator
>   checks, `ggplot2` customization, and automated reporting.
> - Use [Models, Estimators, and Standard
>   Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)
>   for equations and likelihood details, and [Applied
>   Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)
>   for specialized designs (DFF, confounded panels, random testlets,
>   item-only IRT).

## 1. Reshaping wide scoring spreadsheets to long format

Operational scoring sheets are often exported in **wide format**—one row
per examinee-rater pair and one column per rubric criterion. `mfrmr`
requires **long format** (one row per observed rating), with character
or factor IDs, integer scores, and unassigned cells omitted rather than
coded as zero.

Because `tidyr` is imported by `mfrmr`,
[`tidyr::pivot_longer()`](https://tidyr.tidyverse.org/reference/pivot_longer.html)
handles this cleanly (base
[`stats::reshape()`](https://rdrr.io/r/stats/reshape.html) works
equivalently):

``` r

library(mfrmr)

wide_sheet <- data.frame(
  Person       = c("001", "001", "002", "002", "003", "003"),
  Rater        = c("R01", "R02", "R01", "R02", "R01", "R02"),
  Content      = c(3L, 2L, 4L, 3L, 2L, 2L),
  Organization = c(3L, 2L, 3L, NA, 2L, 1L),
  Language     = c(2L, 2L, 4L, 3L, 1L, 2L),
  stringsAsFactors = FALSE
)

long_sheet <- tidyr::pivot_longer(
  wide_sheet,
  cols = c("Content", "Organization", "Language"),
  names_to = "Criterion",
  values_to = "Score",
  values_drop_na = TRUE
)
head(long_sheet, 6)
#> # A tibble: 6 × 4
#>   Person Rater Criterion    Score
#>   <chr>  <chr> <chr>        <int>
#> 1 001    R01   Content          3
#> 2 001    R01   Organization     3
#> 3 001    R01   Language         2
#> 4 001    R02   Content          2
#> 5 001    R02   Organization     2
#> 6 001    R02   Language         2
```

Before fitting a model, audit observed score bounds, missingness, and
connectivity with
[`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
and
[`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md).
Always pass the declared rubric bounds (`rating_min`, `rating_max`) if a
permitted score never appeared in your sample:

``` r

ratings <- load_mfrmr_data("example_core")
audit <- describe_mfrm_data(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  rating_min = 1L,
  rating_max = 4L
)
audit$overview
#> # A tibble: 1 × 14
#>   Observations TotalWeight Persons Facets Categories RatingMin RatingMax
#>          <int>       <dbl>   <int>  <int>      <dbl>     <int>     <int>
#> 1          768         768      48      2          4         1         4
#> # ℹ 7 more variables: RatingRangeSource <chr>, RatingMinSource <chr>,
#> #   RatingMaxSource <chr>, OriginalRatingMin <int>, OriginalRatingMax <int>,
#> #   CategoryPolicy <chr>, ScoreRecoded <lgl>
```

## 2. Pipeable stage-by-stage workflows (`mfrm_workflow()`)

[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
runs the full workflow in one call, which is convenient for a first run.
In multi-step scripts, splitting the pipeline with
[`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md)
lets you **reuse one calibrated fit** while varying diagnostic rules,
cut scores, or G-study facet roles without refitting the measurement
model:

``` r

base_wf <- mfrm_workflow(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score"
) |>
  step_mfrm_measure(model = "RSM", method = "JML")

# Branch 1: strict Infit screening + fixed rubric G-study
wf_fixed_rubric <- base_wf |>
  step_mfrm_gtheory(
    g_facet_roles = c(Rater = "random", Criterion = "fixed"),
    g_fixed_weights = list(
      Criterion = c(Content = 0.4, Organization = 0.3, Language = 0.2, Accuracy = 0.1)
    )
  ) |>
  step_mfrm_diagnose(mnsq_range = c(0.75, 1.25), cut_scores = c(2.5, 3.0))

# Branch 2: wider screening range reusing the exact same JML calibration
wf_wide_band <- base_wf |>
  step_mfrm_diagnose(mnsq_range = c(0.50, 1.50))

rbind(
  strict = glance(wf_fixed_rubric)[c("method", "connected", "inference_status", "g_coef", "phi_coef", "flagged_raters")],
  wide   = glance(wf_wide_band)[c("method", "connected", "inference_status", "g_coef", "phi_coef", "flagged_raters")]
)
#> # A tibble: 2 × 6
#>   method connected inference_status g_coef phi_coef flagged_raters
#> * <chr>  <lgl>     <chr>             <dbl>    <dbl>          <int>
#> 1 JML    TRUE      ready             0.879    0.864              0
#> 2 JML    TRUE      ready            NA       NA                  0
```

You can also fit a calibration directly with
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
(for example with custom `anchors`, `formula`, or `spec` arguments) and
wrap it in a workflow for reporting via `mfrm_workflow(..., fit = fit)`.

## 3. Standard R interfaces: S3 methods and `tidy()` / `glance()` / `augment()`

`mfrmr` implements standard R modeling generics on both `mfrm_fit` and
`tidymfrm` objects so you can feed calibrated outputs straight into
tables, tests, and downstream models.

| Task | Function / Method | Notes |
|----|----|----|
| One-row model & readiness summary | `glance(wf)` / `glance(fit)` | Great for stacking multiple fits with `do.call(rbind, ...)` |
| Parameter & diagnostic tibbles | `tidy(wf, component = ...)` | Components: `"raters"`, `"facets"`, `"persons"`, `"steps"`, `"slopes"`, `"population"`, `"g_study"`, `"d_study"`, `"dff"`, `"drift"` |
| Observation-level residuals | `augment(wf)` | Appends `.row_id`, `Expected`, `StdResidual`, `ObsProb`, `UnexpectedFlag` |
| Named parameter tables / vectors | `coef(fit, type = ...)` | `type = "facets"`, `"steps"`, `"person"`, `"free"`, etc. |
| Covariance & Wald intervals | `vcov(fit, ...)`, `confint(fit, ...)` | Choose `se_type = "model"`, `"real"`, or `"sandwich"` (MML structural) |
| Expected scores & probabilities | `predict(fit, newdata, type = ...)` | `type = "response"`, `"probs"`, `"link"`, `"fair"`, `"wle"`, `"eap"`; `se.fit = TRUE` supported |
| Likelihood & model comparison | [`logLik()`](https://rdrr.io/r/stats/logLik.html), [`AIC()`](https://rdrr.io/r/stats/AIC.html), [`BIC()`](https://rdrr.io/r/stats/AIC.html), [`anova()`](https://rdrr.io/r/stats/anova.html) | [`anova()`](https://rdrr.io/r/stats/anova.html) checks shared rows, weights, and nesting before returning LRT `p`-values |

### Choosing the uncertainty basis explicitly

In [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
`se_type = "model"`, `"real"`, or `"sandwich"` (for MML structural
tables) sets both `std.error` and the confidence interval basis
(`interval_basis`), rather than relying on the legacy `use_real_se`
toggle:

``` r

fit_jml <- base_wf$fit

tidy(wf_fixed_rubric, component = "raters", se_type = "real")[
  c("term", "estimate", "std.error", "conf.low", "conf.high", "interval_basis", "fair_m")
]
#> # A tibble: 4 × 7
#>   term  estimate std.error  conf.low conf.high interval_basis fair_m
#>   <chr>    <dbl>     <dbl>     <dbl>     <dbl> <chr>           <dbl>
#> 1 R01     -0.196    0.0997 -0.391    -0.000284 real             2.64
#> 2 R02     -0.329    0.0977 -0.520    -0.137    real             2.73
#> 3 R03      0.191    0.0972  0.000502  0.382    real             2.39
#> 4 R04      0.333    0.0994  0.139     0.528    real             2.29

# Expected rubric scores and category probabilities at theta = -1, 0, +1
grid <- data.frame(
  theta = c(-1, 0, 1),
  Rater = "R04",
  Criterion = "Content"
)
cbind(
  grid,
  expected = predict(fit_jml, newdata = grid, type = "response"),
  round(predict(fit_jml, newdata = grid, type = "probs"), 3)
)
#>   theta Rater Criterion expected     1     2     3     4
#> 1    -1   R04   Content 1.926038 0.312 0.469 0.199 0.020
#> 2     0   R04   Content 2.565590 0.090 0.369 0.425 0.116
#> 3     1   R04   Content 3.173333 0.014 0.153 0.479 0.354
```

### Tracing unexpected ratings back to raw rows with `augment()`

`augment(wf)` preserves the original 1-based input index in `.row_id`,
making it straightforward to pull the exact source rows for review:

``` r

obs <- augment(wf_fixed_rubric)
flagged_rows <- obs[obs$UnexpectedFlag, c(".row_id", "Person", "Rater", "Criterion", "Observed", "Expected", "StdResidual")]
flagged_rows <- flagged_rows[order(-abs(flagged_rows$StdResidual)), ]
head(flagged_rows, 5)
#> # A tibble: 5 × 7
#>   .row_id Person Rater Criterion    Observed Expected StdResidual
#>     <int> <chr>  <chr> <chr>           <dbl>    <dbl>       <dbl>
#> 1      71 P023   R02   Content             2     3.88       -5.57
#> 2     199 P007   R01   Organization        1     3.14       -2.91
#> 3     628 P004   R02   Accuracy            1     3.12       -2.85
#> 4     132 P036   R03   Content             2     3.59       -2.78
#> 5     236 P044   R01   Organization        1     3.08       -2.78
```

## 4. Programmatic estimator sensitivity and model comparisons

Because
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
returns a uniform schema across estimators, comparing your
`FACETS`-aligned `RSM` + `JML` baseline against `MML` and `CML`—or
testing `RSM` against `PCM`—takes only a few lines of idiomatic R.

### Side-by-side estimator sensitivity (`JML` vs `MML` vs `CML`)

``` r

methods <- c("JML", "MML", "CML")
fits <- lapply(methods, function(m) {
  fit_mfrm(
    ratings,
    person = "Person",
    facets = c("Rater", "Criterion"),
    score = "Score",
    model = "RSM",
    method = m
  )
})
names(fits) <- methods

# Compare fit readiness and overview across estimators
do.call(rbind, lapply(names(fits), function(m) {
  cbind(
    Estimator = m,
    glance(fits[[m]])[c("converged", "inference_status", "logLik")],
    AIC = AIC(fits[[m]]),
    BIC = BIC(fits[[m]])
  )
}))
#>   Estimator converged inference_status    logLik      AIC      BIC
#> 1       JML      TRUE            ready -820.9488 1753.898 2013.950
#> 2       MML      TRUE            ready -899.9969 1819.994 1838.706
#> 3       CML      TRUE            ready -724.4278 1464.856 1502.006

# Compare rater severity estimates (logits) across estimators
rater_est <- do.call(cbind, lapply(fits, function(f) {
  sub_f <- f$facets[f$facets$Facet == "Rater", ]
  setNames(sub_f$Estimate, sub_f$Level)
}))
round(cbind(rater_est, MaxGap = apply(rater_est, 1, function(x) diff(range(x)))), 3)
#>        JML    MML    CML MaxGap
#> R01 -0.196 -0.183 -0.183  0.013
#> R02 -0.329 -0.307 -0.308  0.021
#> R03  0.191  0.179  0.179  0.012
#> R04  0.333  0.312  0.312  0.022
```

### Nested model comparison (`RSM` vs `PCM`) and contrast tolerance sweeps

Likelihood-ratio tests via
[`anova()`](https://rdrr.io/r/stats/anova.html) require a common
likelihood basis (such as `MML` on the same retained ratings). For
signed contrasts, `summary(cmp, tolerance = ...)` re-evaluates practical
decisions against multiple tolerance bands **without refitting**:

``` r

fit_pcm_mml <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "PCM",
  step_facet = "Criterion",
  method = "MML"
)
anova(fits$MML, fit_pcm_mml)$lrt
#>    Simpler     Complex FreeParamsSimpler FreeParamsComplex df    ChiSq
#> 1 fits$MML fit_pcm_mml                10                16  6 13.50598
#>       pValue
#> 1 0.03566876

# Re-evaluate stored JML rater contrasts across candidate tolerance widths
cmp <- mfrm_contrasts(
  fits$JML,
  contrasts = list(R04_vs_R02 = c(R04 = 1, R02 = -1), R03_vs_R01 = c(R03 = 1, R01 = -1)),
  facet = "Rater",
  tolerance = 0.30
)
do.call(rbind, lapply(c(0.20, 0.30, 0.50), function(tol) {
  out <- summary(cmp, tolerance = tol)
  cbind(Tolerance = tol, out[c("Contrast", "Estimate", "Lower", "Upper", "Decision", "Interpretation")])
}))
#>   Tolerance   Contrast  Estimate    Lower     Upper Decision
#> 1       0.2 R04_vs_R02 0.6622192 0.384788 0.9396504   review
#> 2       0.2 R03_vs_R01 0.3868360 0.114894 0.6587781     hold
#> 3       0.3 R04_vs_R02 0.6622192 0.384788 0.9396504   review
#> 4       0.3 R03_vs_R01 0.3868360 0.114894 0.6587781     hold
#> 5       0.5 R04_vs_R02 0.6622192 0.384788 0.9396504     hold
#> 6       0.5 R03_vs_R01 0.3868360 0.114894 0.6587781     hold
#>         Interpretation
#> 1      Above tolerance
#> 2 Includes upper limit
#> 3      Above tolerance
#> 4 Includes upper limit
#> 5 Includes upper limit
#> 6 Includes upper limit
```

### Checking whether variable discrimination (`GMFRM`) is warranted

With the same `MML` baseline already fitted (`fits$MML`), checking
whether rater discrimination varies takes one extra call and a nested
[`anova()`](https://rdrr.io/r/stats/anova.html) test:

``` r

fit_gmfrm <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "GPCM",
  step_facet = "Common",
  slope_facet = "Rater",
  method = "MML"
)
anova(fits$MML, fit_gmfrm)$lrt
#>    Simpler   Complex FreeParamsSimpler FreeParamsComplex df     ChiSq    pValue
#> 1 fits$MML fit_gmfrm                10                13  3 0.5506458 0.9076319
tidy(fit_gmfrm, "slopes", se_type = "model")[c("term", "estimate", "std.error", "conf.low", "conf.high")]
#> # A tibble: 4 × 5
#>   term  estimate std.error conf.low conf.high
#>   <chr>    <dbl>     <dbl>    <dbl>     <dbl>
#> 1 R01      0.934     0.122    0.723      1.21
#> 2 R02      1.07      0.136    0.838      1.38
#> 3 R03      1.03      0.134    0.798      1.33
#> 4 R04      0.967     0.131    0.741      1.26
```

Here the likelihood-ratio test gives no reason to leave `RSM`. For a
full walkthrough of a panel where rater slopes genuinely
differ—including Fisher information shares, examinee score shifts,
two-family slopes, `D = 1.7` conversion, and manuscript reporting—see
[GMFRM in
Practice](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.md).

## 5. Customizing `ggplot2` outputs and paginating large panels

Every static [`plot()`](https://rdrr.io/r/graphics/plot.default.html)
method in `mfrmr` omits canvas titles and captions by default so figures
drop cleanly into manuscripts, and returns an editable `ggplot` object
when you pass `draw = FALSE`. Diagnostic context is preserved in
`attr(p, "mfrm_notes")`:

``` r

p_raters <- plot(wf_fixed_rubric, type = "raters", palette = "okabe_ito", draw = FALSE)

# Inspect methodological notes attached to the figure
attr(p_raters, "mfrm_notes")
#> [1] "Fit basis: Plug-in. Dashed vertical lines indicate Infit MnSq screening bounds [0.75, 1.25] (joint workflow flags also require |ZSTD| >= 2.0)."
#> [2] "Status is redundantly encoded via colour, point shape, and error-bar linetype. RealSE intervals use plug-in Infit MnSq."

# Add custom ggplot2 layers
p_raters +
  ggplot2::geom_hline(yintercept = 0, linetype = "dotted", colour = "#64748b") +
  ggplot2::labs(
    title = "Operational rater severity and Infit screening (RSM + JML)",
    caption = "Horizontal dotted line marks the centered rater mean (0 logits)."
  ) +
  ggplot2::theme(plot.title = ggplot2::element_text(size = 11, face = "bold"))
```

![Customized rater severity and Infit plot for example_core with
manuscript labels and a horizontal zero-logit reference
line.](r-companion_files/figure-html/custom-ggplot-1.png)

### Saving paginated figures for large rater pools

When plotting large rater pools with `type = "dff_support"` or
`type = "facet_precision"`, set `per_page` with `draw = FALSE` to
receive a plain list of `ggplot` pages sharing common axes and color
scales, then write them directly to a multi-page PDF or numbered PNG
files:

``` r

pages <- plot(wf_fixed_rubric, type = "facet_precision", facet = "Rater",
              per_page = 2, draw = FALSE)

grDevices::pdf("rater-precision-pages.pdf", width = 8, height = 4.5)
for (p in pages) print(p)
grDevices::dev.off()
```

## 6. Reproducible scripts: readiness gates, batch reports, and frozen bundles

### 1. Gate automated pipelines on `readiness$ready`

Optimizer convergence (`converged == TRUE`) does not guarantee valid
intervals if a design has a rank deficit, likelihood boundary, or
quadrature instability. In automated scripts, always check
`readiness$ready` before exporting inferential tables:

``` r

check_readiness <- function(wf) {
  rd <- summary(wf)$readiness
  if (!isTRUE(rd$ready)) {
    warning("Intervals withheld; inspect reason codes: ",
            paste(rd$reason_codes, collapse = ", "), call. = FALSE)
  }
  rd
}

check_readiness(wf_fixed_rubric)[c("ready", "status", "reason_codes")]
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> character(0)
```

### 2. Batch-generate summary and per-rater HTML reports

[`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
accepts a `rater` argument to produce focused individual feedback sheets
alongside the panel-wide summary:

``` r

out_dir <- "reports"
dir.create(out_dir, showWarnings = FALSE)

render_mfrm_report(
  wf_fixed_rubric,
  file = file.path(out_dir, "panel-summary.html"),
  format = "html"
)

rater_ids <- unique(ratings$Rater)
invisible(lapply(rater_ids, function(r) {
  render_mfrm_report(
    wf_fixed_rubric,
    rater = r,
    file = file.path(out_dir, sprintf("feedback-%s.html", r)),
    format = "html"
  )
}))
```

### 3. Freeze an `MML` calibration for scoring new examinees

When operational scoring must hold rater and rubric parameters fixed
across incoming batches of examinees, freeze a ready `MML` calibration
into a versioned
[`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
and score new rows reproducibly with
[`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md):

``` r

bundle <- mfrm_calibration_bundle(fits$MML, version = "writing-pilot-2026")
new_batch <- data.frame(
  Person    = rep(c("NEW01", "NEW02"), each = 4),
  Rater     = rep(c("R01", "R04"), each = 4),
  Criterion = rep(c("Accuracy", "Content", "Language", "Organization"), times = 2),
  Score     = c(3L, 4L, 3L, 3L, 2L, 3L, 2L, 2L)
)
scored <- score_mfrm_bundle(bundle, new_batch, cut_scores = 0)
scored$scores[, c("Person", "Estimate", "SE", "Status", "Category")]
#>   Person    Estimate        SE    Status Category
#> 1  NEW01  0.90187531 0.6789989 converged        2
#> 2  NEW02 -0.04460386 0.6063537 converged        1
```

### 4. Saving and reloading fitted objects (`saveRDS()`)

Save full workflow or fit objects with
[`saveRDS()`](https://rdrr.io/r/base/readRDS.html) whenever you need
exact double-precision reanalysis (decimal CSV exports can alter
borderline `Infit` classifications near a threshold). When reloading
objects created in earlier `mfrmr` versions, inspect
`summary(obj)$readiness` and `summary(obj)$screening`: current methods
preserve descriptive counts while explicitly withholding inference if
newly added quadrature, separation, or matching-plan checks were not
recorded at fit time—in which case refit from the original ratings.

## Where to go next

- **[Choosing an Estimator: JML, MML, CML, and Jeffreys-Penalized
  JML](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)**:
  Visual comparisons across short vs. long panels and extreme scores,
  plus a scenario-by-scenario decision guide.
- **[Anchoring, Wave Linking, and Rater
  Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md)**:
  Link cohorts with stable anchors, screen drift with mean vs. median
  alignment, audit benchmark scripts, and model Markov rater drift.
- **[GMFRM in Practice: Modeling Rater and Criterion
  Discrimination](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.md)**:
  Decide when to move from `RSM`/`PCM` to `GMFRM`, read discrimination
  slopes and Fisher information, handle two-family slopes, and report
  `D = 1.7` conversions.
- **[Cut-Score Accuracy & Second
  Scoring](https://ryuya-dot-com.github.io/mfrmr/articles/cut-scores-and-rescoring.md)**
  and **[Two-Occasion
  Change](https://ryuya-dot-com.github.io/mfrmr/articles/two-occasion-change.md)**:
  Forecast targeted second-scoring gains, compare latent precision
  beside D-study reliability, and test baseline-to-follow-up training
  shifts.
- **[Troubleshooting
  Readiness](https://ryuya-dot-com.github.io/mfrmr/articles/troubleshooting-readiness.md)**
  and **[Simulation & Batch
  Estimation](https://ryuya-dot-com.github.io/mfrmr/articles/simulation-and-batch.md)**:
  Look up `reason_codes` when inference is withheld, and run
  multi-threaded C++ Monte Carlo studies with full coverage
  denominators.
- **[Rater Diagnostics, FACETS Alignment, and
  Subscores](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md)**:
  Exact correspondence to `FACETS` Tables 4, 6, 7, 13, and 14,
  compression vs halo checks, and domain subscores.
- **[Applied
  Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)**:
  Two-group DFF screening
  ([`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)),
  confounded split panels, leave-one-out bundle checks, random testlets,
  and multi-threaded
  [`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md).
- **[Generalizability and Decision
  Studies](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md)**:
  Fixed vs random facets, weighted rubrics, and D-study precision
  planning.
- **[Models, Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)**:
  Complete mathematical specifications and standard error derivations.
