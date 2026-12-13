# Visualization and Diagnostic Gallery

Every [`plot()`](https://rdrr.io/r/graphics/plot.default.html) method in
`mfrmr` returns an editable `ggplot2` object (or an interactive `plotly`
widget when `interactive = TRUE` is requested on supported views) using
color-vision-safe palettes (`"okabe_ito"`, `"viridis"`, or strict
grayscale `"monochrome"`) paired with redundant point shapes and line
types. Figures omit automatic canvas titles and captions by default so
they drop cleanly into manuscripts, storing methodological notes in
`attr(p, "mfrm_notes")`.

## Assignment connectivity by person and by response

Before fitting a measurement model, inspect how raters connect through
shared examinees (`unit = "person"`) and through identical scripts or
recordings (`unit = "response"`). Diamond nodes identify single bridge
units (`$bridges`) whose removal would split a connected rater
component.

``` r

library(mfrmr)

assignments <- data.frame(
  Writer = c("p1", "p1", "p2", "p2", "p3"),
  Rater  = c("A",  "B",  "B",  "C",  "C"),
  Essay  = c("1",  "1",  "1",  "2",  "1"),
  Score  = c(0,    1,    2,    1,    0)
)
links <- check_mfrm_connectivity(
  assignments, "Writer", "Rater", "Score", response_id = "Essay"
)

plot(links, unit = "person")
```

![Two bipartite assignment graphs for five ratings. Under person-level
grouping all three raters form one component bridged by diamond node p2;
under response-level grouping rater C separates into a second
component.](visual-gallery_files/figure-html/connectivity-plots-1.png)

``` r

plot(links, unit = "response")
```

![Two bipartite assignment graphs for five ratings. Under person-level
grouping all three raters form one component bridged by diamond node p2;
under response-level grouping rater C separates into a second
component.](visual-gallery_files/figure-html/connectivity-plots-2.png)

## Wright map and FACETS-style star ruler

On a calibrated `mfrm_fit` or `tidymfrm` workflow object,
`plot(..., type = "wright")` places examinee abilities (`+Person`),
rater severities (`-Rater`), criterion difficulties (`-Criterion`),
category threshold offsets, and the `Fair average` expected rubric score
on one vertical logit axis.

``` r

op <- load_mfrmr_data("example_operational")
wf_op <- mfrm_analysis(op, person = "Person", facets = c("Rater", "Criterion"), score = "Score")

wright_gg <- plot(wf_op$fit, type = "wright", palette = "okabe_ito")
wright_gg
```

![Wright map for example_operational with a leftward histogram of 48
person abilities alongside six raters, three rubric criteria, shared
step offsets, and the Fair Average expected score
ruler.](visual-gallery_files/figure-html/wright-histogram-1.png)

To match `FACETS` Table 6 frequency rulers across sessions, request
`person_display = "stars"` with an explicit `yardstick` (lines per logit
and fixed range):

``` r

plot(
  wf_op$fit,
  type = "wright",
  person_display = "stars",
  persons_per_star = 3,
  yardstick = list(lines = 2, range = c(-2.5, 2.5))
)
```

![Wright map using FACETS-style star tallies on a fixed minus 2.5 to
plus 2.5 logit ruler with two rows per logit and three examinees per
star.](visual-gallery_files/figure-html/wright-stars-1.png)

## Rater severity, fit screening, and quality-control panels

In a diagnosed workflow, `plot(wf, type = "raters")` displays calibrated
rater locations with 95% intervals alongside `Infit` mean-square
screening status (`[0.70, 1.30]` default band). Pass `type = "qc"` on a
fitted model for a four-panel overview of rater fit, person `Outfit`,
category usage, and standardized residuals.

``` r

rater_gg <- plot(wf_op, type = "raters", palette = "okabe_ito")
```

![Rater diagnostic plot and four-panel quality-control summary for
example_operational showing rater severities from R01 to R06 and
unflagged Infit and Outfit mean
squares.](visual-gallery_files/figure-html/rater-and-qc-1.png)

``` r

rater_gg
```

![Rater diagnostic plot and four-panel quality-control summary for
example_operational showing rater severities from R01 to R06 and
unflagged Infit and Outfit mean
squares.](visual-gallery_files/figure-html/rater-and-qc-2.png)

``` r


plot(wf_op$fit, type = "qc", palette = "okabe_ito")
```

![Rater diagnostic plot and four-panel quality-control summary for
example_operational showing rater severities from R01 to R06 and
unflagged Infit and Outfit mean
squares.](visual-gallery_files/figure-html/rater-and-qc-3.png)

## Interactive RSM, PCM, and GPCM category probability explorer

Use the interactive explorer below to compare how criterion difficulty
($`\delta`$), step spacing, and relative discrimination slope ($`a`$)
alter adjacent-category probabilities on a shared `-4` to `+4` logit
person-ability axis. Under `RSM`, Criterion B inherits Criterion A’s
step spacing with unit slopes; under `PCM`, each criterion uses its own
spacing; under `GPCM`, slopes vary with geometric mean fixed at `1.0`
($`a_B = 1 / a_A`$).

RSM PCM GPCM

Reset

Criterion A

![](data:image/svg+xml;base64,PHN2ZyB2aWV3Ym94PSIwIDAgMzM2IDIwMiIgcm9sZT0iaW1nIiBhcmlhLWxhYmVsPSJDYXRlZ29yeSBwcm9iYWJpbGl0eSBjdXJ2ZXMgZm9yIGNyaXRlcmlvbiBBIj48L3N2Zz4=)

Difficulty (δ)

Threshold spacing

Relative slope (a)

Criterion B

![](data:image/svg+xml;base64,PHN2ZyB2aWV3Ym94PSIwIDAgMzM2IDIwMiIgcm9sZT0iaW1nIiBhcmlhLWxhYmVsPSJDYXRlZ29yeSBwcm9iYWJpbGl0eSBjdXJ2ZXMgZm9yIGNyaXRlcmlvbiBCIj48L3N2Zz4=)

Difficulty (δ)

Threshold spacing

Relative slope (a)

Score 1 Score 2 Score 3 Score 4 Threshold crossings (1\|2, 2\|3 = δ,
3\|4)

**Difficulty (δ):** shifts all curves left (easier) or right (harder).
**Threshold spacing:** widens or narrows middle scores (2 & 3).
**Relative slope (a):** changes steepness without moving the crossings.
In GPCM, B = 1/A keeps the geometric mean at one.

## Fitted category curves, discrimination slopes, and conditional information

For an estimated `GPCM` (`GMFRM`), `type = "slopes"` plots facet
discrimination estimates relative to `1.0`, and
`type = "category_curves"` evaluates conditional score probabilities
across $`\theta`$ for specified `newdata` contexts:

``` r

gpcm <- readRDS(system.file("examples", "measurement-fits.rds", package = "mfrmr"))$gpcm

plot(gpcm, type = "slopes", palette = "okabe_ito")
```

![Estimated discrimination slopes and conditional four-category
probability curves for R01 and R04 on Content under a fitted
GMFRM.](visual-gallery_files/figure-html/gpcm-slopes-curves-1.png)

``` r


curve_gg <- plot(
  gpcm,
  type = "category_curves",
  newdata = data.frame(Rater = c("R01", "R04"), Criterion = "Content"),
  palette = "okabe_ito"
)
curve_gg
```

![Estimated discrimination slopes and conditional four-category
probability curves for R01 and R04 on Content under a fitted
GMFRM.](visual-gallery_files/figure-html/gpcm-slopes-curves-2.png)

[`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)
decomposes latent-scale Fisher test information across levels of a
chosen facet, showing where along the ability continuum each rater or
item concentrates precision:

``` r

info <- compute_information(wf_op$fit, theta_range = c(-3, 3), theta_points = 61L, by = "Rater")
plot(info, type = "level_information", palette = "okabe_ito")
```

![Rater-specific conditional Fisher information curves across minus 3 to
plus 3 logits for the six operational
raters.](visual-gallery_files/figure-html/rater-information-1.png)

## Local rater-by-criterion bias and residual PCA

[`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
tests each rater-by-criterion cell for localized severity shifts given
the main calibration (`FACETS` Table 13). `plot(bias, type = "forest")`
displays signed `BiasSize` estimates and 95% *t* intervals ordered by
magnitude:

``` r

fit_bias <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
bias <- estimate_bias(fit_bias, interaction_facets = c("Rater", "Criterion"))
plot(bias, type = "forest", palette = "okabe_ito")
```

![Forest plot of 16 rater-by-criterion local bias estimates in logits
with 95 percent intervals, highlighting R04 on Accuracy at plus 1.10
logits.](visual-gallery_files/figure-html/bias-forest-1.png)

To compare observed residual structure against parametric draws under
the same incomplete assignment, supply `pca_reps` to
[`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
on an additive `MML` calibration:

``` r

pc <- diagnose_mfrm(
  wf_op$fit,
  pca_reps = 99L,
  pca_seed = 11L,
  rater_facet = "Rater",
  criterion_facet = "Criterion"
)
#> Warning: Some residual PCAs were unavailable. See pca_reference for usable
#> counts and reasons.
plot(pc, type = "residual_pca", facet = "Criterion", palette = "okabe_ito")
```

![Criterion residual principal-component loadings and simulated
reference eigenvalue comparison under the observed operational
assignment.](visual-gallery_files/figure-html/residual-pca-1.png)

## D-study dependability projections and equal-workload frontier

Observed-score `G-Study` and `D-Study` graphics project generalizability
(`G`) and absolute dependability (`Phi`) across candidate numbers of
raters and rubric criteria without requiring a latent-trait fit.
`type = "dstudy_frontier"` plots candidate allocations against total
ratings per examinee so equal-workload plans can be compared directly:

``` r

core <- load_mfrmr_data("example_core")
grid_plans <- expand.grid(Rater = 1:5, Criterion = 2:4)

gt <- mfrm_g_study(
  core,
  scores = "Score",
  person = "Person",
  facets = c("Rater", "Criterion"),
  method = "urgenova",
  d_study_grid = grid_plans
)
plan_gg <- plot(gt, type = "dstudy", palette = "okabe_ito")
plan_gg
```

![D-study projection curves and equal-workload dependability frontier
across 1 to 5 raters and 2 to 4 criteria on
example_core.](visual-gallery_files/figure-html/dstudy-plots-1.png)

``` r


planning <- step_mfrm_gtheory(
  mfrm_workflow(core, "Person", c("Rater", "Criterion"), "Score"),
  target_g = 0.80,
  target_phi = 0.85,
  d_study_grid = grid_plans
)
plot(planning, type = "dstudy_frontier", palette = "okabe_ito")
```

![D-study projection curves and equal-workload dependability frontier
across 1 to 5 raters and 2 to 4 criteria on
example_core.](visual-gallery_files/figure-html/dstudy-plots-2.png)

## Customizing ggplot2 layers, monochrome output, and methodological notes

Because [`plot()`](https://rdrr.io/r/graphics/plot.default.html) returns
a standard `ggplot` object, titles, axis labels, themes, and grayscale
export for print journals work directly with `ggplot2` functions.
Inspect `attr(p, "mfrm_notes")` (or set `show_notes = TRUE`) to retain
scale definitions, sample denominators, and omitted-interval reasons
alongside saved figures:

``` r

mono_curves <- plot(
  wf_op$fit,
  type = "category_curves",
  palette = "monochrome",
  show_notes = TRUE
) +
  ggplot2::labs(
    title = "Reference category probabilities (additive RSM)",
    colour = "Rubric score",
    shape = "Rubric score",
    linetype = "Rubric score"
  )

mono_curves
```

![Grayscale monochrome category probability curves with customized
legend title and embedded methodological
caption.](visual-gallery_files/figure-html/customize-ggplot-1.png)

``` r

attr(wright_gg, "mfrm_notes")
#> [1] "Step offsets are adjacent-category parameters relative to the element location."                   
#> [2] "Fair average is the expected rating at this person ability with facets at their calibration means."
#> [3] "Distribution of finite EAP person estimates (48 of 48)."
```
