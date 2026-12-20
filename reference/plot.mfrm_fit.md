# Color-Vision-Safe ggplot2 Visualizations for Many-Facet Models and Diagnostics

Default ggplot2 [`plot()`](https://rdrr.io/r/graphics/plot.default.html)
methods for fitted MFRM models, diagnostics, G/D-Studies, pairwise
`RajuSA-Welch` bias tables, DFF screens, test information curves, and
rater drift trajectories. Every multi-group aesthetic pairs color
(`"okabe_ito"`, `"viridis"`, or strict `R == G == B` `"monochrome"`)
with distinct point `shape` and `linetype` encodings. Page and selection
counts can appear even when notes are hidden. Interpretation notes
remain available in `attr(p, "mfrm_notes")`.

## Usage

``` r
# S3 method for class 'mfrm_bias'
plot(
  x, type = c("forest", "pairwise"), top_n = 20L,
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

# S3 method for class 'mfrm_diagnostics'
plot(
  x, facet = NULL, palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11, ..., type = c("pathway", "residual_pca", "fit_sensitivity"),
  show_notes = FALSE)

# S3 method for class 'mfrm_dff'
plot(
  x, top_n = 25L, palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11, ..., type = c("contrast", "support"), level = NULL,
  show_notes = FALSE, per_page = NULL, page = NULL, ask = TRUE)

# S3 method for class 'mfrm_drift'
plot(
  x, type = c("trajectory", "contrasts"),
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

# S3 method for class 'mfrm_fit'
plot(
  x,
  type = c("wright", "pathway", "steps", "category_curves", "persons",
    "raters", "person_fit", "residual_qq", "slopes", "qc",
    "fit_sensitivity", "cut_sensitivity"),
  palette = c("okabe_ito", "viridis", "monochrome"), facet = NULL,
  base_size = 11, ..., fit_statistic = c("infit", "outfit", "both"),
  interactive = FALSE, show_notes = FALSE)

# S3 method for class 'mfrm_gtheory'
plot(
  x, type = NULL,
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

# S3 method for class 'mfrm_information'
plot(
  x, type = c("information", "ccc", "level_information"),
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

# S3 method for class 'mfrm_testlet'
plot(
  x, type = "facet_precision", facet = NULL,
  palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11, ..., level = 0.95,
  se_type = c("model", "sandwich"), show_notes = FALSE,
  per_page = NULL, page = NULL, ask = TRUE)

# S3 method for class 'mfrm_multivariate_d_study'
plot(
  x, palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)
```

## Arguments

- per_page :

  Positive integer number of DFF levels or facet locations per page. The
  default `NULL` returns a single plot.

- page :

  Optional one-based page number. Requires `per_page`. A single page
  keeps the scales of the complete selection.

- ask :

  Logical. When printing multiple pages, prompt between pages on an
  interactive graphics device. Set `FALSE` for continuous output. There
  is no prompt for file devices, noninteractive sessions or knitr.

- level :

  For DFF support, optional element labels in display order. For testlet
  variance and location intervals, the confidence level.

- se_type :

  Model or person-clustered sandwich standard errors for testlet plots.

- interactive :

  For fits, return a Plotly widget for Wright maps, category curves,
  raters, pathways or fit sensitivity. Requires the optional plotly
  package. The widget includes the plot notes.

- show_notes :

  Logical; if `TRUE`, displays `attr(p, "mfrm_notes")` as a caption or
  below a Plotly widget.

- fit_statistic :

  Horizontal mean-square statistic for pathway and rater plots. Use
  `"both"` for separate Infit and Outfit panels on the same scale.

- x :

  An mfrmr model, diagnostic, bias, DFF, information, drift, G/D-Study
  object.

- type :

  Character string selecting the visualization panel: for DFF,
  `"contrast"` (default) or `"support"`, as described in
  [`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md);
  for diagnostic objects, `"pathway"`, `"residual_pca"` (first residual
  contrast), or `"fit_sensitivity"`; for fitted models, `"wright"`,
  `"pathway"`, `"steps"`, `"category_curves"`, `"persons"`, `"raters"`,
  `"person_fit"`, `"residual_qq"`, `"slopes"` (GPCM), `"qc"`,
  `"fit_sensitivity"` (flagged counts across MnSq ranges), or
  `"cut_sensitivity"` (pass rate and 90% borderline counts across
  candidate `Fair(M)` cutoffs); for G-Studies, `"dstudy"` or
  `"variance"` (`NULL` chooses D-Study for Henderson and component
  variance for ANOVA/MINQUE); for bias, `"forest"` or `"pairwise"`; for
  information, `"information"`, `"level_information"` or `"ccc"`; for
  drift, `"trajectory"` or `"contrasts"`.

- top_n :

  Maximum number of ranked bias cells or DFF elements to display. With
  `per_page`, the default cap of 25 is lifted. An explicit `top_n`
  limits the whole selection before splitting it into pages. DFF support
  shows the first elements in the selected or saved order, including
  exclusions.

- palette :

  DFF and paged plots default to `"viridis"`. Available palettes are
  `"okabe_ito"` (default for other plots), `"viridis"`, or strict
  `"monochrome"` grayscale.

- base_size :

  Base font size in points (default `11`).

- ... :

  Additional plotting options.

- facet :

  Optional facet name filter for pathway plots, rater diagnostics and
  testlet locations.

## Value

Multiple pages return a printable `mfrm_plot_pages` list of editable
plots. Use `plots[[2]]` to access the second. A single page returns a
`ggplot` object. Other plots return a `ggplot` object or, for fits with
`interactive = TRUE`, a Plotly widget with diagnostic and scale notes
attached in `attr(p, "mfrm_notes")`.

## Details

For a fit using `step_formula`, residual diagnostics and pass rates
require a valid step calibration. If that calibration fails,
`type = "residual_qq"` and `type = "cut_sensitivity"` stop with the
reason. Inspect
[`mfrm_step_thresholds`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
for details.

**Large panels.** With `per_page`, the DFF support plot keeps both
groups together and uses the same score-count colours across pages.
Contrast plots rank eligible elements by absolute contrast and share one
horizontal scale. Paging does not refit models or change multiplicity
adjustments. Precision plots repeat all variance components while paging
the selected locations. Paged plots default to viridis. Page captions
show the displayed range. A single DFF plot also reports a reduced
selection.

Assign the result to inspect or save individual plots. Print it to
display all pages. In an interactive session press Return to advance.
For a multipage PDF, open a PDF device, print the result and close the
device.

For a
[`fit_mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
result, `type = "facet_precision"` shows between-person and nested block
variances (squared logits) alongside calibrated facet locations
(logits). `facet` filters only the locations. The Wald lower bound for a
variance is clamped at zero. Open points have no interval. The status
distinguishes constraints, zero variances, upper search limits and
withheld inference. For each testlet stage, `p$data` reports `Blocks`,
`RepeatedBlocks` and `AtMinimum`. When some blocks contain a single
rating, the label reports the number with multiple ratings out of the
total. The displayed counts refer to persons and within-person blocks. A
block defined by rater within person captures shared local shifts. A
crossed random rater effect would instead be shared across persons. For
observed-score variance components, see
[`plot.tidymfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.tidymfrm.md).

To customize a static plot, add
[`ggplot2::labs()`](https://ggplot2.tidyverse.org/reference/labs.html)
and
[`ggplot2::theme()`](https://ggplot2.tidyverse.org/reference/theme.html)
to the returned object. If colour, shape and linetype encode the same
variable, give them the same title in `labs()` to keep a single legend.
Use `NULL` for each mapped title to keep the keys without a heading. For
an interactive figure, convert the edited plot with
[`plotly::ggplotly()`](https://rdrr.io/pkg/plotly/man/ggplotly.html) or
modify the widget returned by `interactive = TRUE` with
`plotly::layout()`. The axis labels, keys and data labels are
independent of `show_notes`.

For `"raters"` and `"pathway"`, a point requires a finite measure and
the selected mean square. With `fit_statistic = "both"`, each statistic
uses its own available rows. If only one has data, the other panel
remains empty. The plotted rows in `p$data` carry the matching `FitMnSq`
and `FitZSTD`. Missing ZSTD does not remove a finite point. If an
explicit joint screen is requested, an outside MnSq with unavailable
ZSTD has a separate status. With `fit_method = "both"` on an MML fit,
the symbols identify the methods and a segment connects each available
pair. Error bars use the plug-in Real SE when available, including on
posterior plots. Fixed measures have no estimated interval. Review the
notes when the fit is not ready for screening.

For diagnostic objects, `type = "residual_pca"` displays first-component
loadings. With a usable simulation reference from
[`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
the notes give the observed eigenvalue, the upper 95% reference limit,
and the number of usable refits out of all attempts.

Pass `by` to
[`compute_information`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)
for a `"level_information"` panel per item, rater or other facet level.
With `by`, `"ccc"` plots the corresponding category probabilities at
calibrated locations. Without it, `"ccc"` plots reference curves for
each set of steps at zero facet locations, except that two-facet step
models use each observed pair's fitted location and discrimination. For
these fits `plot(fit, type = "category_curves")` uses the observed pairs
by default. Supply both facet columns in `newdata` to select specific
pairs.

Bias forests show individual, unadjusted 95% intervals. Local cells use
their reported t degrees of freedom, pairwise contrasts use the selected
Welch df, and joint interactions use a normal Wald interval. The
screening legend uses the selected p-value adjustment. A finite point
can have an unavailable interval. The notes give the direction of a
positive target measure. A message reports omitted estimates or
unavailable inference. If there are no points to draw, the plot is empty
and the notes explain why.

The Wright map shows finite person ability estimates, including
shrinkage when EAP scoring is used. The histogram and optional
`person_display = "density"` extend left from zero. In
`person_display = "stars"`, each asterisk represents `persons_per_star`
people (default 3). For example, `** +2` represents eight people. Empty
bins are blank. Large tallies use a multiplier. Facet column signs in
star and yardstick displays give the sign of the fitted facet in the
predictor.

Set an equal bin width in logits with `binwidth`, or pass
`yardstick = 4` for four ruler rows per logit. With a yardstick, count
rows are centred on multiples of the row spacing around zero, and
halfway values join the higher row. Density uses the ruler without
binning. `yardstick = list(lines = 4, range = c(-3, 3))` also sets the
visible logit window. The reported N includes all finite estimates,
including those outside this window. Finite extreme estimates keep their
locations. The frequency symbols and vertical spacing follow conventions
described in the FACETS manual
([Vertical](https://www.winsteps.com/facetman64/vertical.htm) and
[Yardstick](https://www.winsteps.com/facetman64/yardstick.htm)). The
default step column shows relative offsets. For adjacent-category
crossings on the ability scale, pass one calibrated rating context as
`newdata`, with every fitted base facet. When inference is unavailable
these conditional crossings are withheld. For `type = "category_curves"`
or `"steps"`, supply one row per context in `newdata` to plot
conditional category probabilities on the ability scale.

Read horizontally from person ability to the right-hand Fair average
ruler for the model-expected rating on the original rubric. Short lines
connect displaced element labels to their actual measures. Score ticks
are placed by inverting the fitted mean rating in the displayed logit
window. They are point predictions.

By default, other facets are at their calibration means, including
fitted interaction locations. GMFRM uses the observation-weighted
geometric mean discrimination. With shared steps this is person Fair(M).
With multiple step groups the ruler pools their frequencies across all
retained rating weights; persons assigned a different mix can have a
different individual Fair(M). With `reference_plan`, the ruler instead
uses the weighted expected rating for those exact facet combinations, as
in
[`fair_average_table`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md).
`newdata` selects the adjacent-category crossings independently. Set
`fair_average = FALSE` to hide the ruler. When calibration requires
review or the displayed range has no resolvable score ticks, the reason
appears in `attr(p, "mfrm_notes")`. For ggplot and Plotly, the displayed
`FairAverage` and `Logit` pairs are in `attr(p, "mfrm_fair_average")`,
with the step weights or the normalized reference plan attached.

Wright maps and quality-control plots omit unidentified step estimates.
The `"steps"` and `"category_curves"` panels omit any ladder with an
unidentified supported transition. The names of affected ladders appear
in `attr(p, "mfrm_notes")`, including for saved fits. In fit sensitivity
plots the default compares the primary interval with 0.70 to 1.30 and
0.50 to 1.50 on the selected basis. The primary interval is 0.70 to 1.30
until a diagnostic range is set. A plot's `mnsq_range` overrides the
stored diagnostic range. Supply `reference_bands` for other intervals,
including asymmetric limits. Either Infit or Outfit may establish a
flag. Select `fit_statistic = "infit"` or `"outfit"` for one statistic.
The table in `attr(p, "sensitivity_table")` gives direction counts and
their evaluable denominators (`TotalElements`). An element can
contribute to both directions. `OutsideCount` counts it once and
`OutsideEvaluated` gives the denominator for that combined result.
`MissingStatisticCount` counts elements with a nonfinite value for any
selected statistic, even when the calibration withholds screening.
Unready fits contribute no evaluable elements. To display the symmetric
curve comparing one MnSq and the joint MnSq and ZSTD rule, supply
`half_widths` or `zstd_limit`.

The `"persons"` plot retains finite ability and Fair(M) pairs. A missing
or nonfinite Infit is labelled as unavailable, separately from the bands
at or below and above 1.30. A point without a usable Real SE has no
interval bar. In `"qc"`, facet Infit and person Outfit use separate sets
of finite values. The person panel requires finite ability and Outfit,
regardless of Infit. Empty panels retain their positions. Check
`attr(p, "mfrm_notes")` for the numbers plotted.

The `"person_fit"` panel plots Outfit against the reported person-fit
index from
[`compute_person_fit_indices()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_person_fit_indices.md):
conditional \\l_z^\*\\ when available, otherwise \\l_z\\. Its two-sided
flags agree with [`summary()`](https://rdrr.io/r/base/summary.html) of
that result. These are screening references, not calibrated significance
tests.

For unified-engine fits, slope bars use the same log-scale 95 percent
model intervals as `confint(x, component = "slopes")`. Person and facet
diagnostic bars use descriptive Real-SE intervals. For `mfrm_drift`
objects, `type = "contrasts"` displays wave-vs-baseline severity changes
with 95 percent total-SE intervals when `checks$NumericalReady` is
`TRUE`. When a calibration or drift fit fails numerical readiness,
interval bars are withheld while finite descriptive points are retained;
`attr(p, "mfrm_notes")` records the reasons. Neither visible bars nor a
ready status establish nominal finite-sample coverage.

## Examples

``` r
# Saved JML calibration of example_core; see fit_mfrm() for estimation.
saved <- readRDS(system.file("examples", "core-jml.rds", package = "mfrmr"))
fit <- saved$fit
p1 <- plot(fit, type = "wright", palette = "okabe_ito")
p2 <- plot(fit, type = "category_curves", palette = "viridis")
p2 + ggplot2::labs(colour = "Score", shape = "Score", linetype = "Score")

p3 <- plot(fit, type = "residual_qq", palette = "monochrome")
attr(p1, "mfrm_notes")
#> [1] "Step offsets are adjacent-category parameters relative to the element location."                   
#> [2] "Fair average is the expected rating at this person ability with facets at their calibration means."
#> [3] "Distribution of finite JML person estimates (48 of 48)."                                           
p1 + ggplot2::labs(title = "Writing assessment", subtitle = "First session",
                   caption = "All raters") + ggplot2::theme(legend.position = "bottom")

plot(fit, type = "wright", show_notes = TRUE)

ruler <- plot(fit, type = "wright", person_display = "stars", yardstick = 2)
attr(ruler, "mfrm_fair_average")
#>   FairAverage       Logit      Reference
#> 1         1.5 -1.77920584 Person Fair(M)
#> 2         2.0 -0.79420289 Person Fair(M)
#> 3         2.5 -0.01790493 Person Fair(M)
#> 4         3.0  0.77223084 Person Fair(M)
#> 5         3.5  1.79319149 Person Fair(M)
plot(fit, type = "wright", newdata = data.frame(Rater = "R04", Criterion = "Content"))

if (interactive() && requireNamespace("plotly", quietly = TRUE))
  plot(fit, type = "category_curves", interactive = TRUE)
```
