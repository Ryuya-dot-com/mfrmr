# Category Probability Surfaces Across Ability and Rater Severity

Conditional category-probability surfaces evaluate how expected rubric
score probabilities vary jointly across examinee ability ($`\theta`$)
and counterfactual shifts in rater severity ($`\Delta\beta`$), holding
discrimination slopes, criterion difficulties, and category thresholds
at their calibrated values. Both horizontal axes are expressed in
logits; positive severity shifts correspond to stricter scoring.

## Interactive GMFRM surfaces by rater, criterion, and score threshold

Select a calibrated rater, rubric criterion, and exact (`Score = k`) or
cumulative (`Score >= k`) event in each view below. The dark trajectory
along `Severity change = 0` traces the fitted rater’s conditional
response curve across `-3` to `+3` logits of examinee ability; rotating
either surface synchronizes both camera angles for direct vertical
comparison.

Reference surface (default: R01 on Content)

Rater R01 R02 R03 R04 Criterion Accuracy Content Language Organization
Score event Score = 1 Score = 2 Score = 3 Score = 4 Score ≥ 2 Score ≥ 3
Score ≥ 4

Comparison surface (default: R03 on Content)

Rater R01 R02 R03 R04 Criterion Accuracy Content Language Organization
Score event Score = 1 Score = 2 Score = 3 Score = 4 Score ≥ 2 Score ≥ 3
Score ≥ 4

For the four-category rubric (`1–4`), `Score ≥ 3` sums the predicted
probabilities of categories `3` and `4`. To compare adjacent category
probabilities within one rater–criterion cell, set identical `Rater` and
`Criterion` selections in both views and choose different `Score event`
options.

## Predictor invariance and point predictions at ability zero

The bundled `GMFRM` fit (`measurement-fits.rds`) estimates
rater-specific discrimination slopes and criterion-specific step
thresholds under the full-predictor parameterization
(`Formula = "full_predictor"`), where discrimination multiplies
$`(\theta_n - \beta_i - \delta_j - \tau_{jk})`$. Increasing rater
severity by $`\Delta\beta`$ logits therefore produces the exact same
category probability vector as evaluating the original rater at ability
$`\theta_n - \Delta\beta`$. Models parameterized with
`slope_type = "ability_only"` scale $`\theta_n`$ alone and do not share
this shift invariance.

Differences between two calibrated raters on the dark
`Severity change = 0` trajectories reflect both their location estimates
($`\beta_i`$) and their discrimination slopes ($`a_i`$), whereas
differences across criteria reflect criterion locations ($`\delta_j`$)
and criterion-specific thresholds ($`\tau_{jk}`$). All plotted values
are conditional point predictions holding calibrated parameters fixed:

``` r

library(mfrmr)
fit <- readRDS(system.file("examples", "measurement-fits.rds", package = "mfrmr"))$gpcm
ctx <- data.frame(Rater = c("R01", "R03"), Criterion = "Content")
p <- predict(fit, newdata = ctx, theta = 0, type = "probs")
data.frame(ctx, P_exactly_3 = p[, "3"], P_at_least_3 = rowSums(p[, c("3", "4")]))
```

    ##   Rater Criterion P_exactly_3 P_at_least_3
    ## 1   R01   Content   0.4451485    0.6853383
    ## 2   R03   Content   0.4378588    0.5783268
