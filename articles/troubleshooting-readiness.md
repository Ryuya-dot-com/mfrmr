# Troubleshooting Readiness Checks and Withheld Inference

In `mfrmr`, seeing `converged = TRUE` alongside
`inference_status = "review_required"` (or `NA` confidence intervals and
`p`-values) is **not a crash**—it is an intentional safeguard. An
optimizer can stop cleanly at a flat likelihood ridge, a zero-variance
boundary, or an unverified quadrature grid where standard errors and
intervals would be misleading. When that happens, `mfrmr` retains
descriptive point estimates for inspection and records machine-readable
reasons in `readiness$reason_codes` (or `Status` / `InferenceReason`).

## 1. Check the fit and the requested inference

Whenever a fit, contrast, DFF screen, or G-study returns
`"review_required"` or `NA` limits, check the calibration, the design,
the score distribution, and the status of the requested result:

``` r

# 1. Fit-level readiness and reason codes
summary(fit)$readiness

# 2. Pre-estimation graph connectivity and location design rank
links <- check_mfrm_connectivity(data, person, facets, score, design_rank = TRUE)
links$connected
links$design_rank

# 3. Missingness, unobserved categories, and zero-variation levels
desc <- describe_mfrm_data(data, person, facets, score, rating_min = ..., rating_max = ...)
desc$overview

# 4. Feature-specific status tables (whichever you ran)
summary(dff)$screening            # DFF eligibility, MH overlap, separation
summary(fit_testlet)$variance_intervals  # Testlet boundary & quadrature status
attr(confint(gt), "status")       # G-study Satterthwaite df guard
```

## 2. Lookup dictionary of reason codes and next actions

### Calibration readiness (`summary(fit)$readiness$reason_codes`)

| Reason code | What triggered it | What to check and how to fix |
|----|----|----|
| `disconnected_design` | Rating graph splits into 2+ disjoint subsets with no shared persons or facets | Run `check_mfrm_connectivity(..., keep_graph = TRUE)` and `plot(links)` to find disconnected groups; add linking ratings or external anchors |
| `conditional_location_rank_deficient` | Graph is connected, but facet locations are collinear (e.g., Panel A scores `C1, C2` and Panel B scores `C3, C4`) | Inspect `check_mfrm_connectivity(..., design_rank = TRUE)` and `summary(fit)$rater_links`; cross at least one shared criterion, add anchors, or extract identifiable within-panel contrasts with [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md) under `CML` |
| `repeated_rating_cells_require_review` | Duplicate rows share the exact same `(person, facets)` combination | Check `fit$encoding$row_events` for accidental duplicate imports; if intentional repeat occasions, add an `Occasion` column or set `repeated_ratings = "independent"` |
| `unobserved_step_category` | A declared rubric category never appeared within a facet-specific `PCM` step group | Keep `rating_min`/`rating_max` declared, switch to shared steps (`model = "RSM"`), use `step_constraints`, or supply `category_support` only if the rubric genuinely restricts allowed scores |
| `structural_likelihood_boundary` | Linear-program boundary audit certified a direction where probabilities increase monotonically (no finite MLE) | Inspect score cross-tabulations by facet level ([`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)); check for constant-score criteria, all-extreme elements, or overly sparse `PCM` ladders |
| `quadrature_sensitivity_not_stable` | Automatic `MML` refinement (`q` vs `2q + 1`) did not stabilize within numerical tolerances | Increase `control = list(quad_points = 61L)` or switch `mml_integration = "adaptive"`, and inspect `fit$quadrature_check` |
| `optimizer_not_converged` | Solver reached `maxit` or failed gradient criteria | Increase `control = list(maxit = 800L)`, simplify sparse interactions/slopes, and check for near-boundary categories |
| `structural_information_unavailable` | Observed information matrix is singular or not positive definite | Usually accompanies rank deficiency or a likelihood boundary; resolve structural identifiability first |

### Contrasts (`mfrm_contrasts()`), DFF (`analyze_dff()`), Testlets, and G-studies

| Context | Status / Reason code | Meaning and action |
|----|----|----|
| Contrasts | `unidentified_contrast` / `Not identified` | Target contrast moves along a flat confounded direction; check `NextCheck`, cross criteria across panels, or anchor externally |
| Contrasts | `no_finite_contrast_mle` | Target contrast diverges along a likelihood boundary; check extreme score patterns in `summary(cmp)` |
| Contrasts | `scale_weakly_identified` | A GMFRM log-slope or log population SD has an SE above 3. Inspect the scale constraints, anchors, and amount of data per level before interpreting the contrast. |
| DFF (`eligibility`) | `below_min_obs`, `no_focal_ratings`, `no_reference_ratings` | Element fell below `min_obs` (`10` in [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md), `2` in [`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)); inspect `summary(dff)$support` and align `dff_min_obs` if needed |
| DFF (MH) | `no_common_rating_plan`, `no_common_strata`, `no_within_stratum_variation` | Exact plan + total-score matching left zero usable shared strata; inspect `summary(mh)$mh_persons` and `summary(mh)$screening` |
| DFF (Logistic) | `logistic_separation` | Complete or quasi-complete separation detected by LP check; report descriptive support counts or use `mml_lrt` / `raju_welch` |
| DFF (Saved) | `saved_mh_needs_refit`, `saved_split_refits_need_review`, `saved_logistic_needs_refit` | Object saved in an earlier build lacks current audit records; rerun [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md) or [`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md) on the original ratings |
| Testlets | `AtBoundary` / `AtUpperBound` | Estimated block or person variance hit `0` or upper limit `16`; its Wald interval is withheld while other components remain readable |
| Testlets | `quadrature_not_verified` / `quadrature_limit_unresolved` | Refit with `verify_quadrature = TRUE` (default) or inspect sparse block replication with [`check_mfrm_testlet_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.md) |
| G-study | `unstable_satterthwaite_df` | Satterthwaite degrees of freedom fell below `1` (component tiny relative to SE); interval endpoints are set to `NA` as a reporting guard |

## 3. Five reproducible scenarios and how to resolve them

### Scenario 1: Disconnected subsets (`disconnected_design`)

``` r

library(mfrmr)

disc <- data.frame(
  Person = c("P1", "P1", "P2", "P2", "P3", "P3", "P4", "P4"),
  Rater  = c("R1", "R2", "R1", "R2", "R3", "R4", "R3", "R4"),
  Score  = c(1, 2, 2, 3, 1, 2, 2, 3)
)
links_disc <- check_mfrm_connectivity(disc, "Person", "Rater", "Score")
c(connected = links_disc$connected, subsets = links_disc$n_subsets)
#> connected   subsets 
#>         0         2

fit_disc <- suppressWarnings(fit_mfrm(disc, "Person", "Rater", "Score", method = "JML"))
summary(fit_disc)$readiness[c("ready", "status", "reason_codes")]
#> $ready
#> [1] FALSE
#> 
#> $status
#> [1] "review_required"
#> 
#> $reason_codes
#> [1] "conditional_location_rank_deficient" "disconnected_design"                
#> [3] "structural_information_unavailable"  "structural_likelihood_boundary"     
#> [5] "structural_nonidentification"
```

**Fix**: Have at least one rater from `{R1, R2}` score examinees rated
by `{R3, R4}` (or vice versa), or link the subsets through external
anchors calibrated on a common scale.

### Scenario 2: Connected graph, rank-deficient design (`conditional_location_rank_deficient`)

``` r

sp <- readRDS(system.file("examples", "split-panels.rds", package = "mfrmr"))
links_sp <- check_mfrm_connectivity(
  sp, "Person", c("Rater", "Criterion"), "Score", design_rank = TRUE
)
c(connected = links_sp$connected, deficit = links_sp$design_rank$deficit)
#> connected   deficit 
#>         1         1

fit_sp <- suppressWarnings(
  fit_mfrm(sp, "Person", c("Rater", "Criterion"), "Score",
           method = "CML", rating_min = 1, rating_max = 5)
)
summary(fit_sp)$readiness$reason_codes
#> [1] "conditional_location_rank_deficient" "structural_information_unavailable" 
#> [3] "structural_boundary_not_checked"
```

**Fix**: Even though all examinees connect both panels, Panel A scores
only `C1, C2` and Panel B scores only `C3, C4`. Under `CML`,
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
still provides valid intervals for **within-panel** contrasts
(`A2 - A1`, `B2 - B1`) while withholding the confounded `PanelGap`. To
identify `PanelGap`, cross at least one shared criterion across panels
or anchor at least one criterion in each panel externally.

### Scenario 3: Accidental duplicate rows (`repeated_rating_cells_require_review`)

``` r

core <- load_mfrmr_data("example_core")
dup <- rbind(core, core[1:2, ])
fit_dup <- suppressWarnings(
  fit_mfrm(dup, "Person", c("Rater", "Criterion"), "Score", method = "JML")
)
summary(fit_dup)$readiness$reason_codes
#> [1] "repeated_rating_cells_require_review"
head(fit_dup$encoding$row_events)
#>   InputRow Column        Reason Retained
#> 1      769   <NA> repeated_cell     TRUE
#> 2      770   <NA> repeated_cell     TRUE
```

**Fix**: Inspect `fit$encoding$row_events` to locate the exact 1-based
input rows (`InputRow`) causing duplicates. Deduplicate accidental
double imports before fitting, or—if the duplicate rows represent
distinct scoring occasions—include an `Occasion` column or explicitly
declare `repeated_ratings = "independent"`.

### Scenario 4: Constant criterion or missing endpoint in `PCM` (`unobserved_step_category`)

``` r

sparse_panel <- expand.grid(
  Person = 1:5, Rater = c("R1", "R2"), Criterion = c("Content", "Organization")
)
sparse_panel$Score <- with(
  sparse_panel,
  ifelse(Criterion == "Organization", 4L, ifelse(Rater == "R1", pmin(Person, 4L), Person))
)

fit_pcm_bad <- suppressWarnings(
  fit_mfrm(sparse_panel, "Person", c("Rater", "Criterion"), "Score",
           model = "PCM", step_facet = "Criterion", method = "MML",
           rating_min = 1, rating_max = 5)
)
summary(fit_pcm_bad)$readiness$reason_codes
#> [1] "quadrature_sensitivity_not_stable"  "optimizer_not_converged"           
#> [3] "structural_information_unavailable" "structural_likelihood_boundary"    
#> [5] "unobserved_step_category"
```

**Fix**: Because every rating on `Organization` equals `4`,
`Organization` cannot calibrate its own free four-step `PCM` ladder.
Switch to a shared threshold ladder (`model = "RSM"`), tie steps via
`step_constraints`, or verify why `Organization` had zero variance in
the raw data.

### Scenario 5: Variance boundary in testlets and low Satterthwaite `df` in G-studies

``` r

op <- load_mfrmr_data("example_operational")
fit_t0 <- fit_mfrm_testlet(
  op, "Person", "Rater", c("Rater", "Criterion"), "Score",
  rating_min = 1, rating_max = 4
)
summary(fit_t0)$variance_intervals[, c("Component", "Estimate", "Lower", "Upper", "AtBoundary", "Status")]
#>               Component  Estimate     Lower    Upper AtBoundary
#> 2        PersonVariance 0.7465877 0.2219984 1.271177      FALSE
#> 3 TestletVariance:Rater 0.0000000        NA       NA       TRUE
#>              Status
#> 2         Estimated
#> 3 Variance boundary

gt <- mfrm_g_study(core, scores = "Score", person = "Person",
                   facets = c("Rater", "Criterion"), method = "urgenova")
ci_gt <- confint(gt)
data.frame(
  Component = rownames(ci_gt),
  Lower = ci_gt[, 1],
  Upper = ci_gt[, 2],
  Status = unname(attr(ci_gt, "status"))
)
#>                                         Component       Lower       Upper
#> Person                                     Person 0.226713365 0.571234407
#> Rater                                       Rater 0.008131560 0.671859233
#> Criterion                               Criterion 0.006776605 0.592307944
#> Person:Rater                         Person:Rater 0.004941776 1.556746806
#> Person:Criterion                 Person:Criterion          NA          NA
#> Rater:Criterion                   Rater:Criterion 0.000000000 0.004994485
#> Person:Rater:Criterion,e Person:Rater:Criterion,e 0.505701336 0.662353429
#> G                                               G 0.818879047 0.935715641
#> Phi                                           Phi 0.770718275 0.919965753
#>                                              Status
#> Person                    approximate_satterthwaite
#> Rater                     approximate_satterthwaite
#> Criterion                 approximate_satterthwaite
#> Person:Rater              approximate_satterthwaite
#> Person:Criterion          unstable_satterthwaite_df
#> Rater:Criterion          approximate_truncated_wald
#> Person:Rater:Criterion,e  approximate_satterthwaite
#> G                           approximate_logit_delta
#> Phi                         approximate_logit_delta
```

**Interpretation**: Neither case is an error. In `fit_t0`, the estimated
rater-block variance is `0` (`AtBoundary = TRUE`), so its Wald interval
is withheld while person variance and fixed facet locations retain valid
intervals. In `gt`, `Person:Criterion` is tiny relative to its SE
(`df < 1`), so `confint(gt)` reports `unstable_satterthwaite_df` rather
than printing an erratic upper bound. Always remember: **`NA` marks an
unavailable interval, never zero uncertainty.**

## Where to go next

- **[Applied
  Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md)**:
  Worked examples of confounded panels, missing assignment rosters
  (`expected_design`), and two-group DFF screening tables.
- **[Identification and Likelihood Boundaries for GMFRM Discrimination
  Slopes](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-slope-boundaries.md)**:
  Detailed audit of zero-slope and extreme-score boundaries in `GMFRM`.
- **[R User’s
  Companion](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.md)**:
  Writing automated `readiness$ready` gates in reproducible R pipelines.
