# Fast Estimation, Diagnostics, and Generalizability for Many-Facet Models

Estimates Many-Facet Rasch Measurement models (`RSM`, `PCM`, and
`GPCM`/`GMFRM`) including step constraints, declarative category
support, explanatory facet covariates, and joint interactions via
high-speed C++ Joint Maximum Likelihood (`JML`), Jeffreys-penalized JML
with Block-Schur standard errors (`JML_jeffreys`), Gauss-Hermite and
Laplace-adaptive Marginal Maximum Likelihood (`MML`, with `EAP`, Warm's
`WLE`, latent regression, and sandwich covariances), Conditional Maximum
Likelihood (`CML`), hierarchical random-testlet MML, and Markov rater
drift models. Also provides graph connectivity and design-rank checks,
`Fair(M)`, `Real SE`, `RajuSA-Welch` local/pairwise bias (`FACETS`
Tables 7, 13, and 14), parallel split-element differential facet
functioning (DFF), color-vision-safe ggplot2 graphics, and
Generalizability (`G-Study`) and Decision (`D-Study`) planning.

## Where to start

- **One-stop FACETS-aligned workflow**:
  [`mfrm_analysis`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  with `model = "RSM", method = "JML"` (omit `method` for the package
  default `"MML"`).

- **Direct calibration**:
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  (`RSM`, `PCM`, `GPCM`),
  [`fit_mfrm_testlet`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  (within-person random blocks), and
  [`fit_mfrm_drift`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)
  (wave-indexed drift).

- **Design checks and contrasts**:
  [`check_mfrm_connectivity`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md),
  [`check_mfrm_testlet_design`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.md),
  [`describe_mfrm_data`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md),
  and
  [`mfrm_contrasts`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md).

- **Diagnostics, bias, and reporting**:
  [`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
  [`fair_average_table`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md),
  [`estimate_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md),
  [`analyze_dff`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md),
  [`mfrmr_output_guide`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md),
  and
  [`render_mfrm_report`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md).

- **Generalizability planning**:
  [`mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md),
  [`mfrm_d_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md),
  and
  [`compute_information`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md).

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(
  ratings,
  person = "Person",
  facets = c("Rater", "Criterion"),
  score = "Score",
  model = "RSM",
  method = "JML"
)
summary(fit)$overview
#>   Model Method   N Persons FreeParams    LogLik      AIC     BIC Converged
#> 1   RSM    JML 768      48         56 -820.9488 1753.898 2013.95      TRUE
#>   Iterations CalibrationRows FitDiagnosticRows InferenceReady InferenceStatus
#> 1          6             768               768           TRUE           ready
#>   BIC_N BICUnit
#> 1   768 ratings
```
