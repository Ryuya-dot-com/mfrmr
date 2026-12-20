# Measurement Models, Likelihood Estimators, and Standard Errors

`mfrmr` separates three specification choices that are often conflated
in rating-scale software: the **ordered-response model** (`RSM`, `PCM`,
`GMFRM`, random-testlet, or Markov drift), the **calibration
likelihood** (`MML`, `CML`, `JML`, or `JML_jeffreys`), and the
**post-calibration scoring and uncertainty basis** (`EAP` vs `WLE`,
`ModelSE` vs `RealSE` vs `SandwichSE`, and posterior vs plug-in fit mean
squares). This reference states the exact parameterization,
identification constraints, and objective functions implemented by
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
and its companion estimators, paired with minimal reproducible checks.

## Ordered-response model hierarchy

Suppose ratings take integer categories
$`X_{nij} \in \{m_0, m_0 + 1, \dots, m_0 + K\}`$ with declared rubric
minimum $`m_0`$ (`rating_min`) and $`K`$ adjacent transitions
(`rating_max - rating_min`). Write $`k \in \{1, \dots, K\}`$ for the
$`k`$-th step above $`m_0`$, $`\theta_n`$ for the ability of examinee
$`n`$, $`\beta_i`$ for the severity of rater $`i`$, and $`\delta_j`$ for
the difficulty of criterion $`j`$. Additional non-person facets (task,
prompt, wave, mode, or form) enter the linear predictor additively in
the same way.

### Rating Scale Model (`model = "RSM"`)

Under the additive Many-Facet Rating Scale Model (Linacre, 1989;
Andrich, 1978), all rubric elements share one common step ladder
$`\boldsymbol{\tau} = (\tau_1, \dots, \tau_K)`$:

``` math
\log \frac{P(X_{nij} = m_0 + k)}{P(X_{nij} = m_0 + k - 1)} = \theta_n - \beta_i - \delta_j - \tau_k, \qquad \sum_{k=1}^{K} \tau_k = 0.
```

Exponentiating cumulative sums from $`m_0`$ yields the category
probabilities

``` math
P(X_{nij} = m_0 + c) = \frac{\exp\!\left[\sum_{k=1}^{c} (\theta_n - \beta_i - \delta_j - \tau_k)\right]}{\sum_{h=0}^{K} \exp\!\left[\sum_{k=1}^{h} (\theta_n - \beta_i - \delta_j - \tau_k)\right]}, \qquad c \in \{0, \dots, K\},
```

where empty sums ($`c = 0`$ or $`h = 0`$) equal zero.

- **Facet sign convention (`Sign = -1`)**: Every non-person facet enters
  with a minus sign by default (`fit$facets$Sign == -1`). Larger
  positive $`\beta_i`$ indicates **stricter** scoring (lower expected
  rubric scores at fixed $`\theta_n`$), and larger positive $`\delta_j`$
  indicates a **harder** criterion. Selected facets can be reversed to
  positive easiness/leniency orientation via
  `spec = list(positive_facets = ...)`.
- **Origin constraints**: Unanchored non-person facets and the common
  threshold vector $`\boldsymbol{\tau}`$ are each centered to arithmetic
  mean zero (`centering_scope = "auto"`). When $`K = 1`$ (dichotomous
  `0/1` responses), $`\sum_{k=1}^{1} \tau_k = 0`$ forces $`\tau_1 = 0`$,
  reducing `model = "RSM"` to the binary Rasch model.

### Partial Credit Model (`model = "PCM"`)

When rubric criteria (or tasks, items, or raters) use category
transitions differently, `model = "PCM"` assigns a distinct step vector
$`\boldsymbol{\tau}_j = (\tau_{j1}, \dots, \tau_{j K_j})`$ to each level
$`j`$ of `step_facet`:

``` math
\log \frac{P(X_{nij} = m_0 + k)}{P(X_{nij} = m_0 + k - 1)} = \theta_n - \beta_i - \delta_j - \tau_{jk}, \qquad \sum_{k=1}^{K_j} \tau_{jk} = 0 \quad \text{for every } j.
```

Because `mfrmr` estimates both the facet main location $`\delta_j`$ and
a **within-level centered** step vector $`\boldsymbol{\tau}_j`$,
adjacent categories $`m_0 + k - 1`$ and $`m_0 + k`$ have equal
probability ($`P(m_0 + k) = P(m_0 + k - 1)`$) when

``` math
\theta_n - \beta_i = \delta_j + \tau_{jk},
```

that is, at the sum of the criterion’s overall difficulty $`\delta_j`$
and its centered step offset $`\tau_{jk}`$, rather than at $`\tau_{jk}`$
alone. Mixed binary/polytomous rubrics and partially shared ladders are
declared via `category_support` (`category_policy = "preserve"`) and
`step_constraints` without shrinking the modeled rubric range when a
permitted category goes unused in a finite sample.

For two facets with the same category range, MML also allows the
centered step pattern to depend on **both** facets. Use
`step_formula = ~ Rater + Criterion` to share each rater’s deviations
across criteria, or `step_formula = ~ Rater:Criterion` for a separate
pattern within each observed pair. These choices apply to PCM and
full-predictor GMFRM. The location formula is a separate decision. See
[Choosing Rater and Criterion
Steps](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.md)
for a worked comparison and crossing intervals.

### Generalized Many-Facet Rasch Model (`model = "GPCM"`)

The Generalized Many-Facet Rasch Model (`GMFRM`; Uto & Ueno, 2020;
Muraki, 1992), selected with `model = "GPCM"`, introduces positive
multiplicative discrimination parameters across one or more facets in
`slope_facet`. Letting $`\mathcal{S}`$ denote the set of slope-carrying
facets, the composite discrimination for rating $`(n, i, j)`$ is
$`\alpha_{nij} = \prod_{f \in \mathcal{S}} a_{f, \ell(n,i,j)}`$ with
$`a_{f,\ell} > 0`$. Steps may be shared across the rubric
(`step_facet = "Common"`, many-facet `RS-GPCM`) or owned by a specific
facet (`step_facet = "Criterion"`, many-facet `GPCM`).

Two slope placements are available through
`spec = list(slope_type = ...)`:

- **Full-predictor scaling (`slope_type = "full_predictor"`, default)**:
  ``` math
  \log \frac{P(X_{nij} = m_0 + k)}{P(X_{nij} = m_0 + k - 1)} = \alpha_{nij}\bigl(\theta_n - \beta_i - \delta_j - \tau_{jk}\bigr).
  ```
  Under full-predictor scaling, $`\beta_i`$, $`\delta_j`$, and
  $`\tau_{jk}`$ remain on the same latent location scale as
  $`\theta_n`$: shifting ability by $`+\Delta`$ and rater severity by
  $`+\Delta`$ leaves every category probability unchanged.
- **Ability-only scaling (`slope_type = "ability_only"`)**:
  ``` math
  \log \frac{P(X_{nij} = m_0 + k)}{P(X_{nij} = m_0 + k - 1)} = \alpha_{nij}\theta_n - \beta_i - \delta_j - \tau_{jk}.
  ```
  Here $`\alpha_{nij}`$ multiplies examinee ability alone while facet
  locations and steps act on the unscaled log-odds intercept scale.

Multiplicative scale identification under `MML` is controlled by
`spec = list(gpcm_mml_identification = ...)`:

| Identification mode | Constraint on slopes $`a_{f,\ell}`$ | Population distribution $`\theta_n`$ | Typical use |
|----|----|----|----|
| `"free_population"` (default for 1 slope family) | $`\prod_{\ell=1}^{L_f} a_{f,\ell} = 1`$ ($`\sum_\ell \log a_{f,\ell} = 0`$) | Free mean $`\mu`$ and SD $`\sigma`$ | Rater- or criterion-slope `GMFRM` keeping cohort dispersion in logits |
| `"fixed_standard_normal"` | Reference family (`slope_reference`) has $`\prod_\ell a_{f,\ell} = 1`$; non-reference family carries overall level when $`|\mathcal{S}| \ge 2`$ | Fixed $`\theta_n \sim N(0, 1)`$ | Nested likelihood-ratio comparison against `population_sd = 1` `RSM`/`PCM`, or two-family `GMFRM` |
| `"unconstrained_slopes"` | All $`a_{f,\ell} > 0`$ free | Fixed `population_sd = 1` (with `noncenter_facet`) or external unit anchors | Standard item-only `2PL` / `GPCM` calibration |

The logistic metric in
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
matches equation (9) of Uto and Ueno (2020) as printed ($`D = 1`$).
Their Appendix Stan code uses $`D = 1.7`$. The [worked example with
rater-specific
steps](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.html#uto-ueno)
uses `convert_mfrm_metric(fit, constant = 1.7, preserve = "ability")` to
align the two scales. Conversion preserves the log likelihood and
category probabilities. MML and Bayesian estimation may still give
different results.

### Dependence, drift, and joint-interaction extensions

| Specification | Predictor extension | Estimation route and structural requirement |
|----|----|----|
| Joint facet interaction (`formula = ~ Rater + Criterion + Rater:Group`) | Adds zero-margin cell offsets $`\eta_{ig}`$ ($`\sum_i \eta_{ig} = \sum_g \eta_{ig} = 0`$) | Estimated inside [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md); cells with `ObsCount == 0` leave full `CML` interactions unidentified |
| Hierarchical random testlets ([`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)) | 1-stage $`\theta_n + u_{nb}`$ or 2-stage $`\theta_n + u_{nb_1} + v_{nb_1 b_2}`$ nested normal block effects | Dimension-reduced `MML` (Wang & Wilson, 2005; Cai, 2010; Cai, Yang, & Hansen, 2011) for `RSM`/`PCM`; requires multiple observed blocks per examinee to separate person variance from block variance |
| Dynamic rater drift ([`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)) | Wave-indexed severity $`\beta_{i,t} = \beta_{i,t-1} + \varepsilon_{i,t}`$, $`\varepsilon_{i,t} \sim N(0, \sigma_{\text{drift}, i}^2)`$ | Quadrature + Louis information + Laplace empirical Bayes (Uto, 2023; Kass & Steffey, 1989), reporting both `ConditionalSE` and hyperparameter-propagated `TotalSE` |

### Nested comparison, PCM threshold crossover, and normal-metric conversion

Fit nested `RSM`, criterion-step `PCM`, and criterion-slope `GMFRM`
calibrations on `example_core` (`768` ratings; `48` examinees
$`\times`$`4` raters $`\times`$`4` criteria on a `1–4` rubric) under a
common `N(0, 1)` ability scale:

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_core")

fit_rsm <- fit_mfrm(
  ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
  model = "RSM", method = "MML", population_sd = 1
)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
fit_pcm <- fit_mfrm(
  ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
  model = "PCM", step_facet = "Criterion", method = "MML", population_sd = 1
)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable.
fit_gpcm <- fit_mfrm(
  ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score",
  model = "GPCM", step_facet = "Criterion", slope_facet = "Criterion",
  method = "MML", spec = list(gpcm_mml_identification = "fixed_standard_normal")
)
#> Warning: Specification note (not an error): Person population fixed at mean 0
#> and SD 1. Calibration intervals are conditional on these values. A population
#> variance interval is unavailable. The facet origins are also constrained. The
#> fixed cohort mean restricts the calibration. To allow an overall location shift
#> under a fixed population, specify a free unanchored facet with noncenter_facet.

comp_models <- anova(fit_rsm, fit_pcm, fit_gpcm)
comp_models$table[c("Model", "LogLik", "FreeParams", "AIC", "BIC")]
#>      Model    LogLik FreeParams      AIC      BIC
#> 1  fit_rsm -900.0289          8 1816.058 1831.027
#> 2  fit_pcm -893.2660         14 1814.532 1840.729
#> 3 fit_gpcm -892.6401         17 1819.280 1851.091
comp_models$lrt
#>   Simpler  Complex FreeParamsSimpler FreeParamsComplex df     ChiSq    pValue
#> 1 fit_rsm  fit_pcm                 8                14  6 13.525844 0.0354053
#> 2 fit_pcm fit_gpcm                14                17  3  1.251868 0.7405929
```

Verify that under `PCM`, adjacent categories `1` and `2` on `Content`
scored by `R01` have equal probability at
$`\theta = \hat{\beta}_{\text{R01}} + \hat{\delta}_{\text{Content}} + \hat{\tau}_{\text{Content, Step 1}}`$,
and convert the `GMFRM` slopes to the $`D = 1.7`$ normal metric:

``` r

con_steps <- subset(fit_pcm$steps, ScaleLevel == "Content")
con_steps[, c("Step", "Estimate")]
#>     Step    Estimate
#> 4 Step_1 -1.30596861
#> 5 Step_2  0.02745978
#> 6 Step_3  1.27850883
b_r01 <- subset(fit_pcm$facets, Facet == "Rater" & Level == "R01")$Estimate
d_con <- subset(fit_pcm$facets, Facet == "Criterion" & Level == "Content")$Estimate
t_con1 <- con_steps$Estimate[1L]

probs_at_crossover <- predict(
  fit_pcm,
  newdata = data.frame(theta = b_r01 + d_con + t_con1, Rater = "R01", Criterion = "Content"),
  type = "probs"
)
round(probs_at_crossover, 4)
#>           1      2      3      4
#> [1,] 0.4379 0.4379 0.1154 0.0087

normal_gpcm <- convert_mfrm_metric(fit_gpcm, constant = 1.7, preserve = "ability")
normal_gpcm$slopes[, c("Facet", "Level", "Estimate", "ModelSE")]
#> # A tibble: 4 × 4
#>   Facet     Level        Estimate ModelSE
#>   <chr>     <chr>           <dbl>   <dbl>
#> 1 Criterion Accuracy        0.538  0.0707
#> 2 Criterion Content         0.543  0.0750
#> 3 Criterion Language        0.628  0.0860
#> 4 Criterion Organization    0.653  0.0851
```

At
$`\theta = \hat{\beta}_{\text{R01}} + \hat{\delta}_{\text{Content}} + \hat{\tau}_{\text{Content, 1}}`$,
adjacent categories `1` and `2` carry identical predicted probability
(0.4379 vs 0.4379). Dividing the logistic slopes by $`1.7`$ under
`preserve = "ability"` leaves examinee abilities on the fitted scale
while rewriting the criterion slopes on the $`D = 1.7`$ metric.

## Calibration likelihood estimators

[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
supports four maximum-likelihood estimators via `method`, all returning
a uniform `mfrm_fit` object:

| Estimator | Person ability $`\theta_n`$ in calibration | Cohort spread $`\sigma`$ | Extreme person totals | Primary external benchmark |
|----|----|----|----|----|
| `"MML"` | Integrated out over $`\theta_n \mid \mathbf{z}_n \sim N(\mathbf{z}_n^\top\boldsymbol{\gamma}, \sigma^2)`$ | Estimated in logits (`Pop:SD`) by default, or fixed via `population_sd` | Contribute to marginal likelihood at all totals | `TAM` |
| `"CML"` | Eliminated by conditioning on sufficient raw total score $`S_n`$ | Not estimable from conditional likelihood | Contribute zero conditional contrast information (`0` or max pattern) | `eRm` |
| `"JML"` (`"JMLE"`) | Jointly maximized alongside structural parameters | Empirical spread of finite person estimates only | Excluded from calibration when unanchored and `xtreme = 0`; fixed `Person` anchors still contribute | `FACETS` |
| `"JML_jeffreys"` | Jointly maximized with $`\frac{1}{2}\log\det \mathcal{I}(\boldsymbol{\theta}, \boldsymbol{\xi})`$ penalty | Empirical spread of penalized finite estimates | Finite penalized estimates without ad-hoc score adjustment | Firth / Jeffreys penalized JML |

### Marginal Maximum Likelihood (`method = "MML"`)

Let $`\mathcal{O}_n`$ denote the set of observed ratings for examinee
$`n`$, $`\boldsymbol{\xi}`$ the free structural parameters (locations,
steps, interactions, and log-slopes), and
$`\phi(\cdot; \mu_n, \sigma^2)`$ the normal density with
latent-regression mean $`\mu_n = \mathbf{z}_n^\top \boldsymbol{\gamma}`$
(`population_formula`). `MML` maximizes

``` math
\ell_{\text{MML}}(\boldsymbol{\xi}, \boldsymbol{\gamma}, \sigma) = \sum_{n=1}^{N} \log \int_{-\infty}^{\infty} \left[ \prod_{(i,j) \in \mathcal{O}_n} P(X_{nij} \mid \theta, \boldsymbol{\xi}) \right] \phi(\theta; \mathbf{z}_n^\top \boldsymbol{\gamma}, \sigma^2)\, d\theta.
```

- **Free cohort dispersion vs conditional fixed-population inference**:
  With centered facets and steps, additive `RSM` and `PCM` fits estimate
  both the cohort mean (`logits`) and `Pop:SD` (`logits`; variance in
  $`\text{logit}^2`$) by default. Passing `population_sd = 1` fixes the
  ability standard deviation, emits `mfrm_fixed_population_warning`,
  records the constraint in `fit$population$fixed_assumption`, and
  conditions structural intervals on that assumed scale
  (`confint(fit, component = "population")` withholds fixed rows with
  `reason_code = "population_variance_fixed"`).
- **Quadrature order verification (`mml_integration = "auto"`)**: By
  default,
  [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  compares fixed Gauss–Hermite solutions at $`q`$ (default `31`) and
  $`2q + 1`$ (`63`) nodes, continuing refinement (or switching to
  Laplace-adaptive quadrature) until relative free-parameter shifts are
  below `1e-4`, expected-score shifts below `1e-4`, per-rating
  log-likelihood shifts below `1e-6`, and relative structural SE and
  scaled covariance shifts below `1e-3`. Failed sensitivity checks
  withhold inference.
- **Monotone boundary audit**: For unpenalized additive `RSM`/`PCM`
  fits, `fit$boundary_audit` uses `lpSolve` to search for a structural
  direction that weakly increases every observed category probability
  without altering person ability, withholding inference whenever a
  finite structural MLE fails to exist.

### Conditional Maximum Likelihood (`method = "CML"`)

In additive Rasch-family models (`RSM` and `PCM`) with unit observation
weights (`weight = 1`), the examinee raw total score
$`S_n = \sum_{(i,j) \in \mathcal{O}_n} (X_{nij} - m_0)`$ is a minimal
sufficient statistic for $`\theta_n`$. Conditioning on $`S_n`$ yields

``` math
\ell_{\text{CML}}(\boldsymbol{\xi}) = \sum_{n=1}^{N} \left[ \log P(\mathbf{X}_n = \mathbf{x}_n \mid \theta_n = 0, \boldsymbol{\xi}) - \log \gamma_{S_n}(\boldsymbol{\xi}) \right], \qquad \gamma_{S_n}(\boldsymbol{\xi}) = \sum_{\tilde{\mathbf{x}} : \sum (\tilde{x}_{ij} - m_0) = S_n} P(\mathbf{X}_n = \tilde{\mathbf{x}} \mid \theta_n = 0, \boldsymbol{\xi}),
```

where the elementary symmetric polynomial
$`\gamma_{S_n}(\boldsymbol{\xi})`$ sums over all response vectors
achieving the same examinee total $`S_n`$.

- **Distribution-free calibration**: Because $`\theta_n`$ drops out of
  $`\ell_{\text{CML}}(\boldsymbol{\xi})`$ altogether, structural
  parameter consistency does not depend on normality or cohort
  homogeneity, and population ability variance $`\sigma^2`$ cannot be
  estimated from the conditional likelihood.
- **Two-tier model scope**:
  - *Full-rank structural designs*: `method = "CML"` supports **both
    `model = "RSM"` and `model = "PCM"`** whenever the constrained
    facet-and-step design matrix has full rank and observed score
    patterns verify a finite interior solution.
  - *Confounded-location contrast extraction*: When global facet
    locations have a rank deficit (for example, two rater panels scoring
    shared examinees on disjoint criterion subsets),
    [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
    projects onto the identifiable conditional-information subspace
    specifically for **connected, unit-weight additive `RSM`
    calibrations with unrestricted common thresholds and verified
    interior conditional information**. Confounded contrasts are
    reported as `Not identified`, and boundary score patterns withhold
    intervals as `Fit at boundary`.

### Joint Maximum Likelihood (`method = "JML"`)

`method = "JML"` (alias `"JMLE"`) maximizes the joint log-likelihood
simultaneously over active examinee abilities $`\boldsymbol{\theta}`$
and structural parameters $`\boldsymbol{\xi}`$:

``` math
\ell_{\text{JML}}(\boldsymbol{\theta}, \boldsymbol{\xi}) = \sum_{(n,i,j) \in \mathcal{C}} w_{nij} \log P(X_{nij} \mid \theta_n, \boldsymbol{\xi}),
```

matching the estimation target of `FACETS`.

- **Three row counts (`N`, `CalibrationRows`, `FitDiagnosticRows`)**:
  For unpenalized `RSM` and `PCM` fits, `fit$summary` and
  `summary(fit)$overview` distinguish:
  1.  `N`: all retained positive-weight rating rows after input
      filtering.
  2.  `CalibrationRows`: rows entering $`\mathcal{C}`$ in the joint
      likelihood. Under `xtreme = 0`, an unanchored examinee whose
      ratings are all at `rating_min` or all at `rating_max` has no
      finite ability MLE and contributes **zero** `CalibrationRows`. By
      contrast, an examinee fixed via `anchors` (`Facet = "Person"`,
      `ScoreMethod = "fixed_anchor"`) enters `CalibrationRows` even at
      an extreme total because that ability acts as a known offset.
      Setting `xtreme > 0` (such as `0.3`) adjusts extreme person scores
      after unpenalized `RSM`/`PCM` calibration (and enters joint
      calibration directly in `GPCM` and Laplace-penalized `JML`).
  3.  `FitDiagnosticRows`: rows whose predicted score variance is
      strictly positive above numerical tolerance for plug-in `Infit`
      and `Outfit` accumulation.
- **Incidental-parameter dispersion inflation and `NonuniqueValue`**:
  Because the number of nuisance ability parameters grows linearly with
  $`N`$, unpenalized `JML` inflates structural parameter spread outward
  when each examinee receives few ratings (Neyman & Scott, 1948),
  reducing nominal 95% Wald interval coverage in short panels. When the
  joint likelihood contains a flat structural alias direction,
  [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  withholds `Estimate`, [`coef()`](https://rdrr.io/r/stats/coef.html),
  intervals, and `Decision`, isolating the arbitrary stopping coordinate
  in `NonuniqueValue` (shown only when `print(..., details = TRUE)` is
  requested).

### Jeffreys-Penalized Joint Maximum Likelihood (`method = "JML_jeffreys"`)

`method = "JML_jeffreys"` augments the joint log-likelihood with Firth’s
(1993) Jeffreys-prior penalty on the full joint Fisher information
matrix $`\mathcal{I}(\boldsymbol{\theta}, \boldsymbol{\xi})`$:

``` math
\ell_{\text{Jeffreys}}(\boldsymbol{\theta}, \boldsymbol{\xi}) = \ell_{\text{JML}}(\boldsymbol{\theta}, \boldsymbol{\xi}) + \frac{1}{2} \log \det \mathcal{I}(\boldsymbol{\theta}, \boldsymbol{\xi}).
```

The determinant penalty removes first-order $`O(m_n^{-1})`$ score bias,
yields finite ability estimates for extreme-total examinees without
heuristic `xtreme` score shifts, curbs short-panel rater dispersion
inflation, and obtains structural `ModelSE` from the exact
**Block-Schur** complement of the joint information matrix,

``` math
\mathcal{I}_{\text{Schur}}(\boldsymbol{\xi}) = \mathcal{I}_{\xi\xi} - \mathcal{I}_{\xi\theta}\,\mathcal{I}_{\theta\theta}^{-1}\,\mathcal{I}_{\theta\xi}.
```

Because $`\log\det \mathcal{I}(\boldsymbol{\theta}, \boldsymbol{\xi})`$
requires a nonsingular joint information matrix, rank-deficient or
disconnected panels raise an explicit error rather than returning
arbitrary coordinates.

### Side-by-side estimator comparison and JML row accounting

Fit all four likelihood estimators to `example_operational` (`282`
incomplete ratings across `48` examinees, `6` raters, and `3` criteria,
averaging `5.9` ratings per examinee) and compare calibrated rater
severities:

``` r

op <- load_mfrmr_data("example_operational")

fit_mml  <- fit_mfrm(op, "Person", c("Rater", "Criterion"), "Score", method = "MML")
fit_cml  <- fit_mfrm(op, "Person", c("Rater", "Criterion"), "Score", method = "CML")
fit_jml  <- fit_mfrm(op, "Person", c("Rater", "Criterion"), "Score", method = "JML", xtreme = 0)
fit_jeff <- fit_mfrm(op, "Person", c("Rater", "Criterion"), "Score", method = "JML_jeffreys")

raters_table <- function(fit, label) {
  r <- subset(fit$facets, Facet == "Rater")[, c("Level", "Estimate", "ModelSE")]
  names(r)[2:3] <- paste0(label, c("_Est", "_SE"))
  r
}
comp <- Reduce(function(a, b) merge(a, b, by = "Level", sort = FALSE),
               list(raters_table(fit_mml, "MML"),
                    raters_table(fit_cml, "CML"),
                    raters_table(fit_jml, "JML"),
                    raters_table(fit_jeff, "Jeffreys")))
knitr::kable(comp, digits = 3, row.names = FALSE)
```

| Level | MML_Est | MML_SE | CML_Est | CML_SE | JML_Est | JML_SE | Jeffreys_Est | Jeffreys_SE |
|:------|--------:|-------:|--------:|-------:|--------:|-------:|-------------:|------------:|
| R01   |  -0.590 |  0.216 |  -0.533 |  0.264 |  -0.643 |  0.195 |       -0.513 |       0.264 |
| R02   |  -0.391 |  0.200 |  -0.298 |  0.249 |  -0.357 |  0.180 |       -0.286 |       0.249 |
| R03   |   0.179 |  0.209 |   0.310 |  0.251 |   0.374 |  0.195 |        0.300 |       0.251 |
| R04   |   0.164 |  0.214 |   0.195 |  0.262 |   0.235 |  0.203 |        0.188 |       0.263 |
| R05   |   0.204 |  0.224 |   0.026 |  0.282 |   0.032 |  0.223 |        0.024 |       0.282 |
| R06   |   0.433 |  0.241 |   0.300 |  0.289 |   0.359 |  0.242 |        0.286 |       0.287 |

Among the three person-distribution-free calibrations, `CML` (`-0.533`
to `+0.310`) and `JML_jeffreys` (`-0.513` to `+0.300`) agree within
`~0.02` logits on every rater, whereas unpenalized `JML` (`-0.643` to
`+0.374`) expands rater dispersion outward by roughly `20%` (`MML` pools
incomplete assignments under a normal cohort prior). Inspect the free
`MML` cohort dispersion (`SD` in logits) alongside `JML`’s three row
counts on `example_core` (`768` ratings; `16` ratings per examinee)—and
verify how anchoring an extreme-total examinee retains their rows in
`CalibrationRows`:

``` r

fit_mml$population$table
#>          Term  Estimate   ModelSE SandwichSE
#> 1 (Intercept) -0.198146 0.1498906  0.1530236
#> 2          SD  0.864053 0.1548820  0.1424969

core_ext <- ratings
core_ext$Score[core_ext$Person == "P001"] <- 4L

jml_free_ext <- fit_mfrm(core_ext, "Person", c("Rater", "Criterion"), "Score",
                         method = "JML", xtreme = 0, rating_min = 1, rating_max = 4)
benchmarks   <- data.frame(Facet = "Person", Level = c("P001", "P002"), Anchor = c(1.5, -0.5))
jml_anch_ext <- fit_mfrm(core_ext, "Person", c("Rater", "Criterion"), "Score",
                         method = "JML", xtreme = 0, rating_min = 1, rating_max = 4,
                         anchors = benchmarks)

rbind(
  Unanchored_extreme = unlist(jml_free_ext$summary[c("N", "CalibrationRows", "FitDiagnosticRows")]),
  Anchored_extreme   = unlist(jml_anch_ext$summary[c("N", "CalibrationRows", "FitDiagnosticRows")])
)
#>                      N CalibrationRows FitDiagnosticRows
#> Unanchored_extreme 768             752               752
#> Anchored_extreme   768             768               768
```

When `P001` receives all-maximum marks (`4`), unanchored `JML`
(`xtreme = 0`) drops `P001`’s `16` ratings from `CalibrationRows` (`752`
of `768`), whereas pairing `P001` with an interior benchmark script
(`P002`, `Anchor = -0.5`) bounds the free rater origin and retains all
`768` rows in `CalibrationRows` and `FitDiagnosticRows` with an interior
MLE.

## Examinee scoring and rubric-scale transformations

### Latent ability estimators (`EAP`, `WLE`, and `JML`)

Given calibrated structural parameters $`\hat{\boldsymbol{\xi}}`$,
`mfrmr` provides two primary examinee scoring methods for `MML` and
`CML` fits (controlled by `person_score` in
[`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
or `predict(fit, newdata, type = ...)`):

- **Expected a Posteriori (`person_score = "EAP"`, default for `MML`)**:
  ``` math
  \hat{\theta}_n^{\text{EAP}} = \mathbb{E}[\theta \mid \mathbf{x}_n, \hat{\boldsymbol{\xi}}, \hat{\boldsymbol{\gamma}}, \hat{\sigma}], \qquad \text{ModelSE}(\hat{\theta}_n^{\text{EAP}}) = \sqrt{\mathrm{Var}(\theta \mid \mathbf{x}_n, \hat{\boldsymbol{\xi}}, \hat{\boldsymbol{\gamma}}, \hat{\sigma})}.
  ```
  `EAP` exists for extreme response patterns and minimizes mean squared
  error across the cohort distribution by shrinking noisy or extreme
  scores toward the population mean
  $`\mathbf{z}_n^\top\hat{\boldsymbol{\gamma}}`$. Changing
  `person_score` between `"EAP"` and `"WLE"` does not alter the `MML`
  structural calibration likelihood.
- **Warm’s Weighted Likelihood Estimator (`person_score = "WLE"`)**:
  Solves Warm’s (1989) bias-corrected score equation
  ``` math
  \frac{\partial \ell_n(\theta; \hat{\boldsymbol{\xi}})}{\partial \theta} + \frac{J_n(\theta)}{2 I_n(\theta)} = 0, \qquad \text{WLE\_SE}(\hat{\theta}_n^{\text{WLE}}) = I_n(\hat{\theta}_n^{\text{WLE}})^{-1/2},
  ```
  where $`I_n(\theta)`$ is the examinee’s conditional Fisher test
  information and $`J_n(\theta)`$ is the third-moment bias term removing
  $`O(m_n^{-1})`$ outward MLE bias without pulling examinees toward a
  population mean. Each score records a bracketed-root status in
  `WLEStatus` (`"converged"`, `"no_information"`, `"no_root"`, or
  `"not_converged"`).

### Expected rubric averages (`FairM`, `FairZ`, and `reference_plan`)

[`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md)
maps latent logit measures back onto the declared rubric scale
(`[rating_min, rating_max]`):

- **`ObsAvg` and `ExpAvg`**: The unadjusted sample mean of observed
  ratings for that element and the fitted model expectation averaged
  over the element’s actual rating assignments (which equal each other
  for interior Rasch MLEs).
- **`FairM` and `FairZ`**: Model-expected rubric scores holding all
  other facets at their observed-design mean location (`FairM`) or at
  zero logits (`FairZ`). In `GMFRM`, observed-design `FairM` uses an
  observation-weighted geometric reference discrimination; because a
  geometric-mean-one constraint is an identification convention rather
  than a substantive target panel, cross-model score comparisons should
  supply an explicit `reference_plan`.
- **Common `reference_plan` (`reference_scores`)**: Given a data frame
  of target facet combinations and positive `Weight`s ($`w_c > 0`$,
  $`\sum_c w_c = 1`$),
  `fair_average_table(fit, reference_plan = plan, fair_se = TRUE)`
  evaluates every examinee on the identical synthetic rating panel:
  ``` math
  \widehat{\text{Fair}}_{\text{plan}}(\hat{\theta}_n) = \sum_{c=1}^{C} w_c \, \mathbb{E}[X \mid \theta = \hat{\theta}_n, \text{cell } c, \hat{\boldsymbol{\xi}}].
  ```
  Two statistical properties govern interpretation: first, because
  $`g(\theta) = \mathbb{E}[X \mid \theta]`$ is nonlinear, plugging
  $`\hat{\theta}_n^{\text{EAP}}`$ into $`g(\cdot)`$ does not equal the
  posterior expectation $`\mathbb{E}[g(\theta) \mid \mathbf{x}_n]`$;
  second, `fair_se = TRUE`
  ([`confint()`](https://rdrr.io/r/stats/confint.html)) transforms the
  normal latent endpoints
  $`\hat{\theta}_n \pm z_{1-\alpha/2}\text{SE}(\hat{\theta}_n)`$
  monotonically through $`g(\cdot)`$ while holding structural
  calibration parameters and plan weights fixed.

``` r

fit_op_wle <- fit_mfrm(op, "Person", c("Rater", "Criterion"), "Score",
                       method = "MML", person_score = "WLE")
head(fit_op_wle$person[, c("Person", "EAP", "PosteriorSD", "WLE", "WLE_SE", "WLEStatus")], 4)
#>   Person        EAP PosteriorSD         WLE    WLE_SE WLEStatus
#> 1   P001  0.1874298   0.4608246  0.26805113 0.5369700 converged
#> 2   P002  0.5350002   0.4552081  0.69448343 0.5463129 converged
#> 3   P003 -0.0415184   0.4263194 -0.02819294 0.4799990 converged
#> 4   P004  0.1427692   0.4327309  0.19418469 0.4926324 converged

plan <- data.frame(
  Rater     = c("R01", "R02", "R03"),
  Criterion = c("Content", "Language", "Organization"),
  Weight    = c(1, 1, 1)
)
fair_plan <- fair_average_table(fit_op_wle, reference_plan = plan, fair_se = TRUE)
head(fair_plan$reference_scores[, c("Person", "Estimate", "Lower", "Upper", "Units")], 4)
#>   Person Estimate    Lower    Upper          Units
#> 1   P001 2.855188 2.127605 3.457007 original_score
#> 2   P002 3.128886 2.405503 3.627824 original_score
#> 3   P003 2.650461 2.009568 3.254447 original_score
#> 4   P004 2.804910 2.136158 3.382416 original_score
```

`EAP` shrinks positive and negative examinee abilities toward the fitted
cohort mean (-0.198 logits), whereas `WLE` depends only on the
examinee’s observed ratings and calibrated structural parameters.

## Standard errors, fit bases, and readiness checks

### Four standard-error definitions

| Standard error | Formula and conditioning | Available on | Target question |
|----|----|----|----|
| `ModelSE` | $`\bigl([\mathcal{I}(\hat{\boldsymbol{\psi}})^{-1}]_{pp}\bigr)^{1/2}`$ from observed, conditional (`CML`), or Block-Schur (`JML_jeffreys` / `GMFRM` `JML`) information; posterior SD for `MML` `EAP` persons | All estimators (`facets`, `steps`, `slopes`, `person`) | Uncertainty under correct model specification and conditional independence |
| `RealSE` | $`\text{ModelSE} \times \max\!\bigl(1, \sqrt{\text{InfitMnSq}}\bigr)`$ | `facets` and `person` tables (`se_type = "real"`) | Descriptive inflation when element residuals exceed Rasch variance (`FACETS` convention) |
| `SandwichSE` | $`\bigl([\mathcal{I}^{-1} (\sum_{n=1}^{N} \mathbf{s}_n \mathbf{s}_n^\top) \mathcal{I}^{-1}]_{pp}\bigr)^{1/2}`$ clustering rating score vectors $`\mathbf{s}_n`$ by examinee | `MML` structural and population parameters (`se_type = "sandwich"`) | Cluster-robust SE under within-person correlation across multiple independent examinees |
| Contrast `SE` | $`\sqrt{\mathbf{c}^\top \widehat{\boldsymbol{\Sigma}} \mathbf{c}}`$ from full covariance matrix `vcov(fit, facet = ...)` | [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md) (`se_type = "model"` or `"sandwich"`) | Signed comparison of two or more raters/panels, accounting for off-diagonal estimation covariance |

For `GMFRM` discrimination parameters,
`confint(fit, component = "slopes")` forms Wald intervals on the
unconstrained log-slope scale
$`\log \hat{a}_{f,\ell} \pm z_{1-\alpha/2}\text{SE}(\log \hat{a}_{f,\ell})`$
and exponentiates the endpoints so confidence limits remain strictly
positive. Note that `SandwichSE` adjusts interval width around the
additive `MML` estimate without removing point-estimate attenuation
caused by large within-performance random effects; when multiple
criteria share a judge-by-essay impression, model that dependence
directly with
[`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md).

### Posterior-integrated vs plug-in fit mean squares

Let
$`z_{nij}(\theta) = \bigl(X_{nij} - E_{nij}(\theta)\bigr) / \sqrt{W_{nij}(\theta)}`$
denote the standardized rating residual with conditional variance
$`W_{nij}(\theta) = \mathrm{Var}(X_{nij} \mid \theta, \hat{\boldsymbol{\xi}})`$.

- **Plug-in fit (`InfitMnSq`, `OutfitMnSq`)**: Substitutes each
  examinee’s primary point score $`\hat{\theta}_n`$,
  ``` math
  \mathrm{InfitMnSq}_i = \frac{\sum_{(n,j) \in \mathcal{D}_i} W_{nij}(\hat{\theta}_n)\, z_{nij}(\hat{\theta}_n)^2}{\sum_{(n,j) \in \mathcal{D}_i} W_{nij}(\hat{\theta}_n)}, \qquad \mathrm{OutfitMnSq}_i = \frac{1}{|\mathcal{D}_i|} \sum_{(n,j) \in \mathcal{D}_i} z_{nij}(\hat{\theta}_n)^2,
  ```
  matching `FACETS` Table 7 under `JML` and
  [`TAM::msq.itemfitWLE`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html)
  under `MML` with `person_score = "WLE"`.
- **Posterior-integrated fit (`PostInfitMnSq`, `PostOutfitMnSq`)**:
  Populated automatically by `method = "MML"` and selected by default in
  `diagnose_mfrm(..., fit_method = "auto")`. Integrates numerator and
  denominator across each examinee’s quadrature posterior
  $`P(\theta \mid \mathbf{x}_n)`$, matching
  [`TAM::msq.itemfit`](https://rdrr.io/pkg/TAM/man/msq.itemfit.html) and
  avoiding the downward mean-square shrinkage produced by plugging noisy
  point ability estimates into short panels.

Both bases evaluate screening ranges (`[0.70, 1.30]` by default,
inclusive of endpoints) on full-precision unrounded values.

### Optimizer convergence vs inference readiness

`fit$summary$Converged` records only whether the numerical solver
satisfied its gradient or step-size stopping rule. Before reporting
standard errors, $`p`$-values, or confidence intervals, inspect
`summary(fit)$readiness`:

``` r

subset(fit_mml$facets, Facet == "Rater",
       select = c(Level, Estimate, ModelSE, RealSE, SandwichSE, InfitMnSq, PostInfitMnSq))
#>   Level   Estimate   ModelSE    RealSE SandwichSE InfitMnSq PostInfitMnSq
#> 1   R01 -0.5898365 0.2160568 0.2160568  0.2200870 0.7516849     0.9164849
#> 2   R02 -0.3906874 0.1999965 0.1999965  0.1914597 0.9220599     1.0889891
#> 3   R03  0.1788523 0.2091174 0.2091174  0.2429274 0.9960713     1.1638217
#> 4   R04  0.1644793 0.2136370 0.2136370  0.1902835 0.8929777     1.0498685
#> 5   R05  0.2042343 0.2241445 0.2241445  0.1876683 0.6386926     0.7912581
#> 6   R06  0.4329580 0.2406213 0.2406213  0.2095927 0.8066185     0.9472955

V_rater <- vcov(fit_mml, facet = "Rater", se_type = "model")
c_vec <- setNames(rep(0, nrow(V_rater)), rownames(V_rater))
c_vec[c("R06", "R01")] <- c(1, -1)
c(manual_contrast_se = sqrt(drop(t(c_vec) %*% V_rater %*% c_vec)),
  mfrm_contrasts_se  = mfrm_contrasts(fit_mml, list(R6_minus_R1 = c(R06 = 1, R01 = -1)),
                                      facet = "Rater")$estimates$SE)
#> manual_contrast_se  mfrm_contrasts_se 
#>          0.3391975          0.3391975

summary(fit_mml)$readiness
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> character(0)
```

`sqrt(c' V c)` reproduces
[`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
(0.3392 logits) identically, whereas ignoring the off-diagonal
estimation covariance between `R06` and `R01`
(`sqrt(ModelSE_R06^2 + ModelSE_R01^2)`) would misstate the comparison
uncertainty. Whenever connectivity fails, a location rank deficit leaves
the target contrast unidentified, a monotone likelihood boundary is
detected, quadrature order checks remain unstable, or non-unit
observation weights are supplied, `readiness$ready` is `FALSE` (or
`status = "review_required"`) with explicit machine-readable
`reason_codes`.

## References

- Andrich, D. (1978). A rating formulation for ordered response
  categories. *Psychometrika*, 43(4), 561–573. <doi:10.1007/BF02293814>
- Cai, L. (2010). A two-tier full-information item factor analysis model
  with applications. *Psychometrika*, 75(4), 581–612.
  <doi:10.1007/s11336-010-9178-0>
- Cai, L., Yang, J. S., & Hansen, M. (2011). Generalized
  full-information item bifactor analysis. *Psychological Methods*,
  16(3), 221–248. <doi:10.1037/a0023350>
- Firth, D. (1993). Bias reduction of maximum likelihood estimates.
  *Biometrika*, 80(1), 27–38. <doi:10.1093/biomet/80.1.27>
- Kass, R. E., & Steffey, D. (1989). Approximate Bayesian inference in
  conditionally independent hierarchical models (parametric empirical
  Bayes models). *Journal of the American Statistical Association*,
  84(407), 717–726. <doi:10.1080/01621459.1989.10478825>
- Linacre, J. M. (1989). *Many-Facet Rasch Measurement*. MESA Press.
- Muraki, E. (1992). A generalized partial credit model: Application of
  an EM algorithm. *Applied Psychological Measurement*, 16(2), 159–176.
  <doi:10.1177/014662169201600206>
- Neyman, J., & Scott, E. L. (1948). Consistent estimates based on
  partially consistent observations. *Econometrica*, 16(1), 1–32.
  <doi:10.2307/1914288>
- Uto, M. (2023). Dynamic generalized many-facet Rasch model for
  longitudinal rater-mediated assessment. *Behavior Research Methods*,
  55, 3912–3935. <doi:10.3758/s13428-022-01995-9>
- Uto, M., & Ueno, M. (2020). A generalized many-facet Rasch model and
  its Bayesian estimation using Hamiltonian Monte Carlo.
  *Behaviormetrika*, 47, 469–496. <doi:10.1007/s41237-020-00115-7>
- Wang, W.-C., & Wilson, M. (2005). The Rasch testlet model. *Applied
  Psychological Measurement*, 29(2), 126–149.
  <doi:10.1177/0146621604271053>
- Warm, T. A. (1989). Weighted likelihood estimation of ability in item
  response theory. *Psychometrika*, 54(3), 427–450.
  <doi:10.1007/BF02294627>
