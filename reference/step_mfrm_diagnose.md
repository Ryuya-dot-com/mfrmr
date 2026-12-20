# Step 3: Diagnose Raters, Fair(M), Real SE, Bias (RajuSA-Welch), and DFF

Computes rater diagnostic flags (`Infit`/`Outfit` `MnSq` and `ZSTD`,
`Fair(M)`, `ModelSE` vs `RealSE`), extracts unexpected rating cells
(`|StdResidual| >= 2.0`), estimates `RajuSA-Welch` pairwise bias, and
optionally screens group-level DFF and cut-score classification
sensitivity.

## Usage

``` r
step_mfrm_diagnose(
  wf,
  mnsq_range = c(0.7, 1.3),
  zstd_limit = 2,
  bias_df_method = c("facets", "classical"),
  dff_group = NULL,
  dff_method = c("mml_lrt", "cml_lrt", "raju_welch", "mh", "logistic"),
  cut_scores = NULL,
  threads = 1L,
  fit_method = c("auto", "posterior", "plugin"),
  dff_min_obs = 2L,
  dff_focal = NULL,
  dff_p_adjust = "holm",
  dff_repeated = c("screen", "withhold"),
  dff_reference = NULL
)
```

## Arguments

- wf:

  A `tidymfrm` workflow object with a fitted `$fit`.

- mnsq_range:

  Acceptable `Infit MnSq` interval for rater screening (default
  `c(0.70, 1.30)`).

- zstd_limit:

  Absolute `ZSTD` screening threshold (default `2.0`).

- bias_df_method:

  Degrees-of-freedom convention for 2-way pairwise bias screening:
  `"facets"` (FACETS 4.5.3 `RajuSA-Welch` / von Davier 2025) or
  `"classical"`.

- dff_group:

  Optional person-group column name in `data` for DFF screening. Inspect
  person overlap and score frequencies in `summary(wf)$dff_support`,
  group counts in `diagnostics$dff_eligibility` and decisions in
  `summary(wf)$dff_screening`. If no rater qualifies, the workflow warns
  and retains the exclusions without a test table.

- dff_min_obs:

  Minimum ratings per group for each rater. The workflow defaults to
  two. Use ten to match the default of
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md).

- dff_focal:

  Optional focal group label passed to
  [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md).

- dff_reference:

  Optional reference group label. Specify both labels when more than two
  groups are present.

- dff_repeated:

  Use `"screen"` to report the usual results or `"withhold"` to suppress
  inference for the comparison if any person has multiple ratings at a
  rater level in the selected groups. See
  [`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
  for limitations.

- dff_p_adjust:

  Adjustment for primary DFF tests, passed to
  [`stats::p.adjust()`](https://rdrr.io/r/stats/p.adjust.html).

- dff_method:

  DFF estimator when `dff_group` is supplied (`"mml_lrt"`, `"cml_lrt"`,
  `"raju_welch"`, `"mh"`, or `"logistic"`).

- cut_scores:

  Optional finite numeric `Fair(M)` cutoffs on the rubric scale. The
  inverse averages expected category scores using each person's retained
  rating weights and step-group mix, with mean facet locations and the
  geometric reference discrimination used by `mfrmr`. `CutLogit` is `NA`
  when mixtures imply different thresholds; `CutLogitMin`/`CutLogitMax`
  give their range.

- threads:

  Number of C++ worker threads for split-rater DFF refits (default
  `1L`).

- fit_method:

  Fit-statistic basis used for rater screening: `"auto"` (default; uses
  posterior-integrated `PostInfitMnSq`/`PostInfitZSTD` matching
  [`TAM::msq.itemfit`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html) for
  `MML`, and point-estimate plug-in `InfitMnSq`/`InfitZSTD` for
  `JML`/`CML`), `"posterior"`, or `"plugin"`. `RealSE` always uses
  plug-in `InfitMnSq`.

## Value

Updated `tidymfrm` workflow object with `$diagnostics`.

## Details

Rater screens and intervals are withheld when calibration is not
numerically ready; `Review required` is distinct from `Acceptable`. A
missing Infit MnSq on the selected basis gives `Infit MnSq unavailable`
and excludes that rater from the evaluated and flagged counts. Rater SDs
use the unweighted retained scores. Endpoint counts use the allowed
minimum and maximum for each rating's step group. Cutoff sensitivity
uses a normal approximation conditional on the fitted calibration, not a
confidence statement about true pass status. It does not include
calibration uncertainty or guarantee coverage under misspecification.
`Available_ModelSE`/`Available_RealSE` count persons contributing to
each borderline count. A wholly unavailable count is `NA`, not zero.
Cutoffs at or outside a person's attainable open Fair(M) range have no
finite logit inverse. `PassCount` and `PassRatePct` remain descriptive,
with denominator `PassAvailable`. See
[`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
for refit restrictions.

## Examples

``` r
utils::data("mfrmr_example_core", package = "mfrmr")
wf <- mfrm_workflow(mfrmr_example_core, "Person", c("Rater", "Criterion"), "Score") |>
  step_mfrm_measure(model = "RSM", method = "MML") |>
  step_mfrm_diagnose(cut_scores = c(2.5, 3.0))
tidy(wf, component = "raters")
#> # A tibble: 4 × 30
#>   facet term  estimate std.error real.se sandwich.se interval.se interval_basis
#>   <chr> <chr>    <dbl>     <dbl>   <dbl>       <dbl>       <dbl> <chr>         
#> 1 Rater R01     -0.183    0.0820  0.0820      0.0830      0.0820 real          
#> 2 Rater R02     -0.307    0.0831  0.0831      0.0747      0.0831 real          
#> 3 Rater R03      0.179    0.0819  0.0819      0.0842      0.0819 real          
#> 4 Rater R04      0.312    0.0831  0.0831      0.0930      0.0831 real          
#> # ℹ 22 more variables: conf.low <dbl>, conf.high <dbl>, inference_status <chr>,
#> #   inference_reason <chr>, fair_m <dbl>, infit_mnsq <dbl>, infit_zstd <dbl>,
#> #   outfit_mnsq <dbl>, outfit_zstd <dbl>, post_infit_mnsq <dbl>,
#> #   post_infit_zstd <dbl>, post_outfit_mnsq <dbl>, post_outfit_zstd <dbl>,
#> #   fit_basis <chr>, observed_sd <dbl>, observed_min <dbl>, observed_max <dbl>,
#> #   at_minimum <int>, at_maximum <int>, score_pattern <chr>, flag <chr>,
#> #   action <chr>
```
