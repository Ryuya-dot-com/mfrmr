# Scoring performances with shared criterion ratings

Multiple criterion marks from one judge on one performance can reflect a common impression. For a new examinee, the practical questions are how wide a score interval to report and how well the observed ratings predict a further judge or task. The one-stage model gives each examinee a random effect for each block. The two-stage model gives each examinee a task effect and a further effect for each judge within that task. The fixed rater effect in both models describes the judge's average severity across examinees.

## Does the software compute the intended likelihood?

We summed the full joint probabilities on a small unbalanced design and compared them with the recursive implementation at the same quadrature nodes. Across 16 RSM and PCM checks covering positive and zero local variances, the largest absolute difference in a person's log likelihood was 1.78 × 10⁻¹⁵. The largest gradient discrepancy against independent numerical differentiation was 2.07 × 10⁻⁹. Fixing both local variances to zero reproduced the additive MML fit. Fixing one at zero reproduced the corresponding one-stage model. Across six reductions, log likelihoods differed by at most 8.0 × 10⁻¹³. [Fixed-parameter comparisons](fixed-integration.csv) · [Zero-variance fits](zero-variance-comparisons.csv)

TAM independently estimated freely varying parameters on matched designs. On the one-stage RSM and PCM data, the largest absolute difference in a reported parameter was 0.000034 and 0.000015, respectively. For the two-stage fits, TAM integrated over seven dimensions using 5,000 quasi-Monte Carlo nodes. The largest differences were in the task variance, 0.0217 and 0.0235 logit². Absolute differences in the total log likelihood were 0.502 and 0.520. These comparisons check the implementation on four datasets. The repeated-cohort study below addresses interval coverage. [TAM estimates, quadrature settings and differences](tam-comparisons.csv)

## What happens when scoring an independent cohort?

Each simulated dataset has four judges, four criteria and scores from 0 to 3. The RSM uses shared category steps and the PCM uses criterion-specific steps. The calibration and new cohorts are independent draws with ability mean 0.20 logit and variance 1 logit². The signed severity difference R1 minus R2 is +0.80 logit. On each dataset all candidate estimators see the same ratings.

| Design | Calibration | New-person scoring | Block reserved for prediction |
| --- | --- | --- | --- |
| All four judges cross all examinees | 120 people, 1,920 ratings | Three judges, 12 ratings | Fourth judge, four ratings |
| Two judge panels with 18 people in common | 120 people, 1,104 ratings | Two judges, eight ratings | One judge from the other panel, four ratings |
| Three tasks with a rotation of two judges per task | 90 people, 2,160 ratings | First two tasks, 16 ratings | Third task, eight ratings |

The first two designs vary the local judge variance over 0, 0.06, 0.31 and 0.64 logit². In the two-panel design, R1 and R2 both score 69 people. Its severity results apply to this within-panel comparison. In the three-task design the task variance is 0 or 0.30 and the judge-within-task variance is 0 or 0.40 logit², in all four combinations. The comparison includes additive MML, a task-only model and a task-plus-judge model.

A new-person interval conditions on the fitted calibration. Its target is the simulated ability or the expected score under the common reference plan, averaged over a new random block effect. A held-out log score measures the probability of the additional block given the observed blocks and the fitted calibration. Larger paired differences favor the indicated model. Fitting uses a 63-node ability rule for additive MML, a 31 × 15 rule for one free local variance, and a 25 × 13 × 11 rule for the full two-stage model. The free two-stage fits in the two conditions with both true variances positive use the specified grid without the finer-grid check. All other fits request quadrature verification. [Data generation, scoring and fit controls](simulate.R)

Each condition schedules 200 independent replicates. At 95% coverage this gives a Monte Carlo standard error of about 1.5 percentage points for the rater contrast. For person-level coverage the precision target is 0.5 percentage points, with uncertainty calculated across replicate cohorts. The tables retain the counts of scheduled, returned and covering intervals. For example, if a model returns a variance interval in 87 of 200 attempts and 85 cover, those rates are 85/87 among returned intervals and 85/200 across attempts. A fitted variance at zero is recorded as a boundary estimate. Variances fixed to zero by design are excluded from interval evaluation.

### How much precision did independent criterion marks appear to provide?

In the complete RSM design with a true judge-within-person variance of 0.31 logit² (C09), all 24,000 new examinees received an interval from each model. The additive interval covered the generating ability for 20,251 people (84.4%), with mean width 1.30 logits. The one-stage interval covered 22,632 (94.3%), with mean width 1.74. Ability point RMSE was similar, 0.460 and 0.457 logit. The change matters when deciding how much confidence to place in an individual score. Coverage for the expected rubric score on the reference plan was 21,564/24,000 (89.85%) and 22,694/24,000 (94.56%), respectively.

On the same 200 calibrations, the mean estimate of R1 minus R2 was 0.693 logit for additive MML and 0.796 for the one-stage model (truth +0.80). Model-based 95% intervals covered in 141 and 189 of 200 attempts, and person-clustered sandwich intervals covered in 166 and 190. The sandwich calculation allows the rater contrast's estimated sampling variability to change while retaining the fitted additive contrast.

The ranges below span the two rubric models and both judge assignments. They describe differences between designs. Each design has 200 independent calibrations and 24,000 scheduled people. The final column gives the paired difference in mean log probability for the four additional ratings from a held-out judge.

| True judge-within-person variance (logit²) | Additive ability coverage, all people | One-stage ability coverage, all people | One-stage ability coverage, returned intervals | Held-out gain per person |
| ---: | ---: | ---: | ---: | ---: |
| 0 | 94.7–94.8% | 93.7–95.1% | 95.1–95.2% | −0.0005 to approximately 0 |
| 0.06 | 92.8–93.2% | 93.8–94.7% | 94.3–94.7% | +0.0006 to +0.0037 |
| 0.31 | 84.4–86.1% | 94.3–94.7% | 94.3–94.7% | +0.068 to +0.074 |
| 0.64 | 75.0–78.8% | 93.9–94.6% | 93.9–94.6% | +0.166 to +0.205 |

At true variance zero, the one-stage model estimated exactly zero in 111–117 of 200 calibrations per design. It yielded usable person scores in 793 of 800 calibrations, compared with 800 of 800 for additive MML. Estimating the extra variance gave little predictive benefit there. At 0.31 and 0.64, retaining a shared effect substantially improved coverage and prediction on these repeated-judge designs. The generating variances are known in this simulation. For field data, examine the block assignment, interval availability and prediction on held-out performances before deciding how to score a future cohort. [Interval counts and Monte Carlo errors](intervals.csv) · [Point and predictive performance](performance.csv) · [Variance estimates and boundary counts](variances.csv)

### Which shared effect matters on the three-task assessment?

In the RSM condition with a task effect of variance 0.30 logit² and zero judge-within-task variance (C18), all three methods returned intervals for all 18,000 new people. Ability coverage was 79.1% with additive MML, 94.4% with the task-only model and 94.5% with the two-stage model. Modelling the shared task accounted for most of the difference.

When the dependence came from a judge's impression within a task (C19, variances 0 and 0.40 logit²), additive and task-only intervals covered for 14,406 and 16,152 of 18,000 people (80.0% and 89.7%). The full two-stage model covered for 16,843 of 17,820 people who received intervals (94.5%). Including the 180 people in two withheld calibrations gives 93.6% across everyone scheduled. The mean R1 minus R2 estimate was 0.669, 0.711 and 0.811 logit, respectively, for a true contrast of 0.80. A random effect shared by all judges of a task captures only part of the dependence specific to an individual judge.

With both sources of dependence present (task variance 0.30 and judge-within-task variance 0.40 logit²), all methods scored all 18,000 new people in each rubric model. In the RSM and PCM designs, respectively, ability coverage was 70.1% and 69.5% for additive MML, 90.5% and 90.3% for the task-only model, and 94.2% and 94.5% for the full model. The mean signed rater contrast was 0.604 and 0.603 logit with additive MML and 0.801 and 0.809 under the full model (truth +0.80). On the third task, the two-stage model gained 0.433 and 0.445 log units per person over additive MML (paired Monte Carlo SE 0.010 and 0.009). Expected-score intervals from both hierarchical models covered about 94% in these two conditions. The task-only model's expected-score coverage therefore gives an incomplete picture of its performance for ability or rater severity.

Across all 4,800 datasets (11,200 method fits), 11,168 fits met the inferential readiness checks. All 32 withheld fits remain in the scheduled denominators. For new-person ability and expected scores, the cluster-based Monte Carlo SE for coverage among returned intervals ranged from 0.14 to 0.37 percentage points. Across everyone scheduled it ranged from 0.14 to 1.33 points. Of the 112 condition-by-method-by-score summaries, 17 had an all-scheduled MCSE of at least 0.5 points. A withheld calibration affects the entire new cohort. Differences of a few tenths of a point in these cells provide too little precision to rank methods. The design addresses fixed calibrated judges, four rubric criteria and the stated task assignments. [All 11,200 fit records](runs.csv.gz) · [Interval denominators and Monte Carlo SEs](intervals.csv) · [Reasons for withholding inference](readiness.csv)

## Reproduce the calculations

The study used R 4.6.1, `pkgload` 1.5.3, `statmod` 1.5.2 and `TAM` 4.3-25 on macOS arm64. Run from the package repository root with its build dependencies installed. The independent integration and the repeated-cohort simulation can run separately. Set numerical-library threads to one when running multiple simulation workers. The last argument to `simulate.R full` is the number of workers. The runner saves each completed group of independent replicates and can resume from its checkpoints.

```sh
Rscript --vanilla inst/validation/testlet-rsm/hierarchical/check-integration.R
Rscript --vanilla inst/validation/testlet-rsm/hierarchical/summarize.R
VECLIB_MAXIMUM_THREADS=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 Rscript --vanilla inst/validation/testlet-rsm/hierarchical/simulate.R full 10
```

The summary script uses completed checkpoints when present and otherwise reads the archived replicate table. It verifies the condition grid, the full set of deterministic seeds, the paired estimators and both cohort sizes. Outputs go to `validation-results/hierarchical-testlet`, or the directory specified in `MFRMR_TESTLET_OUTPUT`.

In the [replicate table](runs.csv.gz), each row identifies a condition, seed and estimator. `vp` is the person variance, `v1` the outer block variance, and `v2` the judge-within-task variance when present. The variance interval suffixes `m` and `s` denote observed-information and person-clustered sandwich SEs. Variance interval provision and coverage are recorded as counts. Mean widths are available for the person, expected-score and rater-contrast intervals. The [readiness table](readiness.csv) records combinations of reasons for withholding a calibration. Fitting time excludes scoring of the new cohort.
