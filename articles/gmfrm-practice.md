# GMFRM in Practice: Modeling Rater and Criterion Discrimination

Standard Many-Facet Rasch Models (`RSM` and `PCM`) assume that every
rater and every rubric criterion separates examinee abilities with the
same sharpness (common discrimination slope $`a = 1`$). In operational
performance assessments, that assumption can fail: one rater may cluster
scores near the middle or react inconsistently to ability differences
(low discrimination), while another separates ability levels sharply
(high discrimination), or one rubric criterion may carry stronger
construct signal than another.

The **Generalized Many-Facet Rasch Model** (`GMFRM`; Uto & Ueno, 2020),
selected in `mfrmr` with `model = "GPCM"` (or alias `model = "GMFRM"`),
relaxes equal discrimination by estimating positive multiplicative
slopes across one or more facets. This guide walks through how to decide
whether a `GMFRM` is warranted, how to interpret its outputs, and how to
report it cleanly.

> **Recommendation on estimator:** Although
> [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
> also implements `GMFRM` under `method = "JML"`, **prefer
> `method = "MML"` for operational `GMFRM` calibrations**. Under `JML`,
> slope parameters can drift toward numerical boundaries in small or
> moderate panels; see [Identification and Likelihood Boundaries for
> GMFRM Discrimination
> Slopes](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-slope-boundaries.md)
> and [Models, Estimators, and Standard
> Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)
> for the underlying equations.

## 1. Choosing a GMFRM specification

Choose the **category steps**, the facets that carry **discrimination
slopes** (`slope_facet`), and where the slope enters the linear
predictor (`slope_type`). The table covers common steps and a single
step facet. If both raters and criteria can change the spacing, use
`step_formula` in place of `step_facet`. [Choosing Rater and Criterion
Steps](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.md)
compares additive and pair-specific steps on observed writing ratings.

| Assessment hypothesis | `step_facet` | `slope_facet` | Model family |
|----|----|----|----|
| Raters share a common rubric step ladder, but differ in sharpness | `"Common"` | `"Rater"` | Many-facet `RS-GPCM` |
| Criteria have distinct step ladders and differ in sharpness | `"Criterion"` | `"Criterion"` | Many-facet `GPCM` |
| Criteria have distinct step ladders while raters differ in sharpness | `"Criterion"` | `"Rater"` | Many-facet `GPCM` (rater slopes) |
| Each rater has a distinct step ladder and both tasks and raters have slopes (Uto & Ueno, 2020) | `"Rater"` | `c("Task", "Rater")` | Two-family `GMFRM` |
| Both raters and criteria differ in sharpness | `"Common"` or `"Criterion"` | `c("Rater", "Criterion")` | Two-family `GMFRM` |

By default, `spec = list(slope_type = "full_predictor")` scales the
entire linear predictor
$`\alpha_{nij}(\theta_n - \beta_i - \delta_j - \tau_{jk})`$, keeping
$`\beta_i`$, $`\delta_j`$, and $`\tau_{jk}`$ on the same logit location
scale as $`\theta_n`$. Set `slope_type = "ability_only"` only when you
specifically want
$`\alpha_{nij}\theta_n - \beta_i - \delta_j - \tau_{jk}`$.

## 2. First check: Does variable discrimination actually improve fit?

Before adopting a more complex model, test whether unequal slopes
improve fit over a nested `RSM` or `PCM` on the exact same ratings and
population specification.

### Case A: An equal-slope panel (`example_core`) — stay with `RSM`

On the bundled `example_core` dataset (`48` examinees $`\times`$`4`
raters $`\times`$`4` criteria), compare free-population `MML` `RSM`
against a rater-slope `RS-GPCM`
(`step_facet = "Common", slope_facet = "Rater"`):

``` r

library(mfrmr)

core <- load_mfrmr_data("example_core")

core_rsm <- fit_mfrm(
  core, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "MML"
)
core_gmfrm <- fit_mfrm(
  core, "Person", c("Rater", "Criterion"), "Score",
  model = "GPCM", step_facet = "Common", slope_facet = "Rater",
  method = "MML"
)

core_anova <- anova(core_rsm, core_gmfrm)
core_anova$table[c("Model", "LogLik", "FreeParams", "AIC", "BIC")]
#>        Model    LogLik FreeParams      AIC      BIC
#> 1   core_rsm -899.9969         10 1819.994 1838.706
#> 2 core_gmfrm -899.7216         13 1825.443 1849.769
core_anova$lrt
#>    Simpler    Complex FreeParamsSimpler FreeParamsComplex df     ChiSq
#> 1 core_rsm core_gmfrm                10                13  3 0.5506458
#>      pValue
#> 1 0.9076319
tidy(core_gmfrm, "slopes", se_type = "model")[c("term", "estimate", "std.error", "conf.low", "conf.high")]
#> # A tibble: 4 × 5
#>   term  estimate std.error conf.low conf.high
#>   <chr>    <dbl>     <dbl>    <dbl>     <dbl>
#> 1 R01      0.934     0.122    0.723      1.21
#> 2 R02      1.07      0.136    0.838      1.38
#> 3 R03      1.03      0.134    0.798      1.33
#> 4 R04      0.967     0.131    0.741      1.26
```

Adding three free rater-slope parameters yields $`\chi^2(3) = 0.55`$
($`p = 0.908`$), and both `AIC` and `BIC` favor the simpler `RSM`. Every
rater slope lies close to `1.0` with confidence intervals spanning
`1.0`. Here, **retaining `RSM` is the right modeling decision**.

### Case B: A heterogeneous-slope panel — where `GMFRM` makes a difference

Now consider a synthetic 60-examinee panel scored by four raters on four
criteria (`1–4` rubric) in which rater discrimination genuinely differs:
`R01` discriminates weakly (noisy/flattened scoring), `R02` and `R03`
are moderate, and `R04` discriminates sharply.

Generate the heterogeneous-slope rating sheet in R

``` r

set.seed(202612)
n_p <- 60L
theta <- rnorm(n_p, mean = 0, sd = 1)
rater_b <- c(R01 = -0.35, R02 = -0.10, R03 = 0.15, R04 = 0.30)
rater_a <- c(R01 = 0.45, R02 = 0.95, R03 = 1.25, R04 = 1.85)
rater_a <- rater_a / exp(mean(log(rater_a)))
crit_d <- c(Accuracy = 0.30, Content = -0.25, Language = 0.10, Organization = -0.15)
steps <- c(-0.90, 0.00, 0.90)

panel <- expand.grid(
  Person = sprintf("P%03d", seq_len(n_p)),
  Rater = names(rater_b),
  Criterion = names(crit_d),
  stringsAsFactors = FALSE
)
p_idx <- match(panel$Person, sprintf("P%03d", seq_len(n_p)))
eta <- theta[p_idx] - rater_b[panel$Rater] - crit_d[panel$Criterion]
a_vec <- rater_a[panel$Rater]
cum_steps <- c(0, cumsum(steps))
logits <- outer(a_vec * eta, 0:3) - outer(a_vec, cum_steps)
probs <- exp(logits - apply(logits, 1, max))
probs <- probs / rowSums(probs)
u <- runif(nrow(panel))
panel$Score <- 1L + rowSums(u >= t(apply(probs, 1, cumsum))[, 1:3])
```

Fit both `RSM` and rater-slope `GMFRM` under the default free-population
`MML` identification (`gpcm_mml_identification = "free_population"`,
which sets the geometric mean of rater slopes to `1.0` while keeping
cohort mean and SD free in logits):

``` r

fit_rsm <- fit_mfrm(
  panel, "Person", c("Rater", "Criterion"), "Score",
  model = "RSM", method = "MML", rating_min = 1, rating_max = 4
)
fit_gmfrm <- fit_mfrm(
  panel, "Person", c("Rater", "Criterion"), "Score",
  model = "GPCM", step_facet = "Common", slope_facet = "Rater",
  method = "MML", rating_min = 1, rating_max = 4
)

comp <- anova(fit_rsm, fit_gmfrm)
comp$table[c("Model", "LogLik", "FreeParams", "AIC", "BIC")]
#>       Model    LogLik FreeParams      AIC      BIC
#> 1   fit_rsm -1114.033         10 2248.065 2269.009
#> 2 fit_gmfrm -1087.989         13 2201.979 2229.205
comp$lrt
#>   Simpler   Complex FreeParamsSimpler FreeParamsComplex df    ChiSq
#> 1 fit_rsm fit_gmfrm                10                13  3 52.08669
#>         pValue
#> 1 2.870338e-11
```

Here, freeing rater slopes improves log-likelihood substantially
($`\chi^2(3) = 52.09`$, $`p < 0.001`$) and lowers both `AIC` and `BIC`.

## 3. Interpreting slopes, category curves, and Fisher information

Extract the slope table with `tidy(..., "slopes", se_type = "model")`
and inspect both the forest plot (`type = "slopes"`) and conditional
category curves (`type = "category_curves"`):

``` r

slopes <- tidy(fit_gmfrm, "slopes", se_type = "model")[
  c("term", "estimate", "std.error", "conf.low", "conf.high", "inference_status")
]
slopes
#> # A tibble: 4 × 6
#>   term  estimate std.error conf.low conf.high inference_status
#>   <chr>    <dbl>     <dbl>    <dbl>     <dbl> <chr>           
#> 1 R01      0.486    0.0640    0.375     0.629 ready           
#> 2 R02      0.907    0.104     0.724     1.14  ready           
#> 3 R03      1.21     0.133     0.973     1.50  ready           
#> 4 R04      1.88     0.210     1.51      2.34  ready

plot(fit_gmfrm, type = "slopes", palette = "okabe_ito")
```

![Forest plot of four estimated rater discrimination slopes relative to
geometric mean 1.0, followed by conditional four-category probability
curves comparing low-discrimination rater R01 with high-discrimination
rater R04 on
Content.](gmfrm-practice_files/figure-html/slope-interpretation-1.png)

``` r

plot(
  fit_gmfrm,
  type = "category_curves",
  newdata = data.frame(Rater = c("R01", "R04"), Criterion = "Content"),
  palette = "okabe_ito"
)
```

![Forest plot of four estimated rater discrimination slopes relative to
geometric mean 1.0, followed by conditional four-category probability
curves comparing low-discrimination rater R01 with high-discrimination
rater R04 on
Content.](gmfrm-practice_files/figure-html/slope-interpretation-2.png)

Keep two interpretation rules in mind:

1.  **Discrimination is distinct from severity**: A larger slope means
    steeper category-probability curves and sharper separation between
    lower- and higher-ability examinees—**not** stricter scoring, and
    not automatically a “better” rater (an overly extreme slope can also
    signal rigid or stereotyped scoring). Always read
    `tidy(fit_gmfrm, "facets")` (severity) alongside
    `tidy(fit_gmfrm, "slopes")` (discrimination).
2.  **Relative scale**: Under one-family `free_population`
    identification, slopes have geometric mean `1.0`. Here `R04` (1.88,
    95% CI \[1.51, 2.34\]) separates examinees nearly four times as
    sharply as `R01` (0.49, 95% CI \[0.38, 0.63\]).

### How slope differences govern measurement precision (`compute_information()`)

In a Rasch model, equally active raters contribute similar Fisher
information near the center of the ability scale. In a `GMFRM`, Fisher
information scales with the square of discrimination ($`a^2`$), so
high-discrimination raters contribute a far larger share of total
precision:

``` r

info <- compute_information(
  fit_gmfrm,
  theta_range = c(-3, 3),
  theta_points = 61L,
  by = "Rater"
)
info_zero <- subset(
  info$level_information,
  Theta == 0,
  select = c(Level, Information, InformationShare, SEWithout)
)
info_zero
#>     Level Information InformationShare SEWithout
#> 121   R01   0.9631422       0.06155554 0.2609661
#> 122   R02   2.7846519       0.17797034 0.2788333
#> 123   R03   4.2958839       0.27455494 0.2968152
#> 124   R04   7.6030407       0.48591918 0.3525922
plot(info, type = "level_information", palette = "okabe_ito")
```

![Conditional Fisher information curves across minus 3 to plus 3 logits
for the four raters under the fitted GMFRM, showing R04 contributing the
largest peak and R01 the flattest
curve.](gmfrm-practice_files/figure-html/gmfrm-information-1.png)

Even though every rater scored the exact same number of essays, at
$`\theta = 0`$ rater `R04` supplies 48.6% of total test information
whereas `R01` supplies 6.2% (dropping `R04` increases conditional
`SEWithout` much more sharply than dropping `R01`).

## 4. Impact on examinee ability scores (`EAP`)

Under `RSM`, every rater’s mark carries equal weight in scoring an
examinee. Under `GMFRM`, scores from low-discrimination raters are
automatically down-weighted relative to scores from high-discrimination
raters. Compare examinee `EAP` estimates between `fit_rsm` and
`fit_gmfrm`:

``` r

eap_cmp <- data.frame(
  Person = fit_rsm$person$Person,
  RSM_EAP = fit_rsm$person$Estimate,
  GMFRM_EAP = fit_gmfrm$person$Estimate
)
eap_cmp$Shift <- eap_cmp$GMFRM_EAP - eap_cmp$RSM_EAP
c(
  Correlation = cor(eap_cmp$RSM_EAP, eap_cmp$GMFRM_EAP),
  MaxAbsShift = max(abs(eap_cmp$Shift))
)
#> Correlation MaxAbsShift 
#>   0.9923089   0.3764352
head(eap_cmp[order(-abs(eap_cmp$Shift)), ], 5)
#>    Person    RSM_EAP GMFRM_EAP      Shift
#> 60   P060 -1.3627005 -1.739136 -0.3764352
#> 14   P014  0.7307368  1.098233  0.3674958
#> 17   P017 -1.7611304 -2.084116 -0.3229858
#> 59   P059 -1.7611304 -2.058998 -0.2978679
#> 41   P041 -1.4838784 -1.749501 -0.2656227
```

While the overall correlation remains high (0.992), individual examinee
scores shift by up to 0.376 logits—enough to matter for examinees near a
cut score whenever `R01` and `R04` disagree on the same essay.

## 5. Two-family slopes, regularization, and normal-metric conversion (`D = 1.7`)

### Rater-specific steps with task and rater slopes

[Uto and Ueno (2020, equation
9)](https://doi.org/10.1007/s41237-020-00115-7) let each rater have a
severity, a consistency parameter and a set of category steps. For
person $`j`$, task $`i`$ and rater $`r`$, the adjacent-category log odds
are

``` math
\log\frac{P(Y_{jir}=k)}{P(Y_{jir}=k-1)}
= D\,\alpha_i\alpha_r(\theta_j-\beta_i-\beta_r-d_{rk}).
```

Here $`k`$ indexes transitions starting at 1 for scores starting at 0.
`step_facet` accepts **one** name. Each level of that facet has its own
steps. Use `"Common"` for a shared set. Passing two names is an error.
`slope_facet` accepts multiple names and their slopes multiply.

This complete panel has 110 people, three tasks and three raters. Each
rater uses scores 0, 1 and 2. On the logistic metric ($`D=1`$) the two
centered steps are $`-h_r`$ and $`h_r`$. A wider gap makes the middle
score more probable at the same location and slope near the center of
the scale.

``` r

set.seed(4121)
theta <- rnorm(110)
ratings <- expand.grid(Person = seq_along(theta), Task = paste0("T", 1:3),
                       Rater = paste0("R", 1:3), stringsAsFactors = FALSE)
i <- match(ratings$Task, paste0("T", 1:3))
r <- match(ratings$Rater, paste0("R", 1:3))
a <- c(0.7, 1, 1 / 0.7)[i] * c(0.75, 1, 1.2)[r]
z <- theta[ratings$Person] - c(-0.5, 0.1, 0.4)[i] - c(0.15, 0.7, 1.25)[r]
h <- c(0.65, 0.85, 1.05)[r]
mass <- cbind(1, exp(a * (z + h)), exp(2 * a * z))
prob <- mass / rowSums(mass)
u <- runif(nrow(ratings))
ratings$Score <- (u > prob[, 1]) + (u > rowSums(prob[, 1:2]))
```

The ability distribution is standard normal. Task difficulties sum to
zero, task discriminations multiply to one and the two steps sum to zero
within each rater. A shift in severity moves both transitions together.
A change in the step gap moves them apart or closer together.

``` r

fit_uto <- fit_mfrm(
  ratings, person = "Person", facets = c("Task", "Rater"), score = "Score",
  model = "GMFRM", method = "MML", person_score = "EAP",
  step_facet = "Rater", slope_facet = c("Task", "Rater"),
  spec = list(slope_reference = "Task", slope_type = "full_predictor",
              gpcm_mml_identification = "fixed_standard_normal"),
  control = list(mml_integration = "adaptive", quad_points = 41L, reltol = 1e-10)
)
fit_uto$steps[, c("ScaleLevel", "FromCategory", "ToCategory", "Estimate")]
#>   ScaleLevel FromCategory ToCategory   Estimate
#> 1         R1            0          1 -0.7300627
#> 2         R1            1          2  0.7300627
#> 3         R2            0          1 -1.0982640
#> 4         R2            1          2  1.0982640
#> 5         R3            0          1 -1.1242724
#> 6         R3            1          2  1.1242724
fit_uto$facets[, c("Facet", "Level", "Estimate")]
#>   Facet Level   Estimate
#> 1  Task    T1 -0.6482594
#> 2  Task    T2  0.2755132
#> 3  Task    T3  0.3727461
#> 4 Rater    R1  0.2003211
#> 5 Rater    R2  0.8459165
#> 6 Rater    R3  1.4484517
fit_uto$slopes[, c("Facet", "Level", "Estimate")]
#>   Facet Level  Estimate
#> 1  Task    T1 0.8178336
#> 2  Task    T2 0.8218565
#> 3  Task    T3 1.4877812
#> 4 Rater    R1 0.7729071
#> 5 Rater    R2 0.9096780
#> 6 Rater    R3 1.2010800
```

Equation (9) is printed with $`D=1`$. The Appendix Stan program uses
$`D=1.7`$ for both the likelihood and the pointwise log likelihood. With
task slopes as the reference, divide the rater slopes by 1.7 to express
the fit on the Appendix metric while keeping ability fixed.

``` r

app <- convert_mfrm_metric(fit_uto, constant = 1.7, preserve = "ability")
app$slopes[, c("Facet", "Level", "Estimate")]
#> # A tibble: 6 × 3
#>   Facet Level Estimate
#>   <chr> <chr>    <dbl>
#> 1 Task  T1       0.818
#> 2 Task  T2       0.822
#> 3 Task  T3       1.49 
#> 4 Rater R1       0.455
#> 5 Rater R2       0.535
#> 6 Rater R3       0.707
stopifnot(app$slope_family == "Rater",
          isTRUE(all.equal(app$steps$Estimate, fit_uto$steps$Estimate)))
```

MML integrates over ability and estimates the calibration parameters by
maximizing the marginal likelihood. The paper uses Hamiltonian Monte
Carlo and reports posterior means. The metric conversion preserves the
category probabilities of a given calibration. Priors and uncertainty in
calibration can still lead to different estimates and person scores.

### Two slope families (`c("Rater", "Criterion")`)

When both raters and criteria may vary in discrimination, pass both
facet names to `slope_facet` and name a `slope_reference` family under
`gpcm_mml_identification = "fixed_standard_normal"` (so the reference
family has geometric mean `1.0` while the non-reference family carries
the overall scale level):

``` r

fit_two_fam <- fit_mfrm(
  panel, "Person", c("Rater", "Criterion"), "Score",
  model = "GPCM",
  step_facet = "Common",
  slope_facet = c("Rater", "Criterion"),
  method = "MML",
  spec = list(
    gpcm_mml_identification = "fixed_standard_normal",
    slope_reference = "Criterion"
  )
)
fit_two_fam$slopes[, c("Facet", "Level", "Estimate", "ModelSE")]
#>       Facet        Level  Estimate   ModelSE
#> 1     Rater          R01 0.5329500 0.1002342
#> 2     Rater          R02 1.0302759 0.1637101
#> 3     Rater          R03 1.3921366 0.2142636
#> 4     Rater          R04 2.1327135 0.3306457
#> 5 Criterion     Accuracy 1.1811829 0.1455794
#> 6 Criterion      Content 1.0633442 0.1285661
#> 7 Criterion     Language 0.8572924 0.1016687
#> 8 Criterion Organization 0.9287097 0.1092989
summary(fit_two_fam)$readiness[c("ready", "status", "reason_codes")]
#> $ready
#> [1] TRUE
#> 
#> $status
#> [1] "ready"
#> 
#> $reason_codes
#> character(0)
```

Always compare slopes **within** each facet family rather than
interpreting the overall level of the non-reference family as a
substantive difference between facets.

### Regularizing slopes in small samples (`slope_prior_sd`)

In smaller panels where an unrestricted slope can become poorly
determined, you can place a zero-mean normal prior (in logits) on the
centered log-slopes via `control = list(slope_prior_sd = 0.5)`. Always
report the prior SD when regularization is used, and verify
`summary(fit)$readiness` before interpreting intervals.

### Converting to the scaled-logistic metric (`D = 1.7`)

For the earlier model with a single slope family, the same conversion
rescales its rater slopes. Match the slope reference and the location
constraints before comparing published estimates.

``` r

fit_d17 <- convert_mfrm_metric(fit_gmfrm, constant = 1.7, preserve = "ability")
fit_d17$slopes[, c("Facet", "Level", "Estimate", "ModelSE")]
#> # A tibble: 4 × 4
#>   Facet Level Estimate ModelSE
#>   <chr> <chr>    <dbl>   <dbl>
#> 1 Rater R01      0.286  0.0376
#> 2 Rater R02      0.534  0.0612
#> 3 Rater R03      0.711  0.0784
#> 4 Rater R04      1.10   0.123
```

This exact reparameterization preserves log likelihood, category
probabilities, fit statistics and `FairM`.

## 6. Reporting checklist and example write-up

Whenever you report a `GMFRM` calibration in a manuscript, state five
items explicitly:

1.  **Step structure** (`step_facet = "Common"` vs facet-specific `PCM`
    steps)
2.  **Slope-carrying facet(s)** (`slope_facet`) and **slope placement**
    (`full_predictor` vs `ability_only`)
3.  **Estimation method and scale identification** (`MML`,
    `free_population` vs `fixed_standard_normal`, and any
    `slope_prior_sd`)
4.  **Scaling metric** (logistic $`D = 1`$ or converted $`D = 1.7`$)
5.  **Model comparison and numerical readiness**
    ([`anova()`](https://rdrr.io/r/stats/anova.html) AIC/BIC/LRT and
    `summary(fit)$readiness`)

**Example report.** We compared a common-step Rating Scale Model (`RSM`)
against a rater-discrimination Generalized Many-Facet Rasch Model
(`RS-GPCM`; `model = "GPCM"`, `step_facet = "Common"`,
`slope_facet = "Rater"`, `slope_type = "full_predictor"`) calibrated by
marginal maximum likelihood (`MML`) on the logistic metric ($`D = 1`$)
with rater-slope geometric mean constrained to `1.0` and cohort ability
mean and SD freely estimated. Both models converged and passed numerical
readiness and quadrature checks. Allowing rater discrimination to vary
improved fit over `RSM` ($`\chi^2(3) = 52.09`$, $`p < .001`$;
$`\text{AIC} = 2202.0`$ vs $`2248.1`$, $`\text{BIC} = 2229.2`$ vs
$`2269.0`$). Relative rater discrimination ranged from 0.49 (`R01`, 95%
CI \[0.38, 0.63\]) to 1.88 (`R04`, 95% CI \[1.51, 2.34\]).

## Where to go next

- **[Models, Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md)**:
  Exact `GMFRM` equations, `full_predictor` vs `ability_only` algebra,
  and `gpcm_mml_identification` modes.
- **[Identification and Likelihood Boundaries for GMFRM Discrimination
  Slopes](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-slope-boundaries.md)**:
  Diagnosing zero-slope boundaries and extreme-score nonidentification
  when slope intervals are withheld.
- **[Category Probability
  Surfaces](https://ryuya-dot-com.github.io/mfrmr/articles/probability-surfaces.md)**
  and **[Visualization
  Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.md)**:
  Explore how difficulty, step spacing, and discrimination interact
  interactively.
