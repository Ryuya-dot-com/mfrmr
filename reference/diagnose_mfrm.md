# Compute Element Fit Diagnostics, Reliability, Separation, and Unexpected Cells

Summarizes facet- and person-level measurement quality from a fitted
Many-Facet model, including `Infit` and `Outfit` mean-square (`MnSq`)
and standardized (`ZSTD`) fit statistics, `ModelSE`- vs `RealSE`-based
separation, reliability, Strata, homogeneity chi-square tests, and
standardized unexpected response cells (`|StdResidual| >= 2`).

## Usage

``` r
diagnose_mfrm(
  fit,
  residual_pca = c("none", "overall", "facet", "both"),
  pca_max_factors = 10L,
  mnsq_range = c(0.7, 1.3),
  fit_method = c("auto", "posterior", "plugin"),
  zstd_limit = 2, pca_reps = 0L, pca_seed = NULL,
  rater_facet = NULL, criterion_facet = NULL, unit = NULL)

# S3 method for class 'mfrm_diagnostics'
summary(
  object, digits = 3L, top_n = 10L, include_person = !is.null(reference),
  mnsq_range = NULL, fit_method = NULL, ...,
  rater_facet = NULL, criterion_facet = NULL, unit = NULL,
  zstd_limit = NULL, reference = NULL)
```

## Arguments

- fit:

  A fitted model object returned by
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md).

- object:

  A result of `diagnose_mfrm()`.

- digits:

  Decimal places for the rounding comparison and ordinary printed
  values. The screen always uses full precision.

- top_n:

  Maximum number of unexpected rating rows to show.

- include_person:

  Include person rows in the screen and counts. Defaults to true when
  comparing a reference and false otherwise.

- zstd_limit:

  Positive absolute limit for each standardized fit statistic. The
  default is 2. In [`summary()`](https://rdrr.io/r/base/summary.html), a
  null limit, mean-square range or fit method uses the setting stored in
  the diagnostic object.

- reference:

  Optional data frame of reported statistics. See Details for the
  required columns.

- rater_facet, criterion_facet:

  Supply both facet names to include rating patterns by rater and
  criterion. Specify these in `diagnose_mfrm()` to include the paired
  residual gap in any requested PCA simulations. Specifying them only in
  [`summary()`](https://rdrr.io/r/base/summary.html) computes
  descriptive patterns without running simulations.

- unit:

  Optional retained column names that distinguish performances within a
  person. For paired residuals, matching also uses all remaining base
  facets. Supply the same performance identifiers for both raters.

- ...:

  Reserved for additional summary arguments.

- residual_pca:

  Optional residual principal-components mode (`"none"`, `"overall"`,
  `"facet"`, or `"both"`).

- pca_max_factors:

  Maximum number of residual PCA factors extracted when
  `residual_pca != "none"`.

- pca_reps:

  Number of population simulations and refits for the first residual
  eigenvalue. The default of zero skips the simulation. Positive values
  select `residual_pca = "facet"` if the mode is omitted. An explicit
  `"none"` is incompatible with positive values.

- pca_seed:

  Optional nonnegative integer seed for the simulations. A supplied seed
  preserves the caller's random-number state. With `NULL`, simulations
  advance the current random-number stream.

- mnsq_range:

  Acceptable `MnSq` interval for `summary()$flagged_elements` (default
  `c(0.70, 1.30)`, matching
  [`step_mfrm_diagnose`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
  and
  [`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md);
  use `c(0.50, 1.50)` for wider general-purpose screening).

- fit_method:

  Fit-statistic basis for element flagging: `"auto"`
  (posterior-integrated `PostInfitMnSq`/`PostOutfitMnSq` for `MML`,
  plug-in `InfitMnSq`/`OutfitMnSq` otherwise), `"posterior"`, or
  `"plugin"`. Both sets of columns are retained in `measures`. Under
  `MML`, report `PostInfitMnSq` (matching
  [`TAM::msq.itemfit`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html)) to
  account for ability uncertainty, or `InfitMnSq` when comparing
  directly against point-estimate JML/FACETS conventions.

## Value

An S3 diagnostic bundle of class `"mfrm_diagnostics"` containing
`reliability` (per-facet `ModelReliability`, `RealReliability`,
`ModelSeparation`, `RealSeparation`, `Strata`, and `HomogeneityChiSq`),
`measures` (element-level `Estimate`, `ModelSE`, `RealSE`, `FairM`,
plug-in `InfitMnSq`/`InfitZSTD`/`OutfitMnSq`/`OutfitZSTD`, and MML
posterior-integrated
`PostInfitMnSq`/`PostInfitZSTD`/`PostOutfitMnSq`/`PostOutfitZSTD`), and
`unexpected` (flagged rating rows sorted by `|StdResidual|`).

## See also

[`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md),
[`compute_person_fit_indices`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_person_fit_indices.md),
[`fair_average_table`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md),
[`export_facets_tables`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)

## Details

### Plug-in vs posterior fit statistics and screening

Each rating contributes a squared residual to the rater's mean squares.
Plug-in fit evaluates the expected score and response variance at the
primary person estimate. For posterior Infit, the numerator sums
posterior expected squared residuals and the denominator sums posterior
expected response variances. Posterior Outfit averages the posterior
expected squared standardized residual for each rating. These sums and
averages use the rating weights. Each person's posterior uses all of
their retained ratings.

When comparing software, check whether residuals are formed for
individual ratings or for a person's total across criteria scored by the
same rater. Opposite residuals can cancel in the total. Use the
unrounded mean squares when applying a screening interval. A flagged
rater calls for inspection of the contributing ratings. A contrast for a
particular rater and criterion can be examined with
[`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md).

Access `summary(diag)$fit_screen` for each facet level, or use
`summary(diag, include_person = TRUE)` to include persons. `Persons`
counts distinct persons and `RatingRows` counts retained rows with
positive weight. `Infit` and `Outfit` are unrounded on the selected
`Basis`. Strict comparisons with `Lower` and `Upper` give `below`,
`within` (including equality), or `above`. A finite value outside either
limit establishes `Flagged = TRUE`. If neither statistic establishes a
flag and either is missing, the result is `NA`. An unready calibration
withholds both classifications and records the reason. For older
diagnostic objects without a recorded basis, the summary and range plot
use plug-in values. Specify `fit_method` to override this choice.

In the same row, `InfitZSTDStatus` and `OutfitZSTDStatus` compare each
ZSTD with the negative and positive limits. Exact endpoints are within
range. These checks leave `Flagged` and `flagged_elements` based on the
two mean squares alone. The joint rater rule in
[`step_mfrm_diagnose`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
uses an out-of-range Infit mean square and an absolute Infit ZSTD at
least as large as its threshold. The unexpected-rating threshold applies
to individual residuals and remains fixed at 2.

[`summary()`](https://rdrr.io/r/base/summary.html) also returns
`fit_settings` with the basis, limits, rounding and calibration
settings, `fit_summary` with counts by facet and statistic, and
`fit_checks` with one row per element and statistic. In the latter
table, `Flagged` refers only to that statistic. `RoundedFlagged` applies
the same limits after [`round()`](https://rdrr.io/r/base/Round.html).
`RoundingChanged` compares the two decisions. The printed screen marks
values outside the limits with an asterisk and withheld decisions with a
question mark. It shows extra digits near a limit to make the original
decision visible.

### Comparing against external FACETS reports

Supply unique `Facet` and `Level` pairs and numeric `InfitMnSq`,
`OutfitMnSq`, `InfitZSTD` and `OutfitZSTD` columns. For FACETS score
files these correspond to InfitMS, OutfitMS, InfitZ and OutfitZ. Keep
leading zeros in IDs. For persons, use the fitted person column name or
`"Person"`. The checks and counts use the fitted column name. A subset
is allowed. Use `NA` for missing statistics. If supplied, `ObsCount`
must match the diagnostic weight total. Inspect `ReferenceCount`,
`Reason` and `ComparisonReason` for unavailable comparisons.

`Agree` and `AgreeRounded` compare the full and rounded decisions with
the same reference decision at its supplied precision.
`ReferenceAtLimit` marks exact endpoints. `Available` counts evaluable
statistics and `Compared` counts matched decisions. A zero denominator
gives a missing count of flags or disagreements. For a FACETS
comparison, check rating rows, aggregation, category support,
estimation, person scoring, stopping rules and the Wilson-Hilferty
correction (`whexact`). Select `fit_method = "plugin"` for point-based
comparisons. Agreement after rounding cannot establish the cause of a
discrepancy.

### Rating patterns, compression, and paired residual correlations

Supply `rater_facet` and `criterion_facet` by name to
[`summary()`](https://rdrr.io/r/base/summary.html) for the observed
score frequencies and equal-score counts in `$rating_patterns`. Both use
the integer categories assigned during calibration. Frequencies are
counted by rater and category across all retained positive-weight rows,
regardless of input data grouping. By default a unit is one person's
work for one rater. For multiple tasks or occasions per person, pass the
corresponding retained identifier columns, e.g.
`unit = c("Task", "Occasion")`. `AllEqualUnits` counts units with
identical scores on at least two distinct observed criteria. Its
denominator is `MultiCriterionUnits`. Units with repeated entries for
one criterion are counted separately in `RepeatedCriterionUnits` and are
excluded from this denominator. These counts describe the
positive-weight rating rows even when fit is withheld. A shared score
can also reflect genuinely similar performance across criteria.

`rating_patterns$by_rater` and `rating_patterns$by_criterion` report
counts at the endpoints and in the two lowest and highest categories
using each rating's allowed range. Only rows with at least three allowed
categories contribute to `BottomTwo` and `TopTwo`. Their percentages use
`RowsWith3Plus` as the denominator and are missing if it is zero. A
middle score on a three-category scale counts in both bands. Each
retained positive-weight row counts once. Different assignments and
performance levels can affect these descriptive shares.

`rating_patterns$by_criterion` gives the unweighted sample score SD,
counts at each rating's allowed minimum and maximum, and numbers of
persons and positive-weight rating rows for each observed rater and
criterion. `ResidualExpectedCorrelation` correlates observed minus
expected scores with expected scores at the fitted person estimates,
even when the MnSq screen uses posterior integration. `CorrelationRows`
and `CorrelationPersons` count finite pairs and distinct persons in
them. The correlation requires a ready fit, at least three persons with
usable pairs and variation in observed scores, residuals and
expectations. Otherwise it is `NA` with a status. Raw counts and SD
remain available where defined. Negative correlations can suggest
compression and positive correlations can suggest more spread, but
estimated abilities, assignment, rubric limits and model fit also affect
them. There is no automatic cutoff.

For each pair of criteria, `rating_patterns$residual_pairs` compares
Pearson residuals at the primary person estimates. Within a performance,
keep only raters who scored both criteria. At least two such raters are
needed. An extra rating from a rater on either criterion excludes that
performance for the pair. `RepeatedUnits` counts these exclusions.
`matching_columns` lists the performance identifiers. Match on a person,
any supplied `unit` columns and all remaining base facets. For a given
pair, `MatchedPersons` counts distinct persons and `MatchedUnits` counts
eligible performances.

With \\m\\ qualifying raters on a performance, `SameRater` is the
weighted correlation across performances using the \\m\\ within-rater
pairs, each with weight \\1/m\\. `OtherRater` crosses raters, using all
\\m(m-1)\\ ordered pairs with weights \\1/(m(m-1))\\. Thus each
performance has total weight one in each correlation. `SamePairs` and
`OtherPairs` count the pairs before weighting. These comparisons require
a ready fit, at least three matched persons, finite residuals and
variation in both scores and both sets of residuals.

`Gap` subtracts the different-rater correlation from the same-rater
correlation. `rating_patterns$residual_gap` reports the unweighted mean
over criterion pairs when all are usable. Review `UsablePairs` and each
pair's status when the mean is unavailable. A positive gap may reflect a
shared impression, differences in rubric use or other model misfit. The
statistic describes the panel. It cannot identify a particular rater or
establish a halo effect. No fixed cutoff applies.

With both facet names and positive `pca_reps` in `diagnose_mfrm()`, the
same refits used for PCA provide a separate reference for the mean gap,
using the same counting and upper-tail rules described below.
`rating_patterns$gap_replicates` preserves the individual gaps. The gap
can be available even if the rater PCA fails. The summary reuses saved
results for the original grouping. Changing the grouping in the summary
returns descriptive results for the new grouping.

### Residual PCA and simulated reference eigenvalues

The CSV-ready table carries the actual classifications. Decimal CSV
readers can round values next to an endpoint. For numerical reanalysis,
save the object with [`saveRDS()`](https://rdrr.io/r/base/readRDS.html),
or add exact hexadecimal columns to the CSV as shown below. Keep the
decimal columns for reading.

Unified diagnostics include `readiness`, independently of optimizer
convergence. When unready, homogeneity tests are withheld (`NA`) and
plots omit interval bars; descriptive estimates and fit statistics
remain available. Summary/print output and plot notes retain the
reasons, including after saving and reloading the diagnostic object.
Numerical readiness is not a guarantee of interval coverage or
fit-screening accuracy.

Residual PCA averages standardized residuals for each Person and
selected facet level or joint context. Results are exploratory. Missing
or non-positive semidefinite pairwise correlations are reported as
unavailable. For example, use
`plot(diagnose_mfrm(fit, residual_pca = "facet"), facet = "Criterion", type = "residual_pca")`
to see the first contrast. When a fit needs review, a message gives the
reason. The reason is also stored in `attr(p, "mfrm_notes")` on the
returned plot `p`.

The selected entries in `residual_pca_by_facet` and
`residual_pca_overall` contain the person-by-level `residual_matrix`,
the pairwise `cor_matrix`, and `pca` or a reason in `error`. Empty cells
stay missing. For each retained component with a positive, numerically
resolved eigenvalue, `pca$contribution` gives 100 times the squared unit
eigenvector entries. Each column sums to 100. Inspect `pca$loadings` for
direction. The sign of a component is arbitrary.

For a ready additive MML RSM or PCM without empirical Bayes adjustment,
each replication draws new person abilities from the fitted population,
simulates ratings on the retained rows with
[`simulate`](https://rdrr.io/r/stats/simulate.html), refits the model
with the same rubric and scoring method, and repeats the residual PCA.
The observed assignment and omissions stay fixed. Ability-based
assignment, the missingness mechanism and alternative latent structures
are not simulated. Even when the fit screen uses posterior integration,
the PCA uses Pearson residuals at the primary person estimates.

With positive `pca_reps`, `summary(diag)$pca_reference` reports the
observed `Eigenvalue`, counts `Requested`, `Attempted`, `Converged`,
`Ready` and `Usable`, and the median and upper reference limit among
usable refits. Usable requires readiness and a finite eigenvalue for
that particular grouping. With \\n\\ usable values, `Upper95` is the
ordered value at \\\lceil 0.95(n+1) \rceil\\. It is unavailable with
fewer than 19. `AtLeastObserved` counts values at least as large as the
observed one. `UpperTail` adds one to both that count and its
denominator. Both comparisons require a finite observed value and a
usable refit. With 999 usable draws the Monte Carlo standard error for a
tail frequency near 0.05 is about 0.007. Few usable draws give coarse
comparisons. Check `diag$pca_reference$replicates` for individual
results, warnings and reasons. Unavailable comparisons generate a
warning and leave the other diagnostics available. Unsupported models
have zero attempts. These exploratory comparisons are conditional on
successful refits and have no multiplicity adjustment. A large value can
reflect local dependence, rubric differences or other model misfit. It
cannot establish dimensionality.

### Separation and reliability definitions

In the reliability table, `NTotal` counts all levels, including fixed
levels and persons with infinite estimates. `NModel` and `NReal` count
free levels with a finite estimate and a finite positive model or real
SE, respectively. A separation or reliability estimate requires at least
two eligible levels. The model-based homogeneity test uses `NModel - 1`
degrees of freedom when available. The historical `N` counts finite
estimates for persons and all levels for other facets. The measures
table identifies fixed locations in `Fixed` and leaves their estimated
SEs blank.

For primary EAP person scores, model reliability is \\v/(v+s)\\, where
\\v\\ is the sample variance of finite EAP estimates (denominator
\\n-1\\) and \\s\\ is the mean squared posterior SD for the same
persons. Model separation is \\\sqrt{v/s}\\. This describes posterior
score separation conditional on the fitted calibration; it is not
repeated-sample classification accuracy. `RealReliability` substitutes
the fit-inflated `RealSE` and is a descriptive extension of that
formula. For WLE/JML person scores and facet estimates, true-score
variance is estimated as \\\max(0,v-s)\\ and reliability as
\\\max(0,v-s)/v\\. `ReliabilityBasis` identifies which construction is
used. Undefined quantities remain `NA`.

## Examples

``` r
ratings <- load_mfrmr_data("example_operational")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")
diag <- diagnose_mfrm(fit)

# Inspect reliability/separation per facet and top unexpected rating rows
diag$reliability
#>       Facet  N NTotal NModel NReal                     ReliabilityBasis
#> 1    Person 48     48     48    48 EAP posterior variance decomposition
#> 2     Rater  6      6      6     6     Error-corrected measure variance
#> 3 Criterion  3      3      3     3     Error-corrected measure variance
#>   ModelReliability RealReliability ModelSeparation RealSeparation   Strata
#> 1        0.7298137       0.7037451        1.643518       1.541257 2.388342
#> 2        0.6997470       0.6997470        1.526606       1.526606 2.368807
#> 3        0.8594467       0.8594467        2.472800       2.472800 3.630400
#>   HomogeneityChiSq df       pValue InferenceStatus InferenceReason
#> 1        117.38608 47 5.984077e-08           ready                
#> 2         16.58296  5 5.362549e-03           ready                
#> 3         14.01838  2 9.035407e-04           ready                
head(diag$unexpected, 5)
#>     Person Rater    Criterion Score Expected StdResidual
#> 90    P016   R02 Organization     4 1.733451    3.091554
#> 69    P012   R03 Organization     4 1.873285    2.738938
#> 282   P048   R06 Organization     4 2.074998    2.337698
#> 121   P021   R04      Content     1 2.813615   -2.112261
#> 145   P025   R04     Language     1 2.748569   -2.022906
s <- summary(diag, rater_facet = "Rater", criterion_facet = "Criterion")
subset(s$fit_screen, Facet == "Rater")
#>    Facet Level Persons RatingRows     Infit    Outfit InfitStatus OutfitStatus
#> 49 Rater   R01      16         47 0.9164849 0.9138059      within       within
#> 50 Rater   R02      19         56 1.0889891 1.1716864      within       within
#> 51 Rater   R03      17         50 1.1638217 1.1430048      within       within
#> 52 Rater   R04      16         47 1.0498685 1.0451123      within       within
#> 53 Rater   R05      15         44 0.7912581 0.7900855      within       within
#> 54 Rater   R06      13         38 0.9472955 0.9464262      within       within
#>    Flagged Lower Upper     Basis              Unit Reason  InfitZSTD OutfitZSTD
#> 49   FALSE   0.7   1.3 posterior individual rating        -0.4182654 -0.4101575
#> 50   FALSE   0.7   1.3 posterior individual rating         0.5782530  1.0108983
#> 51   FALSE   0.7   1.3 posterior individual rating         0.9296003  0.8016758
#> 52   FALSE   0.7   1.3 posterior individual rating         0.3271506  0.2945042
#> 53   FALSE   0.7   1.3 posterior individual rating        -1.0705354 -1.0116179
#> 54   FALSE   0.7   1.3 posterior individual rating        -0.1729076 -0.1618030
#>    InfitZSTDStatus OutfitZSTDStatus ZSTDLimit
#> 49          within           within         2
#> 50          within           within         2
#> 51          within           within         2
#> 52          within           within         2
#> 53          within           within         2
#> 54          within           within         2
s$rating_patterns$units
#>   Level Units MultiCriterionUnits AllEqualUnits RepeatedCriterionUnits
#> 1   R01    16                  16             1                      0
#> 2   R02    19                  19             5                      0
#> 3   R03    17                  17             3                      0
#> 4   R04    16                  16             2                      0
#> 5   R05    15                  15             2                      0
#> 6   R06    13                  13             2                      0
s$rating_patterns$by_rater
#>   Level Persons RatingRows AtMinimum AtMaximum RowsWith3Plus BottomTwo TopTwo
#> 1   R01      16         47         4        11            47        18     29
#> 2   R02      19         56         6        13            56        28     28
#> 3   R03      17         50        14         9            50        30     20
#> 4   R04      16         47        12         5            47        26     21
#> 5   R05      15         44        14         4            44        27     17
#> 6   R06      13         38        12         4            38        29      9
#>   BottomTwoPercent TopTwoPercent
#> 1         38.29787      61.70213
#> 2         50.00000      50.00000
#> 3         60.00000      40.00000
#> 4         55.31915      44.68085
#> 5         61.36364      38.63636
#> 6         76.31579      23.68421
head(s$rating_patterns$by_criterion)
#>   Level    Criterion Persons RatingRows AtMinimum AtMaximum RowsWith3Plus
#> 1   R01      Content      15         15         0         5            15
#> 2   R01     Language      16         16         2         3            16
#> 3   R01 Organization      16         16         2         3            16
#> 4   R02      Content      19         19         1         5            19
#> 5   R02     Language      19         19         2         3            19
#> 6   R02 Organization      18         18         3         5            18
#>   BottomTwo TopTwo BottomTwoPercent TopTwoPercent   SDScore
#> 1         4     11         26.66667      73.33333 0.7988086
#> 2         7      9         43.75000      56.25000 0.9574271
#> 3         7      9         43.75000      56.25000 0.9574271
#> 4         8     11         42.10526      57.89474 0.9176629
#> 5        10      9         52.63158      47.36842 0.9048279
#> 6        10      8         55.55556      44.44444 1.0966378
#>   ResidualExpectedCorrelation CorrelationPersons CorrelationRows      Status
#> 1                 0.136884680                 15              15 descriptive
#> 2                 0.304871766                 16              16 descriptive
#> 3                 0.175187515                 16              16 descriptive
#> 4                -0.002634337                 19              19 descriptive
#> 5                 0.206490046                 19              19 descriptive
#> 6                 0.154005217                 18              18 descriptive
s$rating_patterns$residual_pairs
#>   CriterionA   CriterionB MatchedPersons MatchedUnits RepeatedUnits SamePairs
#> 1    Content     Language             44           44             0        88
#> 2    Content Organization             44           44             0        88
#> 3   Language Organization             44           44             0        88
#>   OtherPairs   SameRater   OtherRater         Gap      Status
#> 1         88  0.02833361 -0.228513366  0.25684698 descriptive
#> 2         88 -0.21714830 -0.259565055  0.04241676 descriptive
#> 3         88 -0.20663561 -0.005528774 -0.20110684 descriptive
s$rating_patterns$residual_gap
#>   Pairs UsablePairs        Gap Reason
#> 1     3           3 0.03271897       
pc <- diagnose_mfrm(fit, residual_pca = "facet")
pc$residual_pca_by_facet$Criterion$pca$contribution
#>                    PC1       PC2
#> Content      40.771472 23.430883
#> Language      3.700183 72.784171
#> Organization 55.528345  3.784946
if (FALSE) { # \dontrun{
# Refitting a model for every draw can take time.
pc <- diagnose_mfrm(fit, pca_reps = 999L, pca_seed = 123L,
                    rater_facet = "Rater", criterion_facet = "Criterion")
summary(pc)$pca_reference
summary(pc)$rating_patterns$residual_gap
plot(pc, facet = "Criterion", type = "residual_pca")
} # }
# Preserve the stored double precision, including values next to an endpoint.
tab <- s$fit_screen
for (nm in c("Infit", "Outfit", "Lower", "Upper"))
  tab[[paste0(nm, "Exact")]] <- sprintf("%a", tab[[nm]])
path <- tempfile(fileext = ".csv")
utils::write.csv(tab, path, row.names = FALSE)
restored <- utils::read.csv(path, colClasses = "character")
identical(as.numeric(restored$InfitExact), tab$Infit)
#> [1] TRUE

# Compare one illustrative report row at two decimal places.
fit <- readRDS(system.file("examples", "bias-jml.rds", package = "mfrmr"))$fit
diag <- diagnose_mfrm(fit, mnsq_range = c(0.50, 1.50), zstd_limit = 2)
ref <- data.frame(Facet = "Person", Level = "P048", ObsCount = 8,
                  InfitMnSq = 0.50, OutfitMnSq = NA, InfitZSTD = NA, OutfitZSTD = NA)
s <- summary(diag, reference = ref, digits = 2)
subset(s$fit_summary, Compared > 0)
#>    Facet Statistic Total Available Withheld Flags RoundedFlags
#> 5 Person InfitMnSq    48        48        0    10            9
#>   ChangedByRounding Compared Disagreements RoundedDisagreements
#> 5                 1        1             1                    0
subset(s$fit_checks, !is.na(Agree))
#>     Facet Level ObsCount Statistic Lower Upper     Value Rounded Flagged
#> 48 Person  P048        8 InfitMnSq   0.5   1.5 0.4981927     0.5    TRUE
#>    RoundedFlagged Reason RoundingChanged ReferenceCount Reference
#> 48          FALSE                   TRUE              8       0.5
#>    ReferenceAtLimit ReferenceFlagged ComparisonReason Agree AgreeRounded
#> 48             TRUE            FALSE                  FALSE         TRUE
```
