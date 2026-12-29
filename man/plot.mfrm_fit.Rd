\name{plot.mfrm_fit}
\alias{plot.mfrm_bias}
\alias{plot.mfrm_diagnostics}
\alias{plot.mfrm_dff}
\alias{print.mfrm_plot_pages}
\alias{plot.mfrm_drift}
\alias{plot.mfrm_fit}
\alias{plot.mfrm_gtheory}
\alias{plot.mfrm_information}
\alias{plot.mfrm_testlet}
\alias{plot.mfrm_multivariate_d_study}
\title{Color-Vision-Safe ggplot2 Visualizations for Many-Facet Models and Diagnostics}
\description{
Default \pkg{ggplot2} \code{plot()} methods for fitted MFRM models, diagnostics, G/D-Studies, pairwise \code{RajuSA-Welch} bias tables, DFF screens, test information curves, and rater drift trajectories. Where available, shapes and line types supplement colour. Check the legend and labels, especially in grayscale. Page and selection counts can appear even when notes are hidden. Interpretation notes remain available in \code{attr(p, "mfrm_notes")}.
}
\usage{
\method{plot}{mfrm_bias}(
  x, type = c("forest", "pairwise"), top_n = 20L,
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

\method{plot}{mfrm_diagnostics}(
  x, facet = NULL, palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11, ..., type = c("pathway", "residual_pca", "fit_sensitivity"),
  show_notes = FALSE)

\method{plot}{mfrm_dff}(
  x, top_n = 25L, palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11, ..., type = c("contrast", "pairwise", "support", "review"),
  level = NULL, show_notes = FALSE, per_page = NULL, page = NULL, ask = TRUE,
  show_matching = FALSE)

\method{plot}{mfrm_drift}(
  x, type = c("trajectory", "contrasts"),
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

\method{plot}{mfrm_fit}(
  x,
  type = c("wright", "pathway", "steps", "category_curves", "persons",
    "raters", "person_fit", "residual_qq", "slopes", "qc",
    "fit_sensitivity", "cut_sensitivity", "anchors", "group_contrasts", "category_use"),
  palette = c("okabe_ito", "viridis", "monochrome"), facet = NULL,
  base_size = 11, ..., fit_statistic = c("infit", "outfit", "both"),
  interactive = FALSE, show_notes = FALSE)

\method{plot}{mfrm_gtheory}(
  x, type = NULL,
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE, view = "split", target_g = NULL, target_phi = NULL)

\method{plot}{mfrm_information}(
  x, type = c("information", "ccc", "level_information"),
  palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE)

\method{plot}{mfrm_testlet}(
  x, type = "facet_precision", facet = NULL,
  palette = c("okabe_ito", "viridis", "monochrome"),
  base_size = 11, ..., level = 0.95,
  se_type = c("model", "sandwich"), show_notes = FALSE,
  per_page = NULL, page = NULL, ask = TRUE)

\method{plot}{mfrm_multivariate_d_study}(
  x, palette = c("okabe_ito", "viridis", "monochrome"), base_size = 11, ...,
  show_notes = FALSE, view = "split", target_g = NULL, target_phi = NULL)
}
\arguments{
  \item{per_page}{Positive integer number of DFF levels or facet locations
    per page. The default \code{NULL} returns a single plot.}
  \item{page}{Optional one-based page number. Requires \code{per_page}.
    A single page keeps the scales of the complete selection.}
  \item{ask}{Logical. When printing multiple pages, prompt between pages
    on an interactive graphics device. Set \code{FALSE} for continuous output.
    There is no prompt for file devices, noninteractive sessions or knitr.}
  \item{show_matching}{Logical; for \code{plot.mfrm_dff(type = "review")} on
    two-group MH results, display distinct matched and usable person counts.}
  \item{level}{For DFF plots (\code{"contrast"}, \code{"pairwise"}, \code{"support"}, or
    \code{"review"}), optional element labels to display (in display order for
    \code{"support"}).
    For testlet variance and location intervals, the confidence level.
    For fitted models with \code{type = "persons"}, the nominal level of
    the horizontal Real-SE intervals, supplied in \code{...}.}
  \item{se_type}{Model or person-clustered sandwich standard errors for testlet plots.}
  \item{view}{D-study display. Choose \code{"split"} (separate panels),
    \code{"G"}, \code{"Phi"} or \code{"overlay"} (both together).}
  \item{target_g, target_phi}{Optional D-study reference values for
    this plot only. Each is one number from 0 to 1, inclusive.
    \code{NULL} uses the corresponding saved target.}
  \item{interactive}{For fits, return a Plotly widget for Wright maps,
    category curves, slopes, raters, pathways or fit sensitivity. Requires the
    optional plotly package. When the fit specifies \code{direction}, both
    rubric endpoints remain visible even with \code{show_notes = FALSE}.}
  \item{show_notes}{Logical; if \code{TRUE}, displays \code{attr(p, "mfrm_notes")} as a caption or below a Plotly widget.}
  \item{fit_statistic}{Horizontal mean-square statistic for pathway and rater plots. Use \code{"both"} for separate Infit and Outfit panels on the same scale.}
  \item{x}{An \pkg{mfrmr} model, diagnostic, bias, DFF, information, drift, G/D-Study object.}
  \item{type}{For a fit, \code{"category_use"} displays the observed count
    for each rater and grade. Zeros are permitted but unused. An x marks
    grades excluded on every assigned ladder. Use \code{facet} to specify
    a nonstandard rater column. See \code{\link{mfrm_analysis}} for an example.
    Character string selecting the visualization panel: for DFF, \code{"contrast"} (default; two-group contrast forest or multi-group pairwise contrast forest), \code{"pairwise"}, \code{"support"}, or \code{"review"} (summary table plot for two-group or multi-group screens), as described in \code{\link{analyze_dff}}; for diagnostic objects, \code{"pathway"}, \code{"residual_pca"} (first residual contrast), or \code{"fit_sensitivity"}; for fitted models, \code{"wright"}, \code{"pathway"}, \code{"steps"}, \code{"category_curves"}, \code{"persons"}, \code{"raters"}, \code{"person_fit"}, \code{"residual_qq"}, \code{"slopes"} (GPCM), \code{"qc"}, \code{"group_contrasts"}, \code{"fit_sensitivity"} (flagged counts across MnSq ranges), \code{"cut_sensitivity"} (pass rate and 90\% borderline counts across candidate \code{Fair(M)} cutoffs), or \code{"anchors"} (one-step anchor displacement with conditional Wald CIs); for G-Studies, \code{"dstudy"} or \code{"variance"} (\code{NULL} chooses D-study for Henderson and REML and component variance for ANOVA/MINQUE, unless a D-study view or target is specified); for bias, \code{"forest"} or \code{"pairwise"}; for information, \code{"information"}, \code{"level_information"} or \code{"ccc"}; for drift, \code{"trajectory"} or \code{"contrasts"}.}
  \item{top_n}{Maximum number of ranked bias cells or DFF elements to display.
    With \code{per_page}, the default cap of 25 is lifted. An explicit
    \code{top_n} limits the whole selection before splitting it into pages.
    DFF support shows the first elements in the selected or saved order, including exclusions.}
  \item{palette}{D-study projections, DFF, paged plots, \code{"persons"}, \code{"slopes"}, \code{"qc"} and \code{"group_contrasts"} default to \code{"viridis"}. Available palettes are \code{"okabe_ito"} (default for other plots), \code{"viridis"}, or strict \code{"monochrome"} grayscale.}
  \item{base_size}{Base font size in points (default \code{11}).}
  \item{...}{Additional plotting options. For \code{type = "wright"}, \code{person_fill} defaults to \code{"fair_average"} for \code{"histogram"} and \code{"dots"} (reserving colour strictly for person expected ratings while keeping facet and step markers in dark neutral shapes), or \code{"constant"} for \code{"stars"} and \code{"density"}. Pass \code{person_fill = "constant"} for solid histogram bars with the right-hand ruler, or \code{fair_average = TRUE} to show both.}
  \item{facet}{Optional facet name filter for pathway plots, rater diagnostics and testlet locations.
    Rater diagnostics, category use and Wright map rater annotations use
    \code{rating_records$rater} or the saved workflow role. An explicit
    choice must agree with the recorded scorer. Without a saved role,
    supply the scorer column if no name or several names suggest a rater.}
}
\value{
Multiple pages return a printable \code{mfrm_plot_pages} list of editable
plots. Use \code{plots[[2]]} to access the second. A single page returns
a \code{ggplot} object. Other plots return a \code{ggplot} object or, for fits with \code{interactive = TRUE}, a Plotly widget with diagnostic and scale notes attached in \code{attr(p, "mfrm_notes")}.
}
\details{
Start with a Wright map for the location of people and rating
conditions, a category curve for the response model, or a pathway plot
for fit. Check calibration readiness and the number of displayed cases.
For reporting, save the plotted object, scale, interval basis, subset
and any thresholds along with the underlying estimates.

Use \code{plot(gt, type = "dstudy")} for a G-study and
\code{plot(d)} for a multivariate D-study. The default
\code{view = "split"} separates the two questions. Use
\code{view = "G"} for relative standing under common scoring conditions,
\code{view = "Phi"} for absolute decisions against a fixed standard, or
\code{view = "overlay"} to compare both on one set of axes.
For multivariate projections, match the scenario and score to rows of
\code{d$coefficients} before comparing allocations.
For REML grids with \code{d_interval}, vertical bars show the requested
intervals. Check the decision column when a bar touches a target or
is missing. The workflow frontier still follows point predictions.
Henderson and REML curves vary the first random facet count along the
horizontal axis and group by the second, if present. With more random
facets the plot shows a slice of the grid. Inspect
\code{attr(p, "mfrm_notes")} for the counts held constant.

Each reference line uses the corresponding stored target, defaulting
to \code{0.80} when no targets were saved. Justify these planning
choices for the intended use. Set \code{target_g} or \code{target_phi} in
\code{plot()} to change that reference for one figure. Equal targets
share a line in \code{"overlay"}. The projected
coefficients, saved flags and recommendations stay unchanged. Use
\code{\link{mfrm_g_study}} or \code{\link{step_mfrm_gtheory}} to set
the targets used for decisions. Check uncertainty before relying on a
small difference between a projection and its target.

For \code{type = "cut_sensitivity"}, \code{cut_grid} specifies candidate
Fair(M) cutoffs in rubric units. Pass \code{min_obs_for_decision} in
\code{...} to set the minimum number of positive-weight ratings. A direct
fit defaults to two. A workflow inherits its diagnostic setting unless
overridden. Inspect \code{attr(p, "cut_table")$DecisionEligible} at
each cutoff. Pending cases stay out of the pass-rate denominator.
If nobody is eligible at any cutoff, the plot stops with a reason.

For a fit using \code{step_formula}, residual diagnostics and pass rates
require a valid step calibration. If that calibration fails,
\code{type = "residual_qq"} and \code{type = "cut_sensitivity"} stop
with the reason. Inspect \code{\link{mfrm_step_thresholds}} for details.

\strong{Large panels.} With \code{per_page}, the DFF support plot keeps
all selected groups together and uses the same score-count colours across pages.
Contrast plots rank eligible elements by absolute contrast and share one
horizontal scale. Paging does not refit models or change multiplicity
adjustments. Precision plots repeat all variance components while paging
the selected locations. Paged plots default to viridis. Page captions
show the displayed range. A single DFF plot also reports a reduced selection.

Assign the result to inspect or save individual plots. Print it to
display all pages. In an interactive session press Return to advance.
For a multipage PDF, open a PDF device, print the result and close the device.

For a \code{\link{fit_mfrm_testlet}} result, \code{type = "facet_precision"}
shows between-person and nested block variances (squared logits) alongside
calibrated facet locations (logits). \code{facet} filters only the locations.
The Wald lower bound for a variance is clamped at zero. Open points have no
interval. The status distinguishes constraints, zero variances, upper
search limits and withheld inference. For each testlet stage,
\code{p$data} reports \code{Blocks}, \code{RepeatedBlocks} and
\code{AtMinimum}. When some blocks contain a single rating, the label
reports the number with multiple ratings out of the total.
The displayed counts refer to persons and within-person blocks. A block
defined by
rater within person captures shared local shifts. A crossed random rater
effect would instead be shared across persons. For observed-score variance
components, see \code{\link{plot.tidymfrm}}.

To customize a static plot, add \code{ggplot2::labs()} and
\code{ggplot2::theme()} to the returned object. If colour, shape and
linetype encode the same variable, give them the same title in
\code{labs()} to keep a single legend. Use \code{NULL} for each mapped
title to keep the keys without a heading. For an interactive figure,
convert the edited plot with \code{plotly::ggplotly()} or modify the
widget returned by \code{interactive = TRUE} with \code{plotly::layout()}.
The axis labels, keys and data labels are independent of \code{show_notes}.

For \code{"raters"} and \code{"pathway"}, a point requires a finite
measure and the selected mean square. With \code{fit_statistic = "both"},
each statistic uses its own available rows. If only one has data, the
other panel remains empty. The plotted rows in \code{p$data} carry the
matching \code{FitMnSq} and \code{FitZSTD}. Missing ZSTD does not remove
a finite point. If an explicit joint screen is requested, an outside
MnSq with unavailable ZSTD has a separate status. With
\code{fit_method = "both"} on an MML fit, the symbols identify the
methods and a segment connects each available pair. Error bars use
the plug-in Real SE when available, including on posterior plots.
Fixed measures have no estimated interval. Locations with an unidentified
origin are withheld even if optimization converges. The caption reports
omitted locations. Local fit diagnostics can remain available in tables.
After a failed calibration, any remaining diagnostic points are descriptive
and decisions stay pending. The person score, quality control, person fit
and residual quantile panels show the reason for withholding the plot.
With cuts, the person panel retains the decision tables with all cases
pending and no plotted coordinates.

For \code{type = "persons"} and \code{type = "qc"}, Infit and Outfit follow
the workflow's diagnostic method, or the fitted model's default if none was
selected. Choose \code{fit_method = "posterior"} for MML or
\code{fit_method = "plugin"} for point-based statistics. The plotted
reference ranges are descriptive. Use \code{tidy(wf, "raters")} for
the workflow decision.

For diagnostic objects, \code{type = "residual_pca"} displays first-component
loadings. With a usable simulation reference from \code{\link{diagnose_mfrm}},
the notes give the observed eigenvalue, the upper 95\% reference limit,
and the number of usable refits out of all attempts.

Pass \code{by} to \code{\link{compute_information}} for a
\code{"level_information"} panel per item, rater or other facet level.
With \code{by}, \code{"ccc"} plots the corresponding category probabilities
at calibrated locations. Without it, \code{"ccc"} plots reference curves
for each set of steps at zero facet locations, except that two-facet
step models use each observed pair's fitted location and discrimination.
For these fits \code{plot(fit, type = "category_curves")} uses the
observed pairs by default. Supply both facet columns in \code{newdata}
to select specific pairs. Category and step plots require successful
calibration. Information plots always label exposure or the reference
context, even when \code{show_notes = FALSE}. Specify the plan and grouping
when computing information. Passing them or \code{newdata} to a plot of
saved information raises an error.

Bias forests show individual, unadjusted 95\% intervals. Local cells use their
reported t degrees of freedom, pairwise contrasts use the selected Welch df,
and joint interactions use a normal Wald interval. The screening legend uses
the selected p-value adjustment. A finite point can have an unavailable
interval. The notes give the direction of a positive target measure.
A message reports omitted estimates or unavailable inference. If there
are no points to draw, the plot is empty and the notes explain why.

The Wright map shows finite person ability estimates, including shrinkage when
EAP scoring is used. The histogram and optional \code{person_display = "density"}
extend left from zero. In \code{person_display = "stars"}, each asterisk represents
\code{persons_per_star} people (default 3). For example, \verb{** +2} represents
eight people. Empty bins are blank. Large tallies use a multiplier. Facet column
signs in star and yardstick displays give the sign of the fitted facet in the predictor.

Use \code{person_fill = "fair_average"} with the histogram to colour one
tile per finite ability. It is the default for standard histograms and dots;
when \code{density_overlay = TRUE}, \code{person_group}, \code{highlight_raters},
or \code{rater_display} is used, the default switches to \code{"constant"} solid bars.
Read the row on the logit axis, the length as a count and the colour as an
expected rating on the original rubric. Within each bin the lowest Fair
averages are nearest the zero count. The colour scale spans the declared
score range and uses viridis or, with \code{palette = "monochrome"}, greys.
Only person tiles use this scale. Read the dark facet and step markers
by shape and column, and their positions in logits.
Unavailable averages are grey (black in monochrome). When calibration
requires review, colours are withheld and any remaining bars are grey.
Stars and densities do not show individual scores.
Use \code{person_group} only for histograms or densities. Individual
Fair average tiles cannot be combined with grouped histograms, density
overlays or rater markers. Use \code{person_fill = "constant"} with
\code{fair_average = TRUE} to show the shared ruler with these displays.
Locations with an unidentified origin are omitted. If calibration fails,
any remaining positions are provisional and rater screening is withheld.

For grouped distributions and rater annotations on Wright maps, five
additional arguments are supported (and misspelled arguments raise an error):
\itemize{
\item \code{density_overlay}: Logical; when \code{TRUE} with
\code{person_display = "histogram"}, overlays a smooth kernel density curve
on the person histogram.
\item \code{person_group}: Optional grouping specification for stratified
histogram or density displays: either a single column name from the retained
rating data or a vector named by person ID (unnamed vectors raise an error).
\item \code{group_layout}: Layout for \code{person_group}: \code{"overlay"}
(default, superposed curves/bars) or \code{"columns"} (separate side-by-side
group columns).
\item \code{highlight_raters}: Optional vector of finite-estimated levels in
the selected rater \code{facet} to emphasize while keeping other raters as
muted context points.
\item \code{rater_display}: Marker annotation mode for the rater column:
\code{"location"} (default), \code{"infit"} or \code{"outfit"} (using
\code{fit_method} and \code{mnsq_range}), \code{"precision"} (confidence
intervals using \code{level} and \code{se_type}), or \code{"dff"} (saved DFF
screening decisions on a \code{tidymfrm} workflow).
}

By default the tiles use each person's \code{FairM}. With different
assignments, these can differ from the pooled ruler at the same ability.
A \code{reference_plan} gives all persons a common mix of rating contexts
for both tiles and ruler. The right-hand ruler is hidden by default with
\code{person_fill = "fair_average"} and shown otherwise. Set
\code{fair_average = TRUE} to add the numeric ruler, or \code{FALSE} to
hide it independently of the fill. Colour conveys neither a pass decision
nor uncertainty.

Use \code{person_display = "dots"} to keep each finite ability at its
fitted logit. Horizontal displacement separates nearby points. Omit
\code{binwidth}. With \code{person_fill = "fair_average"}, background
bands show the common ruler's expected rating rounded to the nearest score.
For example, the boundary between 2 and 3 is where the expectation is 2.5.
These boundaries are neither adjacent-category thresholds nor pass marks.
The scale uses the pooled mix of steps unless you supply a
\code{reference_plan}. An individual's Fair(M) may differ from the pooled
value. Hover over a dot in an interactive plot to read the expected
rating on the shared scale. Read band limits in logits with
\code{attr(p, "mfrm_fair_bands")}.
The interactive dots also give the posterior SD for EAP or the model
standard error for other ability estimates, in logits, when available.
These describe precision on the ability scale with the calibration held
fixed. A dot near a boundary can move between bands under repeated rating.
Use a histogram if dense person points overlap.

For narrow figures, \code{compact = TRUE} replaces facet and step labels
with counts. A column with more than 19 visible elements uses this display
automatically. Points spread sideways to separate close estimates and
ties. Read their vertical positions in logits. Horizontal distances are
scaled separately within each column. Hover over an element to see its
name or use \code{coef()} to inspect individual locations.

Set an equal bin width in logits with \code{binwidth}, or pass
\code{yardstick = 4} for four ruler rows per logit. With a yardstick, count rows
are centred on multiples of the row spacing around zero, and halfway values
join the higher row. Density uses the ruler without binning.
\code{yardstick = list(lines = 4, range = c(-3, 3))} also sets the visible logit
window. Dot headings count visible estimates out of all fitted people.
For other displays the reported N includes all finite estimates, including
those outside this window. Finite extreme estimates keep their locations.
The frequency symbols and vertical spacing follow conventions described in the
FACETS manual (\href{https://www.winsteps.com/facetman64/vertical.htm}{Vertical}
and \href{https://www.winsteps.com/facetman64/yardstick.htm}{Yardstick}).
The default step column shows
relative offsets. For adjacent-category crossings on the ability scale, pass
one calibrated rating context as \code{newdata}, with every fitted base facet.
When inference is unavailable these conditional crossings are withheld. For
\code{type = "category_curves"} or \code{"steps"}, supply one row per context in
\code{newdata} to plot conditional category probabilities on the ability scale.
For ordinary step groups without \code{newdata}, the dotted lines mark
equal adjacent-category probabilities on the relative scale. In GPCM,
the step group's discrimination is used if fitted and other discrimination
factors are set to one. With ability-only discrimination the crossing is
the step offset divided by that discrimination.

When shown, read horizontally from person ability to the Fair average ruler for
the model-expected rating on the original rubric. Short lines connect displaced
element labels to their actual measures. Score ticks are placed by inverting
the fitted mean rating in the displayed logit window. They are point predictions.

By default, other facets are at their calibration means, including fitted
interaction locations. GMFRM uses the observation-weighted geometric mean
discrimination. With shared steps this is person Fair(M). With multiple step
groups the ruler pools their frequencies across all retained rating weights;
persons assigned a different mix can have a different individual Fair(M).
With \code{reference_plan}, the ruler instead uses the weighted expected rating
for those exact facet combinations, as in \code{\link{fair_average_table}}.
\code{newdata} selects the adjacent-category crossings independently.
Set \code{fair_average = FALSE} to hide the ruler. When calibration requires
review or the displayed range has no resolvable score ticks, the reason appears
in \code{attr(p, "mfrm_notes")}. For ggplot and Plotly, the displayed
\code{FairAverage} and \code{Logit} pairs are in \code{attr(p, "mfrm_fair_average")},
with the step weights or the normalized reference plan attached.

Wright maps and quality-control plots omit unidentified step estimates.
The \code{"steps"} and \code{"category_curves"} panels omit any ladder with
an unidentified supported transition. Reference curves also omit ladders
whose fitted discrimination is unavailable. The names of affected ladders appear
in \code{attr(p, "mfrm_notes")}, including for saved fits. In fit sensitivity
plots the default compares the primary interval with 0.70 to 1.30 and 0.50
to 1.50 on the selected basis. The primary interval is 0.70 to 1.30 until
a diagnostic range is set. A plot's \code{mnsq_range} overrides the stored
diagnostic range. Supply \code{reference_bands} for other
intervals, including asymmetric limits. Either Infit or Outfit may establish
a flag. Select \code{fit_statistic = "infit"} or \code{"outfit"} for one
statistic. The table in \code{attr(p, "sensitivity_table")} gives direction
counts and their evaluable denominators (\code{TotalElements}). An element can
contribute to both directions. \code{OutsideCount} counts it once and
\code{OutsideEvaluated} gives the denominator for that combined result.
\code{MissingStatisticCount} counts elements with a nonfinite value for any
selected statistic, even when the calibration withholds screening.
Unready fits contribute no evaluable elements. To display the symmetric
curve comparing one MnSq and the joint MnSq and ZSTD rule, supply
\code{half_widths} or \code{zstd_limit}. Supply at least two distinct half-widths
strictly between zero and one.

Use \code{type = "group_contrasts"} with the same named
\code{group_contrasts} request as in \code{summary(fit)}. See
\code{\link{mfrm_group_contrasts}} for the three views, the order of
subtraction and the population assumptions. In the default forest view,
\code{se_type = "both"} compares model and person-clustered intervals.
A blank row with a reason means the contrast was withheld.

The \code{"persons"} plot retains finite ability and Fair(M) pairs.
With \code{cut_scores}, a ring identifies a pending decision.
If calibration did not converge, the figure leaves all decisions pending
and the pass-rate sensitivity plot is unavailable. A line is
a rubric cutoff, not a decision on every plotted person. The minimum
number of positive-weight ratings is \code{min_obs_for_decision} (default
two for a fit). Use \code{attr(p, "cut_table")} for the full denominators
and \code{attr(p, "person_decisions")} to look up each person's
\code{Decision}, \code{PositiveRatings} and \code{Plotted} status at each
cutoff. A resolved extreme score can contribute to the decision table
without having finite coordinates. With more than three cutoffs use
the tables for exact counts at each cutoff.

Horizontal intervals use the normal approximation in
\code{confint(x, component = "person", se_type = "real", level = 0.95)}.
Set \code{level} to a value between zero and one, for example 0.89.
This describes uncertainty in ability conditional on the calibration.
It gives no interval for Fair(M) or probability of belonging to a band.
A missing or nonfinite Infit is labelled as unavailable, separately from
the bands at or below and above 1.30. A point without a usable Real SE
has no interval bar. In \code{"qc"}, facet Infit and person Outfit use
separate sets of finite values. The person panel requires finite ability
and Outfit, regardless of Infit. Empty panels retain their positions.
Check \code{attr(p, "mfrm_notes")} for the numbers plotted.
The four QC panels screen for facet Infit outside 0.70 to 1.30,
person Outfit above 1.50, a falling step threshold within a scale
and absolute Pearson residuals of at least two. The third panel
counts comparisons of successive finite steps, not steps. These
rules prompt review. They are not tests of rater quality. Use
\code{subset(p$data, Status == "Flagged")} and inspect \code{Target}.
Use \code{InputRow} to find a residual in the original data where
available. \code{RetainedRow} indexes the data used for estimation.

The \code{"person_fit"} panel plots Outfit against the reported person-fit
index from \code{compute_person_fit_indices()}: conditional \eqn{l_z^*}
when available, otherwise \eqn{l_z}. Its two-sided flags agree with
\code{summary()} of that result. These are screening references, not
calibrated significance tests.

For \code{type = "anchors"}, optional arguments passed via \code{...} are
\code{displacement_band} (positive reference band in logits, default
\code{0.50}) and \code{level} (nominal conditional Wald interval level,
default \code{0.95}). When a facet has only 1 or 2 observed anchors, the plot
adds a caption cautioning that drift can be absorbed into the population mean
(1 anchor) or split across both anchors (2 anchors) and remain inside the band.

For \code{type = "slopes"}, dots show discrimination estimates on the fitted
scale. Compare raters with other raters and tasks with other tasks. The dashed
line marks the geometric mean within each facet. A ratio of 1.2 means that
the slope is 20 percent above that mean. It does not measure rating quality.
Changing the latent scale can change every slope while leaving predictions
unchanged. Interactive plots give each ratio on hover.
Bars show available 95 percent model intervals calculated on the log scale
as in \code{confint(x, component = "slopes")}. Open circles mark descriptive
estimates without intervals. The plot withholds estimates when the facet has
no usable reference. These cautions remain visible when
\code{show_notes = FALSE}.

Person and facet diagnostic
bars use descriptive Real-SE intervals. For \code{mfrm_drift} objects,
\code{type = "contrasts"} displays wave-vs-baseline severity changes with 95
percent total-SE intervals where available. When
a calibration or drift fit fails numerical readiness, interval bars are withheld
while usable descriptive points are retained. \code{attr(p, "mfrm_notes")}
records the reasons. Neither visible bars nor a ready status establish nominal
finite-sample coverage. In a drift trajectory a ring marks a wave
with neither a rating nor a fixed anchor for that rater. In a change
plot a ring marks a missing follow-up rating or a missing baseline
without a fixed anchor. Rings also mark severities or changes that
cannot be separated from other location effects on the observed
assignments. The model can still predict these values. Check
\code{p$data$NeedsPrediction} and \code{ChangeReason} in the change
table before interpreting a trajectory.
}
\examples{
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score",
                 rating_min = 1, rating_max = 4)
# Read heights in logits. The colours of person tiles use rubric points.
p1 <- plot(fit, type = "wright", palette = "okabe_ito")
# Curves give probabilities. A crossing of adjacent categories marks
# equal probabilities in this particular calibrated rating context.
context <- data.frame(Rater = "R04", Criterion = "Content")
p2 <- plot(fit, type = "category_curves", newdata = context, palette = "viridis")
p2 + ggplot2::labs(colour = "Score", linetype = "Score")
# Large departures in the tails call for checking individual residuals.
p3 <- plot(fit, type = "residual_qq", palette = "monochrome")
p3
attr(p1, "mfrm_notes")
p1 + ggplot2::theme(legend.position = "bottom")
plot(fit, type = "wright", show_notes = TRUE)
plot(fit, type = "wright", person_fill = "fair_average", binwidth = 0.5)
plot(fit, type = "wright", person_display = "dots", person_fill = "fair_average")
plot(fit, type = "wright", person_display = "dots", compact = TRUE)
plot(fit, type = "persons", level = 0.89)
ruler <- plot(fit, type = "wright", person_display = "stars", yardstick = 2)
attr(ruler, "mfrm_fair_average")
plot(fit, type = "wright", newdata = context)
# Vary the standard while keeping the exposure rule fixed.
cuts <- plot(fit, type = "cut_sensitivity", cut_grid = c(2.5, 3),
             min_obs_for_decision = 2L, palette = "viridis")
attr(cuts, "cut_table")[c("CutFairM", "DecisionEligible", "PendingCount", "PassRatePct")]
if (interactive() && requireNamespace("plotly", quietly = TRUE))
  plot(fit, type = "category_curves", interactive = TRUE)
}
