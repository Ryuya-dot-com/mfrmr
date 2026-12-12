# Item-only calibration with one independent response per person and item

Do item-only fits agree with independent IRT implementations on the same
responses? How often does each nominal 95% model interval contain its
generating value? An agreement check does not establish interval coverage.

## Design and criteria

Use 1,000 independent replications per sample size. Each replication shares
the first 150 of 500 standard normal abilities and the underlying response
uniforms across designs. Eight items have locations evenly spaced from
−1.35 to 1.35 logits. Dichotomous items have one centered step at zero.
Four-category RSM items share steps (−1, 0, 1). PCM and GPCM multiply these
steps by 0.55 + 0.12 times the item index (1 to 8). In the 2PL and GPCM,
eight slopes run from 0.65 to 1.55. Use the logistic metric with D = 1.

* Fit Rasch, RSM and PCM by CML and MML. Center item locations at zero.
  For MML estimate the mean and variance of the normal ability distribution.
  For 2PL and GPCM fix the distribution to N(0,1) and free all item slopes
  and locations. Use the same generation and calibration model.
* Inspect the first item (easy, with the lowest free slope) and fifth
  (near the center). Record location, free slope and last free centered
  step separately. Count a shared RSM step only once. Use the intervals
  returned by confint(), with no replacement for missing intervals.
  Keep planned, converged, ready, finite interval and covered counts,
  conditional coverage, covered per planned fit, width and Monte Carlo
  standard errors. At 95% coverage and 1,000 usable intervals the expected
  Monte Carlo standard error is about 0.69 percentage points. Flag departures
  exceeding two estimated standard errors for descriptive review. No
  multiplicity-adjusted hypothesis tests or changes to defaults are planned.
* Pair the first 200 replications per condition with eRm (CML), TAM
  (fixed-slope MML) or mirt (free-slope MML). For 200 comparable pairs
  with no discrepancy the one-sided 95% upper bound on its rate is about
  1.5%. Compare like-for-like fits with both routines converged, usable
  inference in mfrmr and all response categories observed on every item.
  Record exclusions. Check the largest absolute difference across all
  item locations, adjacent-category thresholds, free slopes, EAP scores
  (MML) and log likelihood. Flag a pair if any exceeds 0.001 in its own
  units. Inspect outliers from the saved seed. This is a numerical diagnostic,
  not a criterion of practical equivalence. Recenter the eRm thresholds
  and shift mfrmr item difficulties and EAP scores by the fitted population
  mean for comparison with TAM. The two fixed-normal fits share their origin.

## Results for the eight-item design

In 16,000 mfrmr fits, 15,995 met the convergence criterion and 15,852
supplied finite intervals for the selected targets. The five fits that
did not converge were 2PL calibrations with 150 persons.
These counts combine paired conditions and do not represent independent
samples. The [interval results by target](coverage.csv) give the denominators,
Monte Carlo standard errors and widths for each condition.

Of 3,200 scheduled external comparisons, 3,166 met the comparison criteria.
All 3,166 were within the numerical tolerance. Thirty did not meet the
mfrmr readiness checks and mirt reached its cycle limit in four 2PL fits.
The table shows maximum absolute differences across comparable fits.
A dash indicates a quantity outside that comparison.

| Reference | Compared / scheduled | Difficulty | Adjacent threshold | Slope | EAP | Log likelihood |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| eRm | 1,197 / 1,200 | 5.28e-5 | 1.29e-4 | — | — | 4.77e-7 |
| TAM | 1,197 / 1,200 | 1.20e-7 | 1.45e-7 | — | 2.16e-7 | 1.26e-7 |
| mirt | 772 / 800 | 1.21e-5 | 1.28e-5 | 3.88e-5 | 7.31e-6 | 1.84e-6 |

The [condition-specific comparisons](agreement.csv) show all exclusions.
For the four cases where mirt stopped, a separate [direct integration
check](check-2pl.R) optimized the likelihood in intercept and log-slope
coordinates using normal density grids with spacings 0.025 and 0.0125.
The largest slope difference from mfrmr was 2.70e-7 or less. This check
does not change the mirt denominator. One slope estimate was 8.65 with
SE 21.23. Agreement about a point estimate can accompany high uncertainty.

### Does a 95% item difficulty interval cover its target?

For the first item, the generating difficulty was −1.35 logits. Its
discrimination was one in the Rasch family and 0.65 in the free-slope
models. Each entry below gives the number covering the truth divided
by the number of finite intervals. Each column has 1,000 planned fits
per row. Divide the numerator by 1,000 for coverage per planned fit.

| Model and estimator | 150 persons | 500 persons |
| --- | ---: | ---: |
| Rasch CML | 958 / 1,000 | 954 / 1,000 |
| Rasch MML | 955 / 1,000 | 950 / 1,000 |
| RSM CML | 946 / 1,000 | 953 / 1,000 |
| RSM MML | 946 / 1,000 | 951 / 1,000 |
| PCM CML | 951 / 982 | 952 / 1,000 |
| PCM MML | 956 / 986 | 953 / 1,000 |
| 2PL MML | 893 / 982 | 944 / 1,000 |
| GPCM MML | 863 / 903 | 951 / 999 |

For 150 persons the first 2PL item's Wald coverage was 90.94% (Monte Carlo
SE 0.92 percentage points). All 89 misses placed the interval above the
true difficulty. For the fifth item the same analysis gave 947 / 982
(96.44%). Difficulty and discrimination both change across the two
items. This design cannot separate their effects. At 500 persons the
first item's coverage was 94.4% (SE 0.73 points). These findings apply
to the simulated items, sample sizes and ability distribution.

In all 98 GPCM fits without usable intervals, at least one declared
category was unobserved on an item. In the PCM with 150 persons this
occurred in 14 data sets. In four additional CML cases the highest
category of the last item was observed only among people with extreme
total scores. Conditioning on their totals left no information on
that transition. The response scale stayed 0 to 3.

### Exploratory profile comparison

The first 2PL item's asymmetric misses motivated a follow-up on the same
1,000 small samples. The [profile comparison](profile.R) uses the existing
profile option for that item only. Of the 982 baselines eligible for
inference, 746 yielded both profile limits, 235 one limit and one neither.
A missing endpoint could reflect a flat likelihood or a numerical limit.
A single endpoint was never counted as a finite two-sided interval.

| Interval | Both limits | Covered / finite (MCSE) | Covered / planned (MCSE) | Mean width in logits (MCSE) | Median width |
| --- | ---: | ---: | ---: | ---: | ---: |
| Wald | 982 | 90.94% (0.92 pp) | 89.3% (0.98 pp) | 3.634 (0.197) | 2.098 |
| Profile | 746 | 96.51% (0.67 pp) | 72.0% (1.42 pp) | 4.931 (0.206) | 2.821 |

In the 746 samples with both intervals, 658 Wald intervals and 720 profile
intervals covered the truth. Over all 1,000 samples the difference in
receiving a covering interval was −17.3 percentage points for profile
relative to Wald (paired MCSE 1.64 points). This selected comparison
does not justify a general switch of the default interval. In particular,
conditional coverage depends on which intervals the algorithm can supply.

## Information curves and score sensitivity

The [fixed-parameter comparison](information.R) checks whether an item's
contribution is computed on its calibrated scale. For each of the five
models, the script fits the 150-person example once by MML and gives
mirt 1.48 the same slopes and intercepts. Across 81 abilities from -4 to 4,
category probabilities, item and test information, and the conditional SE
of each seven-item test agreed within 3.4e-14 (tolerance 1e-9). These
are checks of functions of fixed parameters. The separate calibration
comparison above concerns estimation from responses.

For the Rasch and 2PL examples, an independent root search solved the
weighted likelihood score equation for all 256 response vectors on eight
binary items, before and after each single-item omission. Across the 4,608
scores the maximum WLE difference was below 1.61e-11 and the maximum SE
difference below 1.15e-11 (tolerance 1e-8). All classifications at cuts
-0.5, 0 and 0.5 logits agreed.

The [paired rater example](decisions.R) freezes an RSM calibration of
`example_core` and removes R04 from either a two-rater plan (R01 and R04)
or a four-rater plan (R01 through R04). Every rater scores four criteria.
Ratings are independent given ability. The two plans use the same people
and share the ratings for R01 and R04. The comparison jointly changes
panel size, panel composition and the total number of ratings.

For each of five abilities, 20,000 people give a worst-case pointwise
Monte Carlo SE of 0.354 percentage points. The check requires agreement
with the equivalent total-score classification for every simulated person
and a change rate within five Monte Carlo SEs of the model probability.
For a cut at zero, equality enters the upper class. The model probability
comes from multiplying the conditional distributions of the omitted and
retained sums and adding masses where the two classifications differ.
Both estimates refer to the same fixed calibration.

| True ability | Two raters, exact | Simulated | Four raters, exact | Simulated |
| ---: | ---: | ---: | ---: | ---: |
| -1.00 | 4.59% | 912 / 20,000 | 0.11% | 19 / 20,000 |
| -0.25 | 21.97% | 4,398 / 20,000 | 10.51% | 2,167 / 20,000 |
| 0.00 | 24.25% | 4,870 / 20,000 | 16.26% | 3,298 / 20,000 |
| 0.25 | 21.42% | 4,373 / 20,000 | 14.24% | 2,858 / 20,000 |
| 1.00 | 4.45% | 878 / 20,000 | 0.40% | 90 / 20,000 |

All 200,000 comparisons were available and matched the total-score rule.
The largest discrepancy was 1.53 Monte Carlo SEs. At the cut, the paired
difference (four minus two) was -7.86 percentage points (MCSE 0.36).
For the four-rater plan the exact 16.26% change probability includes
9.65% moving from correct to incorrect and 6.61% in the other direction.
These are conditional probabilities. A population rate would require
a distribution of true abilities. No rater misfit was introduced.

## Reproduce the comparison

Run from the package repository root with mfrmr installed. The study
used R 4.6.1 on arm64 macOS with mfrmr 0.4.2, eRm 1.0-10, TAM 4.3-25
and mirt 1.48. Keep one BLAS thread per worker. The final number in
the profile command and the second number in the simulation command
set worker counts. Use a new results directory for a changed engine or
design. Each block stores the seed, diagnostic outcomes and numeric
summaries. Completed blocks with the same settings are reused.

```sh
export VECLIB_MAXIMUM_THREADS=1 OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
Rscript inst/validation/item-only/simulate.R 1000 9 validation-results/item-only/blocks
Rscript inst/validation/item-only/summarize.R validation-results/item-only/blocks
Rscript inst/validation/item-only/profile.R validation-results/item-only/blocks 9
Rscript inst/validation/item-only/check-2pl.R
Rscript inst/validation/item-only/information.R
Rscript inst/validation/item-only/decisions.R validation-results/item-only/decisions
```

The [fixture generator](fixtures.R) saves a representative response
matrix and external estimates for each model, plus one weakly discriminating
binary example for a profile search. The [package tests](../../../tests/testthat/test-item-only.R)
check item parameters, likelihoods, EAP scores and adjacent category
probabilities without requiring external software at test time.
