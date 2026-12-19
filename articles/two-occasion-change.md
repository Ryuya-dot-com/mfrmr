# Measuring Two-Occasion Change: Rater Training and Pre/Post Studies

Many assessment studies ask whether something **changed between two
ordered occasions**—for example, whether raters became more lenient
after a norming workshop, whether a trained rater group shifted more
than a control group, or whether examinees’ speaking performances
improved from pre-test to post-test.

Estimating the two occasions separately and subtracting their averages
is error-prone because each separate calibration centers its own scale
at zero and drops cross-occasion covariance.
[`mfrm_change_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
and
[`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
solve this cleanly in a **single joint calibration**:

1.  [`mfrm_change_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
    builds escaped target-by-occasion IDs (`ChangeTarget`) and
    linking-reference IDs (`ChangeReference`) plus the exact named
    contrast weight vectors—before you look at the outcomes.
2.  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
    calibrates both occasions jointly on one scale (defaulting to
    `FACETS`-aligned `RSM` + `JML`, or `MML`/`CML` as needed).
3.  [`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
    delegates joint covariance, identification audits, practical
    tolerance decisions, and optional Holm multiplicity adjustment to
    [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

## 1. Scenario: Speaking-rater training study (Trained vs. Control)

Suppose `8` speaking raters (`J01`–`J08`) score the same `16` benchmark
student speaking recordings (`S01`–`S16`) on a `1–4` rubric at
`Baseline` and again at `FollowUp`. Between occasions, raters
`J01`–`J04` (`Trained`) complete a calibration workshop intended to
reduce excessive harshness, while `J05`–`J08` (`Control`) receive no
workshop.

Because the recordings are identical across occasions, `Recording`
serves as the stable linking `reference` and `Rater` is the changing
`target`:

Simulate the two-occasion speaking rating sheet in R

``` r

library(mfrmr)

set.seed(202612)
raters <- sprintf("J%02d", 1:8)
groups <- setNames(rep(c("Trained", "Control"), each = 4), raters)
tapes  <- sprintf("S%02d", 1:16)

speaking <- expand.grid(
  Recording = tapes,
  Rater     = raters,
  Occasion  = c("Baseline", "FollowUp"),
  stringsAsFactors = FALSE
)
speaking$Group <- unname(groups[speaking$Rater])

theta_rec <- setNames(rnorm(length(tapes), 0, 1.0), tapes)
base_b <- setNames(c(0.55, 0.45, 0.60, 0.50, 0.40, 0.50, 0.45, 0.55), raters)
shift_b <- ifelse(speaking$Occasion == "FollowUp" & speaking$Group == "Trained", -0.55, 0.0)
eta <- theta_rec[speaking$Recording] - (base_b[speaking$Rater] + shift_b)

steps <- c(-0.8, 0.0, 0.8)
logits <- outer(eta, 0:3) - rep(1, length(eta)) %o% c(0, cumsum(steps))
probs <- exp(logits - apply(logits, 1, max))
probs <- probs / rowSums(probs)
speaking$Score <- 1L + rowSums(runif(nrow(speaking)) >= t(apply(probs, 1, cumsum))[, 1:3])
```

``` r

head(speaking, 6)
#>   Recording Rater Occasion   Group Score
#> 1       S01   J01 Baseline Trained     1
#> 2       S02   J01 Baseline Trained     1
#> 3       S03   J01 Baseline Trained     1
#> 4       S04   J01 Baseline Trained     2
#> 5       S05   J01 Baseline Trained     3
#> 6       S06   J01 Baseline Trained     3
table(speaking$Group, speaking$Occasion)
#>          
#>           Baseline FollowUp
#>   Control       64       64
#>   Trained       64       64
```

## 2. Group-level change and difference-in-differences (`group` and `difference`)

Declare the two ordered occasions (`Baseline`, then `FollowUp`), the
grouping variable (`Group`), and the between-group difference
(`c("Trained", "Control")`, meaning Trained change minus Control
change). All changes are oriented as **`FollowUp` minus `Baseline`**:
under the default `Sign = -1` facet convention, a **negative** rater
change means the rater became more lenient at follow-up.

``` r

design_grp <- mfrm_change_design(
  speaking,
  target     = "Rater",
  reference  = "Recording",
  occasion   = "Occasion",
  occasions  = c("Baseline", "FollowUp"),
  group      = "Group",
  difference = c("Trained", "Control")
)

fit_grp <- fit_mfrm(
  design_grp$data,
  person     = "ChangeReference",
  facets     = "ChangeTarget",
  score      = "Score",
  model      = "RSM",
  method     = "JML",
  rating_min = 1,
  rating_max = 4
)

est_grp <- mfrm_change_estimates(
  fit_grp,
  design_grp,
  tolerance = 0.30,
  p_adjust  = "holm"
)
est_grp[, c("Contrast", "Estimate", "SE", "Lower", "Upper", "Decision", "Interpretation", "pValue", "pAdj")]
#>        Contrast   Estimate        SE      Lower       Upper Decision
#> 1 group:Control -0.1829730 0.2312725 -0.6362587  0.27031280     hold
#> 2 group:Trained -0.7916031 0.2403960 -1.2627705 -0.32043565   review
#> 3          mean -0.4872880 0.1682622 -0.8170759 -0.15750018     hold
#> 4    difference -0.6086301 0.3306141 -1.2566219  0.03936168     hold
#>         Interpretation       pValue      pAdj
#> 1 Includes lower limit 0.4288521000 0.4288521
#> 2      Below tolerance 0.0009915501 0.0019831
#> 3 Includes lower limit           NA        NA
#> 4 Includes lower limit           NA        NA
```

Read the four rows carefully:

- **`group:Trained`** (-0.792 logits, 95% CI \[-1.263, -0.320\],
  Holm-adjusted $`p = 0.0020`$): The entire 95% interval lies below
  `-0.30` logits (`Decision = review`, `Below tolerance`), indicating a
  clear reduction in severity after training.
- **`group:Control`** (-0.183 logits, 95% CI \[-0.636, 0.270\],
  $`p_{\text{adj}} = 0.429`$): Remains `hold`
  (`Includes lower limit`)—note that a non-significant test alone does
  not establish equivalence inside `±0.30` logits.
- **`mean`** and **`difference`**: Both are outside the Holm adjustment
  family (`FamilySize = 2` covers the two planned group changes only);
  `difference` (-0.609 logits, 95% CI \[-1.257, 0.039\]) summarizes
  Trained change minus Control change.

## 3. Individual rater trajectories and visualizing change

Omit `group` to inspect each individual rater’s baseline-to-follow-up
shift plus the equally weighted panel mean, with Holm adjustment across
all `8` planned individual changes:

``` r

design_ind <- mfrm_change_design(
  speaking,
  target    = "Rater",
  reference = "Recording",
  occasion  = "Occasion",
  occasions = c("Baseline", "FollowUp")
)
est_ind <- mfrm_change_estimates(
  fit_grp,
  design_ind,
  tolerance = 0.30,
  p_adjust  = "holm"
)
est_ind[, c("Contrast", "Estimate", "SE", "Lower", "Upper", "Decision", "pAdj")]
#>         Contrast   Estimate        SE       Lower       Upper Decision
#> 1 individual:J01 -0.9577000 0.4729764 -1.88471661 -0.03068336     hold
#> 2 individual:J02 -0.3125158 0.4576655 -1.20952370  0.58449215     hold
#> 3 individual:J03 -0.9503023 0.4708513 -1.87315382 -0.02745079     hold
#> 4 individual:J04 -0.9458943 0.4695729 -1.86624016 -0.02554837     hold
#> 5 individual:J05  0.8457955 0.4688750 -0.07318259  1.76477355     hold
#> 6 individual:J06 -1.0521805 0.4723822 -1.97803251 -0.12632842     hold
#> 7 individual:J07  0.3125634 0.4577077 -0.58452713  1.20965398     hold
#> 8 individual:J08 -0.8380703 0.4664397 -1.75227540  0.07613479     hold
#> 9           mean -0.4872880 0.1682622 -0.81707587 -0.15750018     hold
#>        pAdj
#> 1 0.3001888
#> 2 0.9893543
#> 3 0.3001888
#> 4 0.3001888
#> 5 0.3001888
#> 6 0.2073685
#> 7 0.9893543
#> 8 0.3001888
#> 9        NA

ind_rows <- est_ind[grepl("^individual:", est_ind$Contrast), ]
ind_rows$Rater <- sub("^individual:", "", ind_rows$Contrast)
ind_rows$Group <- unname(groups[ind_rows$Rater])
ind_rows$Rater <- factor(ind_rows$Rater, levels = rev(raters))

ggplot2::ggplot(
  ind_rows,
  ggplot2::aes(x = Estimate, y = Rater, colour = Group, shape = Group)
) +
  ggplot2::geom_vline(xintercept = 0, linetype = "dashed", colour = "#64748b") +
  ggplot2::geom_vline(xintercept = c(-0.30, 0.30), linetype = "dotted", colour = "#94a3b8") +
  ggplot2::geom_errorbar(ggplot2::aes(xmin = Lower, xmax = Upper), orientation = "y", width = 0.22) +
  ggplot2::geom_point(size = 2.6) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.75) +
  ggplot2::scale_shape_manual(values = c(16, 17)) +
  ggplot2::labs(
    x = "Follow-up minus baseline severity change (logits; negative = more lenient)",
    y = "Rater",
    colour = "Workshop group",
    shape = "Workshop group"
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Forest plot of individual baseline-to-follow-up severity changes and
95 percent model Wald intervals for eight speaking raters grouped by
Trained versus Control, with dashed vertical lines marking zero and
dotted lines marking the plus/minus 0.30 logit tolerance
band.](two-occasion-change_files/figure-html/individual-change-1.png)

## 4. Handling missing follow-up targets and swapping target vs. reference

### Preserving planned denominators when a target drops out

If a rater (`J08`) drops out before follow-up, define
[`mfrm_change_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
on the **planned roster** (or keep both occasions in the design) so
[`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
retains a row with `Status = "unobserved_contrast_level"` and preserves
`FamilySize = 8` rather than silently shrinking the denominator:

``` r

speaking_drop <- subset(speaking, !(Rater == "J08" & Occasion == "FollowUp"))
design_planned <- mfrm_change_design(
  speaking, # Full planned roster
  target = "Rater", reference = "Recording",
  occasion = "Occasion", occasions = c("Baseline", "FollowUp")
)
fit_drop <- fit_mfrm(
  subset(design_planned$data, !(Rater == "J08" & Occasion == "FollowUp")),
  person = "ChangeReference", facets = "ChangeTarget", score = "Score",
  model = "RSM", method = "JML", rating_min = 1, rating_max = 4
)
est_drop <- mfrm_change_estimates(fit_drop, design_planned, tolerance = 0.30, p_adjust = "holm")
tail(est_drop[, c("Contrast", "Estimate", "Status", "FamilySize")], 3)
#>         Contrast  Estimate                    Status FamilySize
#> 7 individual:J07 0.3251804                  provided          8
#> 8 individual:J08        NA unobserved_contrast_level          8
#> 9           mean        NA unobserved_contrast_level         NA
```

### Flipping `target` and `reference` to measure examinee growth

To measure **examinee** pre/post growth instead of rater change, simply
swap the roles—set `target = "Student"`, `reference = "Rater"`, and
`occasion = "Term"`. Under `reference_by_occasion = FALSE` (default),
each rater is assumed to keep stable severity across the two terms
(verify rater stability first with [Anchoring, Wave Linking, and Rater
Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md)).
Setting `reference_by_occasion = TRUE` gives each reference element a
separate location per occasion, which breaks cross-occasion linking
unless external anchors or shared targets maintain the common origin.

> **Example report.** We evaluated baseline-to-follow-up rater severity
> change in a single joint `RSM` + `JML` calibration linked through `16`
> shared speaking recordings
> ([`mfrm_change_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
> and
> [`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md),
> tolerance `±0.30` logits, Holm adjustment across `2` planned group
> contrasts). Negative values indicate reduced severity at follow-up.
> The trained group shifted by -0.79 logits (95% CI \[-1.26, -0.32\],
> $`p_{\text{adj}} = 0.0020`$), exceeding the practical tolerance band,
> whereas the control group changed by -0.18 logits (95% CI \[-0.64,
> 0.27\], $`p_{\text{adj}} = 0.429`$).

## Where to go next

- **[Anchoring, Wave Linking, and Rater
  Drift](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md)**:
  Multi-wave Markov rater drift
  ([`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md))
  and anchor-drift screening
  ([`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)).
- **[Choosing an
  Estimator](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)**:
  Compare `JML` against `MML` and `CML` when each reference has few
  ratings.
- **[Troubleshooting Readiness and Withheld
  Inference](https://ryuya-dot-com.github.io/mfrmr/articles/troubleshooting-readiness.md)**:
  Diagnose rank deficits and unobserved contrast levels.
