# Simulation Studies, Design Precision, and Fast C++ Batch Estimation

Before deploying a new sparse rating assignment—or before trusting Wald
confidence intervals in a short panel—it pays to test your design by
simulation. `mfrmr` includes a self-contained simulation and
batch-estimation toolkit in C++:

- **`simulate(fit, ...)`**: Generates replicated integer rating matrices
  directly from a fitted `RSM` or `PCM` calibration on either the
  original assignment or any new candidate assignment (`newdata`).
- **`mfrm_batch_fit(..., score_matrix = ..., threads = ...)`**:
  Calibrates tens to thousands of replicated datasets in parallel across
  native C++ `std::thread` workers, isolating per-replicate failures
  without aborting the batch.
- **`mfrm_testlet_batch_fit(..., FUN = ...)`**: Runs verified
  random-testlet batches while streaming user-defined summaries (`FUN`)
  to keep memory footprints small.
- **`mfrm_analysis(..., bootstrap = ..., threads = ...)`**: Runs
  conditional parametric bootstrap refits inside an end-to-end workflow.

## 1. Reporting standards for interval and power simulations

Whenever you evaluate a rating design or estimator by Monte Carlo
simulation, **preserve the full denominator** across replications for
every condition and target estimand:

| Quantity | Formula / meaning | Why it matters |
|----|----|----|
| `Attempted` ($`R`$) | Total planned replications | Never silently drop failed or withheld runs from the denominator |
| `Converged` | Replications where the optimizer converged | Separates solver failures from statistical non-identifiability |
| `Provided` ($`R_{\text{prov}}`$) | Replications returning a finite, inference-ready interval | Tracks availability rate ($`R_{\text{prov}} / R`$) |
| `Covered` | Number of finite intervals containing the generating contrast | Retains the numerator for both coverage estimates |
| `Availability` | `Provided / Attempted` | Fraction of all trials that yielded an interval |
| `ConditionalCoverage` | $`\text{Covered} / R_{\text{prov}}`$ | Coverage among returned intervals |
| `OverallCoverage` | $`\text{Covered} / R`$ | Share of all planned trials yielding a covering interval |
| `MeanWidth` | Mean of `Upper - Lower` across provided intervals | Measures practical precision alongside coverage |
| `OverallMCSE` | $`\sqrt{\hat{p}(1 - \hat{p}) / R}`$ | Quantifies Monte Carlo uncertainty (e.g., at $`p = 0.95`$, $`R = 500`$ gives $`\text{MC\_SE} \approx 1.0\%`$) |

## 2. Simulating candidate designs from a pilot calibration (`simulate()`)

Fit a pilot `MML` calibration on `example_core` (`48` examinees, `4`
raters, `4` criteria), then compare two candidate operational
assignments using the exact same pilot rater severities, criterion
difficulties, thresholds, and cohort ability distribution
(`ability = "population"` draws a fresh ability vector per replication):

1.  **Full crossed plan (`16` ratings / examinee)**: All `4` raters
    score all `4` criteria.
2.  **Incomplete two-rater plan (`8` ratings / examinee)**: Each
    examinee is assigned `2` of the `4` raters in a balanced rotating
    pair across all `4` criteria (halving total rating workload).

``` r

library(mfrmr)

pilot_data <- load_mfrmr_data("example_core")
pilot_fit <- fit_mfrm(
  pilot_data,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "MML",
  rating_min = 1,
  rating_max = 4
)

# Target estimand: true pilot severity gap R04 minus R02 (logits)
true_gap <- subset(pilot_fit$facets, Facet == "Rater" & Level == "R04")$Estimate -
  subset(pilot_fit$facets, Facet == "Rater" & Level == "R02")$Estimate
true_gap
#> [1] 0.6189956

# Construct a balanced 2-rater incomplete roster on the same 48 examinees
persons <- unique(pilot_data$Person)
rater_pairs <- combn(c("R01", "R02", "R03", "R04"), 2)
pair_idx <- rep(seq_len(ncol(rater_pairs)), length.out = length(persons))
keep_pair <- mapply(
  function(p, r) r %in% rater_pairs[, pair_idx[match(p, persons)]],
  pilot_data$Person, pilot_data$Rater
)
sparse_roster <- pilot_data[keep_pair, c("Person", "Rater", "Criterion")]

# Pair the assignments by retaining exactly the same simulated scores on shared rows.
# Thirty replications illustrate the calculations. Choose a study size by target precision.
n_reps <- 30L
sim_full <- as.matrix(simulate(pilot_fit, nsim = n_reps, seed = 20261,
                               newdata = pilot_data, ability = "population"))
sim_sparse <- sim_full[keep_pair, , drop = FALSE]
stopifnot(nrow(sim_full) == 768L, nrow(sim_sparse) == nrow(sparse_roster),
          nrow(sim_sparse) == 384L)
c(FullRows = nrow(sim_full), SparseRows = nrow(sim_sparse), Replications = n_reps)
#>     FullRows   SparseRows Replications 
#>          768          384           30
```

## 3. Parallel C++ batch calibration (`mfrm_batch_fit()`) and contrast audit

Calibrate all `30` replications of each design with
`mfrm_batch_fit(..., threads = 2L)` and evaluate the `R04 - R02`
contrast against a `±0.30` logit practical tolerance band:

``` r

evaluate_plan <- function(roster, score_mat, label, true_val, tolerance = 0.30) {
  roster_in <- roster
  roster_in$Score <- score_mat[, 1L]
  fits <- mfrm_batch_fit(
    roster_in,
    person = "Person",
    facets = c("Rater", "Criterion"),
    score = "Score",
    score_matrix = score_mat,
    model = "RSM",
    method = "MML",
    rating_min = 1,
    rating_max = 4,
    threads = 2L,
    return_fits = TRUE
  )
  rows <- lapply(seq_along(fits), function(i) {
    f <- fits[[i]]
    if (is.null(f) || !isTRUE(f$converged)) {
      return(data.frame(
        Plan = label, Rep = i, Converged = FALSE, Provided = FALSE,
        Estimate = NA_real_, Lower = NA_real_, Upper = NA_real_,
        Width = NA_real_, Covered = NA, Decision = NA_character_,
        Reason = "fit_failed_or_not_converged"
      ))
    }
    cmp <- mfrm_contrasts(
      f, list(R04_vs_R02 = c(R04 = 1, R02 = -1)),
      facet = "Rater", tolerance = tolerance
    )$estimates[1L, ]
    prov <- identical(cmp$Status, "provided") && is.finite(cmp$Lower) && is.finite(cmp$Upper)
    data.frame(
      Plan = label,
      Rep = i,
      Converged = TRUE,
      Provided = prov,
      Estimate = cmp$Estimate,
      Lower = cmp$Lower,
      Upper = cmp$Upper,
      Width = if (prov) cmp$Upper - cmp$Lower else NA_real_,
      Covered = if (prov) (cmp$Lower <= true_val && true_val <= cmp$Upper) else NA,
      Decision = if (prov) cmp$Decision else NA_character_,
      Reason = cmp$DecisionReason
    )
  })
  do.call(rbind, rows)
}

res_full   <- evaluate_plan(pilot_data[, c("Person", "Rater", "Criterion")], sim_full,
                            "Full (4 raters, 16 ratings/person)", true_gap)
res_sparse <- evaluate_plan(sparse_roster, sim_sparse,
                            "Sparse (2 raters, 8 ratings/person)", true_gap)
sim_all <- rbind(res_full, res_sparse)

summarize_plan <- function(df) {
  n_att  <- nrow(df)
  n_conv <- sum(df$Converged)
  n_prov <- sum(df$Provided)
  n_cov  <- sum(df$Covered, na.rm = TRUE)
  n_rev  <- sum(df$Decision == "review", na.rm = TRUE)
  p_cond <- if (n_prov > 0) n_cov / n_prov else NA_real_
  p_ov   <- n_cov / n_att
  data.frame(
    Plan = df$Plan[1L],
    Attempted = n_att,
    Converged = n_conv,
    Provided = n_prov,
    Covered = n_cov,
    Availability = n_prov / n_att,
    ConditionalCoverage = p_cond,
    ConditionalMCSE = if (n_prov > 0) sqrt(p_cond * (1 - p_cond) / n_prov) else NA_real_,
    OverallCoverage = p_ov,
    OverallMCSE = sqrt(p_ov * (1 - p_ov) / n_att),
    MeanWidth = if (n_prov > 0) mean(df$Width[df$Provided]) else NA_real_,
    ReviewRate = n_rev / n_att
  )
}

summary_tbl <- rbind(summarize_plan(res_full), summarize_plan(res_sparse))
stopifnot(all(with(summary_tbl, Covered <= Provided & Provided <= Converged &
                   Converged <= Attempted & Attempted == n_reps)))
knitr::kable(summary_tbl[1:6], digits = 3, row.names = FALSE)
```

| Plan | Attempted | Converged | Provided | Covered | Availability |
|:---|---:|---:|---:|---:|---:|
| Full (4 raters, 16 ratings/person) | 30 | 30 | 30 | 29 | 1 |
| Sparse (2 raters, 8 ratings/person) | 30 | 30 | 30 | 30 | 1 |

``` r

knitr::kable(summary_tbl[c(1, 7:12)], digits = 3, row.names = FALSE)
```

| Plan | ConditionalCoverage | ConditionalMCSE | OverallCoverage | OverallMCSE | MeanWidth | ReviewRate |
|:---|---:|---:|---:|---:|---:|---:|
| Full (4 raters, 16 ratings/person) | 0.967 | 0.033 | 0.967 | 0.033 | 0.540 | 0.700 |
| Sparse (2 raters, 8 ratings/person) | 1.000 | 0.000 | 1.000 | 0.000 | 0.902 | 0.233 |

``` r

if (any(!sim_all$Provided)) {
  print(with(subset(sim_all, !Provided), table(Plan, Reason, useNA = "ifany")))
}
```

Each row in the two panels uses the same simulated performance and the
same responses wherever assignments overlap. The solid line shows the
generating gap. Dotted lines mark the tolerance limits. A provided
interval entirely outside the band triggers review, one entirely inside
supports equivalence, and one crossing a limit leads to a hold.
`ReviewRate` uses all attempted replications as its denominator.

``` r

sim_plot <- sim_all[sim_all$Provided, ]
sim_plot$DecisionLabel <- factor(sim_plot$Decision, levels = c("review", "hold", "equivalent"),
                                 labels = c("Review", "Hold", "Equivalent"))

ggplot2::ggplot(
  sim_plot,
  ggplot2::aes(x = Estimate, y = Rep, colour = DecisionLabel, shape = DecisionLabel)
) +
  ggplot2::geom_vline(xintercept = true_gap, linetype = "solid", colour = "#0f172a", linewidth = 0.65) +
  ggplot2::geom_vline(xintercept = c(-0.30, 0.30), linetype = "dotted", colour = "#64748b", linewidth = 0.7) +
  ggplot2::geom_errorbar(ggplot2::aes(xmin = Lower, xmax = Upper), orientation = "y", width = 0.0, alpha = 0.85) +
  ggplot2::geom_point(size = 1.8) +
  ggplot2::facet_wrap(~ Plan) +
  ggplot2::scale_colour_viridis_d(option = "D", end = 0.75) +
  ggplot2::scale_shape_manual(values = c(Review = 16, Hold = 17, Equivalent = 15)) +
  ggplot2::labs(
    x = "Estimated R04 minus R02 contrast (logits)",
    y = "Simulated replication",
    colour = "Tolerance decision",
    shape = "Tolerance decision"
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(
    legend.position = "bottom",
    strip.background = ggplot2::element_rect(fill = "#f8fafc", colour = "#cbd5e1")
  )
```

![Paired 95 percent intervals for the R04 minus R02 severity gap under
four-rater and two-rater assignments. Vertical lines mark the generating
gap and both tolerance
limits.](simulation-and-batch_files/figure-html/sim-intervals-plot-1.png)

For the generating gap of 0.619 logits, mean interval width was 0.540
logits with four raters and 0.902 with two. The frequency of review was
70.0% and 23.3%, respectively. Both workload and overlap between raters
changed.

Thirty replications give little precision for assessing 95% coverage. If
the underlying proportion is 0.95, the Monte Carlo standard error over
30 independent trials is about 4 percentage points. A target standard
error of 0.5 percentage points at that proportion calls for about 1,900
trials. For conditional coverage, plan for that many **returned
intervals**. When comparing the plans, account for pairing by computing
differences within each replication.

### Compact batch mode (`return_fits = FALSE`)

When you only need convergence counts, log-likelihoods, and readiness
status across thousands of runs without holding every `mfrm_fit` object
in memory, set `return_fits = FALSE`:

``` r

compact <- mfrm_batch_fit(
  pilot_data, "Person", c("Rater", "Criterion"), "Score",
  score_matrix = sim_full[, 1:10],
  model = "RSM", method = "CML",
  rating_min = 1, rating_max = 4,
  threads = 2L, return_fits = FALSE
)
head(compact[, c("Replicate", "Converged", "LogLik", "RetainedRows")], 5)
#>   Replicate Converged    LogLik RetainedRows
#> 1         1      TRUE -689.5101          768
#> 2         2      TRUE -718.7664          768
#> 3         3      TRUE -737.5478          768
#> 4         4      TRUE -710.9340          768
#> 5         5      TRUE -698.9604          768
```

## 4. Memory-efficient testlet batches (`mfrm_testlet_batch_fit()`)

For random-testlet simulations,
[`mfrm_testlet_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
reuses the pre-encoded hierarchical assignment structure across columns
and accepts `FUN` so only the summary returned by `FUN(fit)` is stored
(including failed replicates). Keeping the default
`verify_quadrature = TRUE` ensures independent starts and quadrature
verification on every column:

``` r

testlet_reps <- mfrm_testlet_batch_fit(
  pilot_data,
  score_matrix = sim_full[, 1:3],
  person = "Person",
  testlet = "Rater",
  facets = c("Rater", "Criterion"),
  model = "RSM",
  rating_min = 1,
  rating_max = 4,
  verify_quadrature = TRUE,
  include_fair = FALSE,
  FUN = function(f) {
    data.frame(
      Converged = isTRUE(f$converged),
      Ready = isTRUE(f$readiness$ready),
      PersonVar = unname(f$person_variance),
      TestletVar = unname(f$testlet_variance[1L])
    )
  }
)
do.call(rbind, testlet_reps)
#>   Converged Ready PersonVar TestletVar
#> 1      TRUE  TRUE 1.4514333 0.00000000
#> 2      TRUE  TRUE 0.9236365 0.00000000
#> 3      TRUE  TRUE 0.8163811 0.04448576
```

Setting `include_fair = FALSE` skips per-person fair-score projection
during batch calibration when you only need variance components and
structural parameters.

## 5. Conditional parametric bootstrap inside `mfrm_analysis()`

To run a conditional parametric bootstrap directly on an operational
calibration—holding the fitted probabilities fixed, resampling ratings,
and refitting with the identical model and estimator—pass `bootstrap`
and `threads` to
[`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
or
[`step_mfrm_measure()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_measure.md):

``` r

wf_boot <- mfrm_analysis(
  pilot_data,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML",
  bootstrap = 200L,
  threads = 2L
)
summary(wf_boot)$bootstrap
```

Always check the requested versus usable refit counts reported per facet
level in `summary(wf_boot)$bootstrap` before reporting percentile
intervals.

## Where to go next

- **[Troubleshooting Readiness Checks and Withheld
  Inference](https://ryuya-dot-com.github.io/mfrmr/articles/troubleshooting-readiness.md)**:
  Interpret `reason_codes` and replicate failure logs recorded in
  `attr(result, "errors")`.
- **[Choosing an
  Estimator](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md)**:
  Compare `JML`, `MML`, `CML`, and `JML_jeffreys` bias and dispersion
  across short vs. long panels.
- **[R User’s
  Companion](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.md)**:
  Build reproducible pipelines with
  [`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md),
  [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md),
  [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md),
  and [`saveRDS()`](https://rdrr.io/r/base/readRDS.html).
