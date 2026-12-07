# Rater severity with a person-specific testlet

Can a shared effect for one rater's scores on one person recover a severity difference that the ordinary rating-scale model attenuates? In this small paired pilot, the mean estimated difference moved closer to the generating value of 0.8 logit under strong local dependence. With few people linking the raters, the size of the local variance was much harder to recover.

The [one- and two-stage RSM and PCM study](hierarchical/README.md) covers the package functions for scoring an independent cohort and predicting a held-out block. The pilot below documents the earlier one-stage prototype.

## Model and design

The development function `fit_testlet_rsm()` fits one ability per person, one independent normal effect per person and block, additive fixed facets and common rating-scale steps. It freely estimates the two variances. In this pilot the block is the rater within the person. The fixed rater effect describes severity across people. For criteria sharing an essay across assessors, the block identifier would be the essay instead. The pilot uses observed ratings with consecutive categories and one block per rating.

The existing halo study supplies the [generator](../rater-inference/rating-generators.R) and the [ordinary RSM fits](../rater-inference/halo-runs.csv.gz). We used its first 12 seeds, 4200001 through 4200012, in all four conditions. Each seed provides one independent dataset per condition. Each dataset has 180 people, two raters, three criteria and three score categories. All 180 people or only 18 people link both raters (1,080 or 594 ratings). Ability mean and variance are 0.4 and 1.44. Local SD is 0 or 0.8, giving local variance 0 or 0.64. The primary comparison is the paired change in R2 minus R1. We also recorded the two variance estimates, numerical usability and availability of a model-based interval for the contrast.

| People scored by both raters | True local variance | Mean ordinary contrast | Mean testlet contrast | Paired change (MCSE) | Mean local variance | Contrast intervals covering / returned / attempted |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 180 | 0 | 0.795 | 0.802 | +0.007 (0.003) | 0.040 | 6 / 6 / 12 |
| 18 | 0 | 0.838 | 0.841 | +0.003 (0.005) | 0.148 | 7 / 7 / 12 |
| 180 | 0.64 | 0.685 | 0.792 | +0.107 (0.011) | 0.713 | 12 / 12 / 12 |
| 18 | 0.64 | 0.675 | 0.773 | +0.098 (0.027) | 0.916 | 11 / 11 / 12 |

At true local variance 0.64, the mean 95% interval width increased from 0.572 to 1.006 logits across the complete and weak panels. On the weak panel the local variance estimates ranged from 0 to 2.31. All 36 available intervals covered. Even 12 successes in 12 independent datasets give an exact 95% Monte Carlo interval of approximately 74% to 100% for coverage. The pilot gives little precision for a coverage claim. When an estimated variance reached zero we retained the point estimate and withheld the regular normal interval. The [condition summaries](summary.csv) include the exact binomial uncertainty with each denominator, variance recovery and paired errors. Person-ability interval coverage and held-out prediction are separate questions.

## Numerical checks

For an example comparing model fit, prediction of a second rater's scores and the change in person uncertainty, see the [worked model comparison and writing applications](model-comparison.md).

The [applied linguistics designs](model-comparison.md#paired-speaking-pragmatics-and-longitudinal-intervention-studies) and [sport and arts examples](testlets-sport-arts.Rmd) are drafts for use after 0.4.0.

The [three-essay study](essay-study/README.md) tests whether ratings on two essays predict the same student's four ratings on a third. Its [protocol](essay-study/protocol.md) documents how published estimates and scoring designs informed the generating conditions.

### What changes with more testlets?

At each ability node, the kernel integrates each independent block effect separately, multiplies the block likelihoods and then integrates over ability. With `B` blocks per person and fixed block size, one likelihood evaluation uses `B × q_ability × q_block` block-node evaluations. A full Cartesian grid would have `q_ability × q_block^B` joint nodes. The reduction relies on one block per rating and independent block effects conditional on ability. [Cai, Yang and du Toit (2011)](https://pmc.ncbi.nlm.nih.gov/articles/PMC3150629/)

We checked whether the **number of nodes** still matters as a person's record grows. Two fixed binary response patterns repeat either a pair of high marks or one high and one low mark in each block. The threshold is zero, ability variance is 1 and block variance is 0.64. Independent adaptive integration of both one-dimensional integrals supplied the reference. The table gives the larger absolute error in the per-person log likelihood across the two patterns, with the same quadrature order on both axes.

| Blocks per person | 31 nodes | 61 nodes | 121 nodes |
| ---: | ---: | ---: | ---: |
| 3 | 2.23e-12 | 2.66e-15 | 4.44e-15 |
| 10 | 2.75e-6 | 2.66e-11 | 7.11e-15 |
| 30 | 8.35e-3 | 5.18e-5 | 2.73e-9 |

With 30 blocks, the mixed pattern had the larger error at 31 nodes. Increasing the order resolved the likelihood discrepancy in this example. These fixed-parameter calculations do not establish the order needed for fitted variances, standard errors or person scores on other designs. [Both patterns and all four orders](block-count.csv) · [Replay](check-block-count.R)

The [fitted quadrature pilot](quadrature-pilot/README.md) follows six simulated cohorts from 3 to 30 occasions. It compares variance estimates, availability of criterion-contrast SEs and person scores, and locates the source of the grid disagreement in the longest unresolved record.

On the same six cohorts, the [ability-interval comparison](quadrature-pilot/README.md#how-often-did-the-ability-intervals-contain-the-generating-ability) checks how often normal-approximation intervals contained the simulated ability. At 30 occasions the ordinary RSM covered 214 of 240 performers and the testlet RSM covered 228 of 240.

The prototype now computes the conditional likelihood and derivatives once for blocks with identical fixed-facet cells, scores and counts when the pattern table fits within the original cell count. Each independent block still contributes to its own person's likelihood. More diverse panels use the per-block calculation. For a long record, `quad_points = 181, inner_quad_points = 31` selects 181 nodes for ability and 31 for the block effect. Omitting `inner_quad_points` uses the same order on both axes. The fit records both orders in `fit$quadrature` and checks each at twice its order plus one before returning inference. [Timings and numerical comparisons](quadrature-pilot/README.md#faster-calibration-on-the-same-records)

### Calibration checks

- At fixed parameters, a direct three-dimensional density sum over the ability and two occasion effects reproduced the per-person marginal log likelihood at local variances 0, 0.000001 and 0.64. The largest absolute difference was 1.41e-12. The analytic gradient agreed with finite differences, including the right derivative at zero. Designs with one block per person or one rating per block were rejected. [Checks](check-numerics.R) · [Results](numerics.csv)
- With the local variance fixed to zero, the current ordinary RSM and the testlet fit agreed on the log likelihood, fixed facets, steps, person EAPs, population mean and variance on both panels. The largest absolute difference was 4.08e-8. The prototype centers the reported steps and translates the population mean and EAPs to the ordinary RSM origin. The raw optimizer coordinates retain mean zero and freely located steps.
- On one complete positive-variance dataset, TAM 4.3-25 freely estimated the severity, criteria, thresholds, ability variance and common local variance. Its two independent block effects had equal variances and zero covariance with ability. Across the estimators, the absolute differences were 0.000006 logit for the rater contrast, 0.000034 logit² for the local variance and 0.000112 for the log likelihood. This is one matched free calibration. [TAM comparison](tam-comparison.csv) · [Model specification](check-tam.R)
- All 48 primary optimizations converged. Of these, 43 met the numerical and information criteria using 31 or 61 quadrature nodes, checked again at twice the order plus one. We diagnosed the five remaining cases on the original data. Three with grid disagreement passed at order 121. For the two with stable quadrature and projected gradient just above 1e-5, a tighter L-BFGS-B stopping criterion at order 61 sufficed. All five passed the original acceptance tolerances. The table includes the targeted rechecks. Those rechecks use the same observations and add no independent replications. [Primary attempts](attempts.csv) · [Primary summaries](primary-summary.csv) · [Five rechecks](rechecks.csv)

## Run locally

From the repository root, install the development build in the chosen R library. The pilot used the November 30 development tree at base revision `6ae810c` with local changes, R 4.6.1 on macOS arm64, statmod 1.5.2 and one numerical thread. The testlet input checks and optimizer derive from revision `641867d`. The scripts and outputs live outside the CRAN source archive.

```sh
Rscript --vanilla inst/validation/testlet-rsm/check-numerics.R
Rscript --vanilla inst/validation/testlet-rsm/pilot.R primary
Rscript --vanilla inst/validation/testlet-rsm/pilot.R recheck
Rscript --vanilla inst/validation/testlet-rsm/check-tam.R
```

For a single calibration with the study data, inspect numerical readiness, the estimated variance and the rater contrast together.

```r
source("inst/validation/testlet-rsm/fit.R")
source("inst/validation/rater-inference/rating-generators.R")
ratings <- halo_ratings("RSM", "complete", .8, 4200001L)
fit <- fit_testlet_rsm(ratings, "Person", "Score", "Rater",
                       facets = c("Rater", "Criterion"), score_levels = 0:2)
c(ready = fit$checks$NumericalReady, information = fit$checks$InformationPositive)
c(local_variance = fit$testlet_variance, rater_difference = unname(diff(fit$facets$Rater)))
```
