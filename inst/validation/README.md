# Development validation assets

This directory contains supplementary scripts and historical evidence in the
GitHub source repository; it is excluded from the package source archive. For
package use, see the [README](../../README.md), reference help, and vignettes.

`user-data-replay-0.3.2.R` checks that representative synthetic rating data can
be read, analyzed, and carried through a moved-folder workflow using an
installed package. The fixed-rubric example checks weighted composites,
D-study workloads and DFF eligibility after moving and reopening a workflow
with Japanese labels. Missing group labels leave the rubric scores intact.
These checks address reproducibility. Sampling studies of recovery and
coverage are described separately below.

## Item response models without raters

The [item-only comparison](item-only/README.md) compares five models
with eRm, TAM or mirt under common scale conventions. It also reports
how often difficulty, slope and step intervals are available and cover
their targets, including a follow-up on profile limits for a 2PL item.

## Short GMFRM panels

The [research implementation and example](gmfrm-bias/README.md) compare ordinary JML with three adjustments to the profile score. The example distinguishes individual intervals from simultaneous limits for a rater contrast, three slopes and eight steps. It is excluded from the archive.

## GMFRM likelihoods from independent starts

The [offline regression](../../tests/testthat/test-gmfrm-mml-starts.R) asks whether
different initial slopes on the same binary ratings lead to the same marginal
likelihood. All three examples fix the person distribution to standard normal.
The [base R reference](gmfrm-mml-starts.R) integrates the response probabilities
over ability and uses the local curvature to compute model SEs at regular peaks.
The distributed test reads the saved results and runs the installed optimizer.

| Synthetic ratings | Independent result | What the regression checks |
| --- | --- | --- |
| 38 persons, both tasks scored by both raters | Two independent six-parameter optimizations agree. Task slopes are 1, rater slopes are 0.940237, and log likelihood is −102.947824. | The public fit recovers all four slopes and model SEs. Two asymmetric native starts reach the same solution. |
| 29 persons, three anchored items, one free slope | Two local maxima have slopes 0.211706 and 1.099681, log likelihoods −44.228551 and −44.307680, and local model SEs 0.520139 and 1.308890. | Both starts converge. Each peak and its curvature must agree with independent integration. The ordinary initial slope of 1 reached the lower-likelihood peak in the local replay. |
| 12 persons, one binary rating each at zero difficulty | Symmetry gives a marginal probability of 1/2 for either score at every slope. | Different starts return different slopes with the same likelihood. The public readiness flag and default confidence interval guard identify the lack of information. |

The standard error at either peak describes its **local** curvature. On the
29-person panel the public fit reported inference ready at the lower peak,
including with automatic quadrature refinement. This status checks the fitted
solution locally. It does not certify agreement across starts. On the flat
panel, inspect readiness before interpreting raw SE fields. A numerically
finite value can be returned even though the public interval is withheld.

To regenerate the fixture, run `Rscript --vanilla inst/validation/gmfrm-mml-starts.R`
from the repository root. The check itself needs only the [bundled fixture](../../tests/testthat/fixtures/gmfrm-mml-starts.rds).

## RSM and PCM population calibration

The 0.3.3 study compares the estimated and fixed population specifications
with matching TAM 4.3-25 fits on 500 synthetic datasets. Run the script from
the repository root with the development version of `mfrmr` installed.
The report source reads the retained CSV files alongside it.
[Study and results](mml-population/report.Rmd) · [Simulation](mml-population/simulate.R) · [Environment](mml-population/session.txt)

```sh
Rscript inst/validation/mml-population/simulate.R 50 1 validation-results/mml-population
```

The first replicate with true mean 0.7 and variance 2.25 also produces
`tam-population-RSM.rds` and `tam-population-PCM.rds`. Use one replication
per condition to regenerate these files quickly, then compare them with
the copies in `tests/testthat/fixtures/`. Each contains the actual ratings,
TAM version, seed, and TAM estimates for both population specifications.
The ordinary package checks fit those ratings with `mfrmr` and check the
mean, variance, marginal log likelihood, cell thresholds and person EAPs.
Only regenerating the references requires TAM.

### Refit the same ratings under three population assumptions

The RSM fixture in the source package was generated at mean 0.7 and SD 1.5.
Run this example from the unpacked package source or repository root. Both
fixed-SD fits issue the expected warning naming the assumption.

```r
library(mfrmr)
d <- readRDS("tests/testthat/fixtures/tam-population-RSM.rds")$ratings
fit <- function(...) fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", ...)
fixed <- fit(population_sd = 1)
mean_only <- fit(population_formula = ~1, population_sd = 1)
free <- fit()
compare_mfrm(fixed, mean_only, free, nested = TRUE)$lrt
confint(free, component = "population")
```

| Population model | Mean | SD | Marginal log likelihood | Delta AIC |
| --- | ---: | ---: | ---: | ---: |
| Fixed N(0,1) | 0 | 1 | −1615.442 | 69.918 |
| Estimated mean, fixed SD | 0.479 | 1 | −1594.833 | 30.699 |
| Estimated mean and SD | 0.580 | 1.527 | −1578.483 | 0 |

On these synthetic ratings the default model-based 95% Wald interval for the
SD is 1.308–1.747. Each adjacent likelihood-ratio test has one degree of
freedom. This is a comparison on one rating table. The population study
above evaluates recovery across repeated datasets.

## Local dependence and rater-contrast intervals

Each of 96 persons receives ratings from four of six raters on three criteria.
The assignment is connected and incomplete. The generator uses RSM scores
0–2, person mean 0.4 and SD 1.35, centered severities from −0.6 to 0.6,
and one normal effect shared across a person's three ratings by a particular
rater. The fitted model omits this effect. The target is the generating
severity difference R2 − R1 of 0.24 logits. Both 95% Wald intervals use the
full covariance of the two estimated severities. Each SD has 1,000 independent
datasets, paired across SD conditions. All 3,000 calibrations returned
`ready` and both intervals were available in every replicate.

| Person-by-rater SD | Mean contrast error | Empirical SD | Mean ModelSE | Mean SandwichSE | Model coverage | Sandwich coverage |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0 | +0.004 | 0.189 | 0.188 | 0.186 | 94.4% | 94.3% |
| 0.4 | −0.012 | 0.199 | 0.184 | 0.194 | 92.1% | 93.8% |
| 0.8 | −0.047 | 0.220 | 0.176 | 0.209 | 87.4% | 93.0% |

At SD 0.8 the binomial 95% Monte Carlo intervals for coverage are 85.2–89.4%
and 91.2–94.5%. Person-clustered sandwich SEs improve coverage on this
design. Both interval constructions use the same attenuated point estimate.
Claims for new raters, different connectivity, fewer independent persons
or PCM need separate evidence. The first 100 replicates served as a pilot
and are included in the 1,000. The weekly workflow checks availability and
coverage under the independent control and retains all dependence scenarios.
[Simulation](halo-intervals/simulate.R) · [Coverage and MC uncertainty](halo-intervals/coverage.csv) · [Replicate results](halo-intervals/replications.csv) · [Weekly workflow](../../.github/workflows/halo-intervals.yaml)

```sh
Rscript inst/validation/halo-intervals/simulate.R 1000 validation-results/halo-intervals
```

## Rater coverage by assignment and local interaction screening

The 0.4.0 study compares ModelSE and person-clustered SandwichSE under
complete and weakly linked RSM/PCM assignments. A separate balanced
40-cell experiment evaluates the raw and Holm-adjusted local bias tests.
The protocol, simulations, results by condition and individual attempts
are retained together. [Rater inference study](rater-inference/README.md)

A paired pilot fits an explicit person-by-rater testlet to the same RSM panels.
It compares severity and local variance recovery, checks the zero-variance limit
against the ordinary RSM, and matches one freely estimated calibration to TAM.
[Testlet RSM pilot](testlet-rsm/README.md)

## CML interval coverage for rater severity and steps

The paired study fits each generated rating table with `mfrmr::fit_mfrm(method = "CML")`
and `eRm::LPCM()` 1.0-10. Both calibrations condition on each person's total score.
The study targets the severity difference R2 − R1 (true value 0.8 logits) and the
second centred step (0.7 for the common RSM ladder, 0.45 for PCM criterion C1).
The MML population-variance interval requires a separate validation study.
[eRm design matrix and estimation](https://search.r-project.org/CRAN/refmans/eRm/html/LPCM.html)

Each replicate draws 180 persons from a normal distribution with mean 0.4 and SD 1.2.
Two raters score three criteria on a 0–2 rubric. Under complete crossing, both
raters score everyone. In the linked assignment they share 36 persons, and each
rater scores 72 additional persons. Within each model, the linked table is a
subset of the corresponding complete replicate. Each eRm column represents a
rater–criterion cell. Its category design matrix imposes additive centred rater
and criterion effects and the same common or criterion-specific centred steps.
The severity contrast uses the full rater covariance in mfrmr. Both programs
use model-based two-sided 95% Wald intervals.

| Model and assignment | Rater contrast coverage | Mean contrast interval width (logits) | Second step coverage |
| --- | ---: | ---: | ---: |
| RSM, complete | 95.3% | 0.419 | 95.9% |
| RSM, linked | 95.5% | 0.920 | 96.0% |
| PCM, complete | 95.4% | 0.426 | 94.7% |
| PCM, linked | 95.7% | 0.932 | 94.4% |

Both implementations returned both intervals in all 1,000 attempts per condition.
Coverage counts agreed in every cell. Monte Carlo SEs for these rates ranged
from 0.62 to 0.73 percentage points. The largest absolute difference in interval
endpoints was 0.0000192 logits. These results apply to fixed raters and the
two specified assignments. The retained output includes seeds, true values,
estimates, SEs, endpoints, conditional log likelihoods and interval status.
[Per-replicate results](cml-intervals/replications.csv.gz) · [Coverage, width, bias and RMSE](cml-intervals/coverage.csv) · [Numerical agreement](cml-intervals/agreement.csv) · [Software versions](cml-intervals/session.txt)

```sh
Rscript inst/validation/cml-intervals/simulate.R 1000 2 validation-results/cml-intervals
```

Use one worker on Windows. A single replicate per condition regenerates the four
eRm reference fixtures in `tests/testthat/fixtures/` when written to a temporary
output directory and copied there. The regular package checks use these
references without installing eRm. The weekly workflow runs the full study and
retains the per-attempt output. In these four conditions it checks 99% availability
and agreement within 0.0001 for at least 99% of attempts on each target. Coverage
counts are screened against binomial limits at nominal 95% coverage with a
Bonferroni family-wise level of 1% across the 16 reported rates.
[Simulation source](cml-intervals/simulate.R) · [Weekly workflow](../../.github/workflows/cml-intervals.yaml)

## Facet formulas under sparse assignments

The [stress script](facet-formula-stress.R) compares `fit_mfrm(formula = ...)`
with the equivalent explicit facet design on the same retained ratings. On
macOS R 4.6.1 the 0.4.0 candidate passed 92 attempts across 23 scenarios:
84 returned intervals, three withheld inference and five stopped with the
expected design error. In ready fits, category probabilities on the full
facet grid agreed with an independent calculation from the labelled parameter
tables within 3.4e-16. The checks include anchors, sign and interaction order,
multiple interactions, missing levels, and 12 raters crossed with four groups.

In the four-rater example, thinning only the R04/group B cell to 12, four or
one of its 48 ratings increased its median interaction SE from 0.142 to
0.188, 0.267 and 0.369 logits (24 matched seeds at each positive thinning
level). With zero ratings in that cell the fixed margins still identified an
estimate, with SE 0.450. In the design assigning each rater exclusively to
one group, MML stopped for rank deficiency and PCM/CML withheld intervals.
These are checks of computation and reported support on these assignments.
The thinning results do not estimate coverage or a minimum required cell size.

```sh
Rscript inst/validation/facet-formula-stress.R /path/to/installed/R/library validation-results/facet-formula
```

### Do the rater-by-group contrasts in a facet formula reproduce across programs?

In `~ Rater + Task + Rater:Group`, a rater's A-minus-B contrast is the
difference in severity between the two groups, with the average difference
across raters fixed at zero. The [replay](check-rater-group-formula.R) uses
`example_bias` and its original 1–4 rubric. It fits an additive and an
interaction RSM to the same ratings in each program. The external design
encodes the constraints directly. Both group main effects are fixed at zero.
Positive contrasts mean more severe scoring in group A.

| Assignment | People / ratings | R01 scored in group B | CML contrast (SE) | MML contrast (SE) |
| --- | ---: | ---: | ---: | ---: |
| Original | 48 / 384 | 12 people | −0.485 (0.300) | −0.590 (0.289) |
| Reduced R01 overlap | 48 / 344 | 2 people | −0.811 (0.607) | −1.114 (0.496) |
| Empty R01–B cell | 48 / 336 | 0 | Unidentified | −1.970 (0.965) |
| Separate rater panels by group | 40 / 192 | 0 | Unidentified | Unidentified |

On the original ratings, the three-degree-of-freedom test of the whole
interaction gave a likelihood ratio of 4.526 (CML, p = .210) and 5.302
(MML, p = .151). Across the two estimable CML comparisons with immer and
three MML comparisons with TAM, all four rater contrasts agreed within
0.000002 logits, their model SEs within 0.00000002 logits, and the likelihood
ratios within 0.00000002. For CML the reference SE uses the full immer
covariance. For MML the replay computes the joint observed-information matrix
at TAM's optimum, including the population parameters, on its integration
grid. [immer CML](https://search.r-project.org/CRAN/refmans/immer/html/immer_cml.html)
· [TAM MML](https://search.r-project.org/CRAN/refmans/TAM/html/tam.mml.html)

With the R01–B cell empty, the conditional likelihood identifies eight of the
nine location parameters. MML can supply the missing contrast under a common
normal ability distribution. Allowing separate group means makes the joint
design rank deficient (10 of 11), and mfrmr rejects the fit. The assignment
comparisons reuse the same observed scores. They illustrate sensitivity to
missing links and population assumptions on this dataset. The
[1,000-seed simulation](rater-inference/group-simulation.md#results) measures
coverage, error rates and power on these assignments and documents the
corrected CML rank check.

Run `Rscript inst/validation/check-rater-group-formula.R` from the repository
root with the formula-enabled mfrmr installed. The macOS arm64 replay used
both 0.4.0 archives identified in the simulation, R 4.6.1, immer 1.5-13 and TAM
4.3-25. The external fits run outside CRAN checks.

## Historical validation

Other files record earlier development versions or research questions. Their
results apply only to the source, data, and conditions recorded with them and
do not validate the current release by themselves. The current test selection
and commands for the full suite are documented in
[CONTRIBUTING](../../CONTRIBUTING.md).
