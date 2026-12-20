# Plot End-to-End Many-Facet Measurement, Generalizability, and Rater Diagnostics

Produces clean, publication-ready, color-vision-safe `ggplot2` figures
from a
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
workflow object. Every multi-group aesthetic pairs `colour`
(`"okabe_ito"`, `"viridis"`, or `"monochrome"`) with distinct point
`shape` and `linetype` encodings. Page and selection counts can appear
even when notes are hidden. Use `draw = FALSE` to edit a static plot
before printing it. Interpretation notes remain available in
`attr(p, "mfrm_notes")`.

## Usage

``` r
# S3 method for class 'tidymfrm'
plot(
  x,
  type = c("wright", "raters", "steps", "category_curves", "dstudy", "persons",
    "person_fit", "residual_qq", "slopes", "drift", "qc", "dashboard", "dstudy_frontier",
    "gstudy", "pathway", "fit_sensitivity", "cut_sensitivity", "facet_precision",
    "dff_support"),
  palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11,
  draw = TRUE,
  ...,
  newdata = NULL, interactive = FALSE, show_notes = FALSE
)
```

## Arguments

- x :

  A `tidymfrm` object.

- type :

  Plot type:

  - `"pathway"`: Facet measures against Infit or Outfit. Pass
    `fit_statistic = "both"` for two panels, `fit_method = "both"` on
    MML fits to connect plug-in and posterior
    ([`TAM::msq.itemfit`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html))
    MnSq per element, `reference_bands = list(c(0.50, 1.50))` for
    secondary reference lines, and `facet = "Rater"` to select raters.

  - `"wright"`: Leftward person histogram, density or frequency stars,
    facet locations and steps. Pass
    `person_display = "stars", persons_per_star = 3, yardstick = 2` for
    two rows per logit. The right-hand Fair average ruler accepts a
    `reference_plan`. See
    [`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
    for its reference conditions and bin boundaries.

  - `"raters"`: Rater measures against Infit (default), Outfit or both.
    After diagnosis the default shows the workflow's Infit and severity
    flags. Choose `fit_statistic = "outfit"` or `"both"` for
    statistic-specific screens using the stored calculation method, MnSq
    bounds and ZSTD limit, unless overridden. A joint flag requires MnSq
    outside the bounds and absolute ZSTD at least as large as the limit.
    This selection does not change the workflow's rater table. With
    `fit_method = "both"` on MML fits the symbols distinguish the two
    calculation methods. See
    [`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
    for missing values and interval bars.

  - `"fit_sensitivity"`: Flagged-element counts across the primary and
    comparison ranges. Set `reference_bands` for custom limits or
    `half_widths` for the symmetric MnSq and ZSTD curve. See
    [`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md).

  - `"cut_sensitivity"`: Candidate pass rate (`Fair(M) >= Cut`) and 90%
    borderline examinee counts (`ModelSE` vs `RealSE`) across candidate
    `Fair(M)` cutoffs.

  - `"steps"` / `"category_curves"`: Category characteristic curves
    (CCCs) and Andrich step thresholds.

  - `"dff_support"` displays person counts and score frequencies by
    rater and group after DFF diagnosis. Pass `level` to select raters
    and `top_n` to limit the number of raters (default 25 without
    paging). See
    [`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
    for definitions.

  - `"facet_precision"`: After measurement and G-study steps, show
    Henderson variance components (squared score units) and facet
    locations (logits) on independent axes. Supply `facet` to filter
    locations, `level` for both intervals (default 0.95) and `se_type`
    for locations (`"model"`, `"real"` or MML `"sandwich"`). Open points
    have no interval. Inspect `p$data` for status, raw estimates and
    G-study roles. A fixed rubric may have freely estimated locations.
    The two analyses can use different data or weights. For
    within-person random blocks see
    [`plot.mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md).

  - `"dstudy"`: D-Study generalizability (\\G\\) and dependability
    (\\\Phi\\) curves across sample sizes.

  - `"dstudy_frontier"`: Best point projection achievable at or below
    each evaluated rating count, with separate G and Phi targets.

  - `"gstudy"`: Observed-plan coefficients by subscore and for the
    weighted composite.

  - `"persons"`: Person logit ability vs rubric-scale `Fair(M)` with 95%
    `Real SE` intervals and cut-score lines.

  - `"person_fit"`: Person Outfit against the reported person-fit index
    (\\l_z^\*\\ or \\l_z\\).

  - `"residual_qq"`: Normal Q-Q plot of standardized Pearson observation
    residuals.

  - `"slopes"`: Forest plot of GPCM discrimination slopes
    (`model = "GPCM"`).

  - `"drift"`: Dynamic Markov rater severity trajectories across rating
    waves (`occasion`).

  - `"qc"`: Four-panel model quality-control summary.

  - `"dashboard"`: Four-panel workflow overview combining `"wright"`,
    `"raters"`, `"steps"`, and `"dstudy"` (or `"persons"`). The rater
    panel accepts the same `fit_statistic`, `fit_method`, `mnsq_range`,
    `zstd_limit` and `reference_bands` options.

- palette :

  DFF support and paged plots default to `"viridis"`. Other plots use
  `"okabe_ito"` (default), `"viridis"`, or `"monochrome"` (strict
  `R == G == B` grayscale with distinct shapes and linetypes).

- base_size :

  Base font size in pts (default `11`).

- draw :

  Logical; if `TRUE` (default), renders on the active graphics device;
  if `FALSE`, returns the `ggplot` (or dashboard) without drawing.

- ... :

  For `"dff_support"` and `"facet_precision"`, use `per_page` for the
  number of levels per page, `page` to select a single page and
  `ask = FALSE` to print without pausing. See
  [`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  for selection and scale rules. Additional arguments passed to
  underlying
  [`graphics::plot()`](https://rdrr.io/r/graphics/plot.default.html)
  methods.

- interactive :

  Return an optional Plotly widget for Wright maps, category curves,
  raters, pathways and fit sensitivity.

- show_notes :

  Logical; if `TRUE`, displays `attr(p, "mfrm_notes")` as a caption on
  each plot or below a Plotly widget.

- newdata :

  For Wright maps, one calibrated context for adjacent-category
  crossings. For `type = "category_curves"` or `"steps"`, a data frame
  with all model facet columns and one row per rating context. With
  GPCM, the default is the first retained context. Predictions span
  ability -4 to 4.

## Value

Multiple pages return a printable list of plots. Use `draw = FALSE` to
obtain that list invisibly without opening a device. Interactive calls
return a Plotly widget with plot notes. Static calls return a `ggplot`
object (with `attr(, "mfrm_notes")`), or for `type = "dashboard"`, a
`tidymfrm_dashboard` named list of four `ggplot` panels.

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
ratings <- load_mfrmr_data(saved$dataset)
wf <- mfrm_workflow(ratings, "Person", c("Rater", "Criterion"), "Score",
                    fit = saved$fit) |>
  step_mfrm_diagnose()
p_wright <- plot(wf, type = "wright", palette = "okabe_ito", draw = FALSE)
p_vir <- plot(wf, type = "raters", palette = "viridis", draw = FALSE)
p_both <- plot(wf, type = "raters", fit_statistic = "both", draw = FALSE)
p_mono <- plot(wf, type = "steps", palette = "monochrome", draw = FALSE)
planned <- step_mfrm_gtheory(wf, g_facet_roles = c(Rater = "random", Criterion = "fixed"))
plot(planned, type = "facet_precision", facet = "Rater", draw = FALSE)

attr(p_wright, "mfrm_notes")
#> [1] "Step offsets are adjacent-category parameters relative to the element location."                   
#> [2] "Fair average is the expected rating at this person ability with facets at their calibration means."
#> [3] "Distribution of finite JML person estimates (48 of 48)."                                           
p_wright + ggplot2::labs(title = "Writing assessment", caption = "First session")
```
