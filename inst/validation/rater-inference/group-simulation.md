# Rater-by-group inference with unequal overlap

## Design set before the run

Can a nominal 95% model-based interval cover the true R01 severity contrast
(group A minus B), and does a 5% test flag the interaction when it is absent?
Use the 0.4.0 facet formula and the assignments in the independent
immer/TAM replay. In the original
example 48 people in two groups of 24 receive four tasks from two of four
raters. R01 scores 12 group-B people. Keep those 12, only the first two, or
none, giving 384, 344 or 336 ratings. The numbers of raters in both groups
are four, four and three. The deterministic thinning changes both overlap and
rating count. All conditions use a declared 1–4 rubric.

Generate a locally independent RSM with person SD 1, rater severities
(−.45, −.15, .15, .45), alphabetical task difficulties (−.6, −.2, .2, .6)
and shared steps (−1, 0, 1). Cross the true group mean difference B minus A
(0 or .6 logits, means symmetric about zero) with the true R01 A-minus-B
severity contrast (0 or .5 logits). Each other rater has contrast minus one
third of R01's. Within each rater, the two group effects sum to zero. Generate
each category from its adjacent logits independently of the fitting code.

Use 1,000 independent seeds per condition. Replicate i uses seed 8100000+i.
Within each replicate share latent standard normals and uniform draws across
conditions, then subset the same ratings and pair the three fitting methods.
Compare CML, MML with a common estimated normal population, and MML with
group-specific means and a shared estimated SD. The common-population MML is
deliberately misspecified when the true means differ. At zero overlap,
the full interaction is structurally unidentified for CML and group-mean
MML in this design. Audit what the package returns there and count these
attempts as unavailable for scientific inference.

For every fit record convergence, readiness, the target estimate and its
full-covariance Wald SE, and reasons for withholding inference. Compare the
full fit with a reduced fit on the same ratings and population specification
using the public three-df likelihood-ratio test (LRT). The reduced model
keeps Group as a dummy facet. Run it when the full model returns eligible
inference. Report the prespecified R01 Wald rejection separately from the
omnibus LRT. Under the null these are false positives; under .5 they measure
power. A single prespecified contrast requires no multiplicity adjustment.

For each condition and method report attempts, converged fits, finite usable
intervals, covered intervals, width, bias, interval coverage and test rejection
both among available results and per attempt. Use exact 95% binomial Monte
Carlo intervals and MCSEs for proportions. At 1,000 available replications
MCSE is about 0.69 percentage points near 5% or 95%, and at most 1.59 points.
As in the earlier rater study, investigate interval availability below 99% in
identified, correctly specified conditions or a Monte Carlo interval wholly
outside .93–.97 coverage (analogously .03–.07 rejection under the null).
These are descriptive investigation criteria, not simultaneous significance
tests. Pairing does not multiply the number of independent replications.

The study runs outside CRAN checks. It evaluates a fixed panel, four-category
RSM, and model-based SEs. Each seed can reconstruct a dataset. Retain package
and run provenance, checkpoint completed seeds, and reuse completed work.

## Results

There were 36,000 full-model attempts across 1,000 independent seeds and 36
paired conditions. Of 28,000 attempts with an identifiable contrast, 27,914
returned a finite Wald interval and a three-df LRT. Each percentage in the
table uses the available results for that method and condition. The count in
parentheses is the denominator when fewer than 1,000 results were available.

**When the true group means differed by 0.6 logits**

| R01 group-B people | Method | 95% coverage, true contrast 0 | R01 false positives | Omnibus false positives | R01 power at +0.5 |
| ---: | --- | ---: | ---: | ---: | ---: |
| 12 | CML | 95.2% | 4.8% | 6.2% | 42.5% |
| 12 | MML, common mean | 95.3% | 4.7% | 7.1% | 43.5% |
| 12 | MML, group means | 95.0% | 5.0% | 7.2% | 44.3% |
| 2 | CML | 95.2% (987) | 4.8% (987) | 6.2% (987) | 12.3% (982) |
| 2 | MML, common mean | 90.9% | 9.1% | 8.6% | 6.3% |
| 2 | MML, group means | 95.5% (992) | 4.5% (992) | 6.7% (992) | 15.1% (987) |
| 0 | CML or MML with group means | Unidentified | — | — | — |
| 0 | MML, common mean | 53.1% | 46.9% | 32.4% | 26.9% |

With no R01–B ratings, the common-mean model attributed a mean contrast of
−1.887 logits to R01 when its true contrast was zero. Its Wald false-positive
rate was 469/1,000 (95% exact Monte Carlo interval 43.8–50.0%). At two people
the bias was −0.282 logits and the false-positive rate was 91/1,000
(7.4–11.1%). At 12 people the estimate averaged less than 0.001 logit from
zero. The three-df LRT asks whether *any* rater differs between groups, so
its rejection rate has a different interpretation from the R01 test.

When the groups really had equal means and R01 scored nobody in B, the
common-mean MML interval covered zero in 945/1,000 datasets. Its mean width
was 3.94 logits and it detected a +0.5 contrast in only 90/1,000. In this
design the missing cell makes the MML conclusion depend on the assumed
group distribution even when every fit converges and returns an interval.

Sparse links also cost precision in correctly specified fits. With a
0.6-logit group gap and a +0.5 contrast, reducing R01–B overlap from 12
people to two took the mean CML interval width from 1.16 to 2.31 logits and
power from 425/1,000 to 121/982 (12.1% per attempt). With group-specific
means, MML power fell from 443/1,000 to 149/987. Since thinning also
removed 40 ratings, these differences describe the combined change in the
assignment. They do not establish a minimum panel size.

At two people, 53/4,000 CML fits and 33/4,000 group-mean MML fits withheld
intervals. All 86 reported a likelihood boundary; the 33 MML fits also
reported sensitivity to quadrature. Three CML conditions and one MML
condition fell below the prespecified 99% availability criterion. For
correctly specified, identified models, interval coverage among available
results was 94.0–96.0%. With equal true means and 12 people, the omnibus
null rejection rates were 7.6–7.8% at nominal 5%. Their Monte Carlo
intervals overlap the prespecified 3–7% investigation band.

## CML intervals for an empty rater-by-group cell

Before correction, all 4,000 zero-overlap CML fits reported optimizer
convergence and 998 reported inference readiness. Those 998 finite contrast
SEs ranged from 6.82 to 24.66 million logits. One seeded fit also returned
finite public interaction intervals exceeding ±10 million logits for R01's
individual cells. The conditional likelihood removes all person intercepts;
the earlier rank check retained a common origin and could report rank 9
when only eight of the nine location coordinates were identified.

The corrected check removes the common origin for CML and omits persons with
extreme totals from the rank calculation.
On all 12,000 paired CML refits, the category counts, full log likelihoods
and convergence decisions matched the previous candidate exactly. All
4,000 empty-cell fits now return `conditional_location_rank_deficient`;
all 7,947 available intervals on identified panels retained their estimates,
SEs and LRT probabilities. Group-mean MML rejected all 4,000 empty panels
at the design check before optimization. The 24,000 MML study records come
from the original archive. A paired check on the corrected archive reproduced
all 24 MML records for seed 8100001. The separate fixed-data immer/TAM
comparison passed on the corrected installation.

The analysis table uses corrected CML and original MML. It retains both
coverage among intervals and the chance per attempt of obtaining a covering
interval. In unidentified conditions, zero returned intervals count toward
availability; conditional coverage and error rates are undefined. Each of
the 36 conditions contains 1,000 independent replicates. Counts pooled
across methods, true effects, or group gaps contain paired observations.

[Condition counts, bias and widths](group-summary.csv) ·
[Rates, denominators and Monte Carlo intervals](group-rates.csv) ·
[Original trials](group-runs.csv.gz) · [Corrected CML trials](group-cml-replay.csv.gz)

## Reproduction

From this directory, reproduce the summaries from the retained trials with
`Rscript --vanilla summarize-group.R group-runs.csv.gz group-cml-replay.csv.gz .`.
The trial files also retain convergence status, withholding reasons, warnings,
category counts and the two likelihoods used for each available LRT.

To regenerate ratings and fits, install each source archive into its own R
library. Run `simulate-group.R` separately for each library. The commands
below assume the two library paths have been set in the shell.
The study used ten worker processes with single-threaded BLAS.

```sh
export VECLIB_MAXIMUM_THREADS=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
Rscript --vanilla simulate-group.R "$original_lib" 1000 10 original-checkpoints all
Rscript --vanilla simulate-group.R "$corrected_lib" 1000 10 corrected-checkpoints CML
Rscript --vanilla summarize-group.R original-checkpoints corrected-checkpoints .
```

The session record identifies both versions used for the study. [Session and checkpoint identities](group-session.txt) ·
[Original source archive at 78654f16](https://github.com/Ryuya-dot-com/mfrmr/blob/78654f162e6831caa773325cb5cb9c5fc2270fcf/.github/check-archives/mfrmr_0.4.0.tar.gz) ·
[Corrected source archive](../../../.github/check-archives/mfrmr_0.4.0.tar.gz) ·
[Independent immer/TAM comparison](../check-rater-group-formula.R)
