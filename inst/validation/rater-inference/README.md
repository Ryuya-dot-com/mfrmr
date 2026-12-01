# Rater interval coverage and local cell screening

For a named rater's group difference, the [unequal-panel study](group-simulation.md#results)
reports interval coverage, false positives and power at 12, two and zero
group-B examinees rated by R01. The studies below address person-by-rater
local dependence and screening many cells.

## Design fixed before the production run

Use the installed mfrmr 0.4.0 development version. The session records
list the R and package versions.
Use default MML, including the estimated normal person population, EAP scores
and automatic quadrature. Use 1,000 independent datasets per condition and
0.05 two-sided tests. Pair the draws across halo models, assignments and
SDs. For bias, pair the three effect sizes within each cell size and use
separate seeds for 50 and 100 ratings per cell. Retain the seed, readiness, warnings, errors and available results.
These rates describe the fixed, named raters in the assignments below.
The two-replicate code check used the first two seeds of the production run.

* **Halo.** Draw 180 person abilities from N(0.4, 1.2²). Raters R1 and R2
  have severities −0.4 and +0.4. Three criteria have difficulties −0.5,
  +0.1 and +0.4. Use a 0–2 rubric with centred steps (−a, a), where a is
  0.7 in the RSM and 0.45, 0.8 or 1.15 by criterion in the PCM. Add a
  normal person-by-rater effect of SD 0, 0.4 or 0.8 to the predictor for all
  three criteria. Fit the corresponding additive model. In the complete
  panel both raters see all persons. In the weak link they share 18, and
  each sees 81 additional persons. Use the same draws, subsetting the complete
  panel. The target R2 − R1 is +0.8 logit. For both ModelSE and the
  person-clustered SandwichSE, use the full rater covariance to form a 95%
  Wald interval. With two sum-centred raters its endpoints must equal twice
  those from the public R2 interval extractor.
* **Cell screening.** Eight raters and five criteria form one family of 40.
  Each person receives all five criteria from two adjacent raters in a
  balanced circular assignment. With 200 or 400 persons, every cell has
  respectively 50 or 100 ratings. Abilities follow N(0,1). Severity spans
  −0.4 to 0.4 and difficulty −0.3 to 0.3, both equally spaced. Generate
  RSM ratings on 0–4 with steps −1.3, −0.4, 0.4, 1.3. Add severity 0,
  0.25 or 0.5 logit to R4 × C3 alone. Fit the additive RSM and call
  `estimate_bias()` with its local cell test and default Holm correction.
  The generating interaction after double centring is
  `delta * (1 - 1/8) * (1 - 1/5)` at the target. This is a reference for a
  joint zero-margin interaction. The local screen holds the estimated
  additive calibration and person scores fixed and has a different estimand.

Report attempts, convergence, inference readiness and availability. Report
coverage or detection among available results and over all attempts.
Use exact binomial 95% Monte Carlo intervals and binomial MCSE for binary
outcomes. For the null fraction of false positives across 40 cells, treat
each complete dataset's rejection fraction as one observation and use its
between-dataset SE and a t interval. Familywise error is the proportion of
complete null families with any rejection. Target power is the proportion
rejecting R4 × C3 under the alternative. Incomplete families cannot count as
clean negatives. Report empirical SD alongside mean reported SE.

For a cell-fraction outcome, `event_per_attempt` is the sum of the evaluable
dataset fractions divided by attempts. For binary outcomes it is the number
of observed events divided by attempts.

A control with fewer than 99% available intervals or with a Monte Carlo
interval wholly outside the 0.93–0.97 coverage band warrants investigation.
The simulation describes the current screen and intervals. Changes to the
statistical defaults require evaluation of a specified alternative. The
person-block bootstrap, centered residual-correlation screen, pairwise tests,
joint omnibus test and group DFF are separate studies.

## Reproduction

From the checkout, install the development package and run the following with
its R library first on the search path. The worker argument can be set to one
on every platform. Each replicate sets its own seed. The first replicate in
each condition also checks the workflow extraction. Halo checks both printed
R2 interval endpoints, and cell screening checks both target p-values.

```sh
Rscript --vanilla inst/validation/rater-inference/simulate.R halo 1000 1 validation-results/rater-inference
Rscript --vanilla inst/validation/rater-inference/summarize.R halo 1000 validation-results/rater-inference
Rscript --vanilla inst/validation/rater-inference/simulate.R bias 1000 1 validation-results/rater-inference
Rscript --vanilla inst/validation/rater-inference/summarize.R bias 1000 validation-results/rater-inference
```

The weekly workflow uses two workers per study, compares the first dataset
in each condition to the stored estimates, SEs and target p-values (absolute
tolerance 0.0001), and archives each run. This replay detects implementation
changes. Coverage and power use the independently generated data and known
model parameters described above.
The local full runs used three workers for halo and four for bias on macOS
arm64. [Workflow](../../../.github/workflows/halo-intervals.yaml) ·
[Simulation](simulate.R) · [Summaries](summarize.R) ·
[Halo environment](halo-session.txt) · [Bias environment](bias-session.txt)

## Halo results

All 12,000 fits converged, were inference-ready and provided both intervals.
Each percentage below uses 1,000 independent datasets. Within a table entry,
the first percentage uses ModelSE and the second uses SandwichSE.

| Model | Assignment | SD 0 | SD 0.4 | SD 0.8 |
| --- | --- | ---: | ---: | ---: |
| RSM | Complete | 95.5 / 95.3 | 93.1 / 94.4 | 75.9 / 85.2 |
| PCM | Complete | 95.4 / 94.7 | 93.5 / 95.3 | 76.4 / 87.4 |
| RSM | 18 shared persons | 95.7 / 95.8 | 95.5 / 95.6 | 93.4 / 95.7 |
| PCM | 18 shared persons | 95.1 / 95.2 | 94.9 / 94.4 | 92.5 / 94.5 |

At halo SD 0.8 under complete crossing, the RSM contrast averaged 0.694
against the generating 0.8. Mean SandwichSE (0.123) tracked the empirical SD
(0.121), while the interval was centred on an attenuated estimate. The
95% Monte Carlo interval for its 85.2% coverage was 82.8–87.3%. The PCM
contrast averaged 0.698, with sandwich coverage 87.4% (85.2–89.4%).
On the weak link, the mean RSM sandwich interval width was 0.931 logit,
compared with 0.484 under complete crossing. The greater coverage there
came with lower precision and smaller point bias. Interpret coverage jointly
with width and the assignment. [Interval results](halo-coverage.csv) ·
[Attempt records](halo-runs.csv.gz)

## Local cell screening results

All 6,000 additive RSM fits converged, were inference-ready and produced all
40 cell tests. Each entry is a percentage from 1,000 independent datasets per
condition, shown as raw / Holm-adjusted.

| Ratings per cell | Null false positives per cell | Null families with any false positive | Target detected at 0.25 logit | Target detected at 0.5 logit |
| ---: | ---: | ---: | ---: | ---: |
| 50 | 1.47 / 0.0025 | 43.0 / 0.1 | 14.8 / 0.2 | 59.0 / 6.8 |
| 100 | 1.64 / 0.0050 | 45.9 / 0.2 | 31.0 / 1.7 | 91.6 / 38.6 |

At 100 ratings per cell the null raw tests flagged 657 of 40,000 cells
in 459 of 1,000 datasets. Holm flagged two cells in two datasets. The 95%
Monte Carlo interval was 1.51–1.78% for raw per-cell error, accounting for
the dependence within a dataset, and 0.024–0.721% for Holm familywise error.
The 0.5-logit target was detected in 916 datasets using the raw test
(89.7–93.2%) and in 386 using Holm (35.6–41.7%). The target's mean local
estimate was 0.344 logit, close to the projected 0.350 on this design.
Its mean curvature SE was 0.110 and its empirical SD was 0.092.

On this specified assignment, Holm adjustment therefore costs substantial
power. The 38.6% is power for a single named cell after screening
a 40-cell family. The workflow's displayed pairwise contrasts and group
DFF tests answer other questions. Removing the adjustment would also raise
the probability of a false flag anywhere in this null family. [Error and
power with Monte Carlo uncertainty](bias-rates.csv) ·
[Target estimates and SEs](bias-target.csv) · [Attempt records](bias-runs.csv.gz)
