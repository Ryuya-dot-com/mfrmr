# Does a longer rating record need more quadrature nodes?

In six cohorts of 40 performers, 31 nodes per axis passed the prototype's numerical and information checks in all six three-occasion records, two of six ten-occasion records and none of the six thirty-occasion records. The longest unresolved record needed finer integration over performer ability. Increasing only the inner order for the occasion effect made virtually no difference on that record.

## Design and decision before fitting

Compare the same fitted testlet RSM at different quadrature orders. The previous [fixed-parameter check](../README.md#what-changes-with-more-testlets) used two repeated response patterns. Here each independent cohort has 40 performers with normally distributed ability (mean 0, variance 1). A performer completes 30 occasions, each with an independent normal deviation of variance 0.64. Two criteria with difficulties −0.2 and +0.2 each produce one binary mark, with success probability `plogis(ability + occasion_deviation - difficulty)`. Both responses are independent given these effects. The first 3, 10 and 30 occasions give nested records of 240, 800 and 2,400 marks. These stylized conditions use the earlier numerical check's variances and do not estimate dependence in a particular sport or art.

Use six independent cohorts (seeds 6910001–6910006), each shared across lengths and orders. Fit both variances, the overall location and the criterion contrast freely. Compare 31 nodes per axis with a separate fit at 61. If the 61-point fit fails the existing numerical or information check, refit at 121. Each fit checks its likelihood, gradient and person moments again at twice its order plus one. Use the tightened optimizer throughout. A higher-order fit passing both checks is the numerical reference for that dataset. Preserve all attempts and boundary estimates.

The main outcome is whether the prototype returns usable inference at each order. Compare both variance estimates (logit²), the model SE of the harder-minus-easier criterion contrast (logit), person EAPs and conditional SDs (logit). Report differences on matched records, counts of returned quantities and the largest differences across cohorts or people. To diagnose low-order failures, also retain its provisional variance estimates and raw 31-node EAPs/SDs, labeled separately from returned values. Record likelihood, gradient and moment checks, fit time and reason for withholding. The prototype's existing tolerances determine numerical acceptance. No new cutoff for substantive score changes is assumed.

Six independent datasets give a worst-case binomial Monte Carlo SE of about 20 percentage points per length. This pilot can identify a failure and measure its effect on these records. It does not estimate population coverage or choose a universal order. Model SEs describe criterion contrasts. Conditional SDs describe uncertainty in a person's ability given a fitted calibration.

## Fit accuracy and available scores

All 42 planned optimizations returned convergence code zero. The table counts fits that also passed the checks on the refined grid and had positive information for the interior parameters.

| Occasions per person | 31 nodes | 61 nodes | 121 nodes, if needed | Criterion-contrast SEs at 31 nodes |
| ---: | ---: | ---: | ---: | ---: |
| 3 | 6/6 | 6/6 | — | 4/6 |
| 10 | 2/6 | 6/6 | — | 2/6 |
| 30 | 0/6 | 0/6 | 5/6 | 0/6 |

At three occasions, two cohorts estimated a zero local variance at both orders despite its generating value of 0.64. We retained these point estimates and withheld the regular contrast SE under the pilot's boundary rule. At three and ten occasions, the largest 31-point versus reference SE differences among available pairs were 5.1e-9 and 8.4e-10 logit (four and two pairs). At thirty occasions the low-order fit withheld all contrast SEs and person scores. The five planned high-order fits that passed returned contrast SEs from 0.0924 to 0.0967 logit. [All fits and reasons](attempts.csv) · [Paired comparisons](comparisons.csv) · [Summary](summary.csv)

### The record that still failed at 121 nodes

For seed 6910002 at 30 occasions, the 121-point optimum had a gradient discrepancy of 1.50e-4 against 243 points (tolerance 1e-5). In a separate diagnostic we kept the same data, starts, bounds and tolerances, and used the internal fitting routine at 181 nodes with a 363-node check. At the time the prototype entry point accepted up to 121 nodes. All checks passed. The contrast SE was 0.0985 logit. This recheck adds no independent cohort and is reported separately from the planned results above. [Diagnostic fit](recheck.csv)

With all six thirty-occasion records accounted for, the largest absolute differences between provisional 31-point and refined estimates were 0.0060 logit² for local variance and 0.152 logit² for person variance. The latter changed from 1.656 to 1.505 in the diagnostic cohort. The largest difference across the 240 people was 0.057 logit for the raw 31-point EAP and 0.064 logit for its conditional SD. These low-order values were reconstructed for diagnosis. The prototype withheld them from the reported scores. [Person-level results for the planned fits](person-scores.csv.gz)

At the accepted parameters for this cohort, we varied the two axes separately against 363 nodes on each axis. With 31 inner nodes, raising the **outer ability order** from 31 to 181 reduced the whole-cohort log likelihood discrepancy from 0.327 to 1.54e-8. With 31 outer nodes, raising the **inner occasion order** from 31 to 363 left the discrepancy at 0.327. This points to checking the two orders separately on long records. It motivates benchmarking refinement of the ability integral before introducing stochastic integration. The diagnosis covers one cohort at its fitted parameters. [Axis-specific errors](axis-errors.csv)

## Faster calibration on the same records

The two binary criteria yielded only four distinct scored patterns across 1,200 blocks. Their conditional log likelihoods and derivatives can be integrated once per pattern at each ability node, then added back to each person with the original multiplicities. For comparison, the three-category essay example has 109 patterns in 201 blocks. It uses the original per-block path. Both designs allow separate quadrature orders for ability and the within-block effect.

| Calibration | Per block, equal orders | Optimized, equal orders | Optimized, 31 inner nodes |
| --- | ---: | ---: | ---: |
| 30 occasions, seed 6910001, 121 outer nodes | 28.558 s | 0.236 s | 0.181 s |
| 30 occasions, seed 6910002, 181 outer nodes | 55.343 s | 0.451 s | 0.233 s |
| Three essays, seed 6800001, 121 outer nodes | 11.753 s | 11.722 s | 2.781 s |

All three fits passed the numerical and information checks. Times include input preparation, multiple starts, the finer grid check and covariance calculation. Each baseline is a single run. Each optimized value is the median of three runs in an R session on the same macOS arm64 system with single-thread numerical libraries. A separate fresh R session took 0.388 s for the 181-by-31 fit, with peak process RSS of 143 MiB. The repeated binary pattern gives a much larger gain than the more varied essay rubric. [Timings, ranges and numerical differences](speed.csv)

We also replayed the 42 planned fits using the original outer order and 31 inner nodes. All 42 agreed with the saved records on convergence, passage of the numerical and information checks (25 usable, 17 withheld), both variance-boundary flags, and availability of person scores and contrast SEs. Maximum absolute differences were below 1.90e-7 logit² across the variance estimates, 3.23e-9 logit for available criterion-contrast SEs, 1.01e-7 logit for reported EAPs and 4.27e-8 logit for conditional SDs. Seed 6910002 still failed with 121 outer nodes and passed with 181. [All 42 comparisons](speed-replay.csv) · [Benchmark script](benchmark-speed.R)

## How often did the ability intervals contain the generating ability?

On these same performers, modelling the shared occasion effect widened the
ability intervals at all three record lengths. We compared the two models on
the same ratings, using EAP ± 1.96 posterior SD as an approximate 95% interval.
Each model estimated the criterion difference, population location and person
variance. The ordinary RSM treated the repeated marks as independent given
ability. The testlet RSM also estimated the common occasion variance.

| Occasions per person | Ordinary RSM covered / returned / attempted | Testlet RSM covered / returned / attempted | Mean width in logits, ordinary → testlet | Paired coverage gain (MCSE), percentage points |
| ---: | ---: | ---: | ---: | ---: |
| 3 | 223 / 240 / 240 (92.9%) | 226 / 240 / 240 (94.2%) | 2.63 → 3.02 | +1.25 (0.85) |
| 10 | 220 / 240 / 240 (91.7%) | 234 / 240 / 240 (97.5%) | 1.72 → 2.05 | +5.83 (2.55) |
| 30 | 214 / 240 / 240 (89.2%) | 228 / 240 / 240 (95.0%) | 1.07 → 1.26 | +5.83 (2.64) |

All six calibrations of each model converged at each length. The testlet
comparison uses the saved numerically accepted scores, including the 181-node
diagnostic result for one 30-occasion cohort. For both models the interval
conditions on the fitted calibration. Coverage averages over the abilities
drawn in each cohort. People who share a calibration can have correlated
errors, so the MCSE uses six independent paired cohort differences. The same
people appear across lengths. This exploratory check covers two binary
criteria, local variance 0.64, and people used for calibration. Precision for
new performers or separately estimated scoring scales remains open.
[Per-cohort counts and widths](person-intervals.csv) · [Replay](person-intervals.R)

## Replay

Run from the repository root against the development build. Completed fits are checkpointed by seed, record length and order under `validation-results/testlet-quadrature-pilot/`.

```sh
export VECLIB_MAXIMUM_THREADS=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
study=inst/validation/testlet-rsm/quadrature-pilot
for replicate in 1 2 3 4 5 6; do
  for blocks in 3 10 30; do
    Rscript --vanilla "$study/simulate.R" "$replicate" "$blocks"
  done
done
Rscript --vanilla "$study/summarize.R"
Rscript --vanilla "$study/diagnose.R"
Rscript --vanilla "$study/benchmark-speed.R"
```

Median fit times for 30 occasions were 1.2, 5.6 and 23.5 seconds at 31, 61 and 121 nodes. The 181-point diagnostic fit took 53.7 seconds. Times include the prototype's numerical checks and any returned covariance. Peak process RSS among the 16 batch jobs was 191 MiB and the separate diagnostic peaked at 168 MiB. Peak RSS was unavailable for the two initial jobs. [Platform, numerical libraries and source identifiers](environment.txt)
