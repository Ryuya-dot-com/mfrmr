# Fast Estimation, Diagnostics, and Generalizability for Many-Facet Models

Estimates Many-Facet Rasch Measurement models (`RSM`, `PCM`, and `GPCM`)
including step constraints, declarative category support, explanatory
facet covariates, and joint interactions via high-speed C++ Joint
Maximum Likelihood, Jeffreys-penalized JML with Block-Schur standard
errors, Gauss-Hermite and Laplace-adaptive Marginal Maximum Likelihood
(with `EAP`, Warm's `WLE`, latent regression, and sandwich covariances),
Conditional Maximum Likelihood, and Markov rater drift models. Also
provides multi-threaded batch estimation, graph connectivity checks,
`Fair(M)`, `Real SE`, `RajuSA-Welch` pairwise bias and parallel
split-element DFF, color-vision-safe ggplot2 graphics, and
Generalizability (`G-Study`) and Decision (`D-Study`) planning.

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, "Person", c("Rater", "Criterion"), "Score")
summary(fit)$overview
#>   Model Method   N Persons FreeParams    LogLik      AIC      BIC Converged
#> 1   RSM    MML 768      48         10 -899.9969 1819.994 1838.706      TRUE
#>   Iterations InferenceReady InferenceStatus BIC_N BICUnit
#> 1         13           TRUE           ready    48 persons
```
