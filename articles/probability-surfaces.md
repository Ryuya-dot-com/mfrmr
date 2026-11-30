# Compare GMFRM probability surfaces

How likely is a particular score if the same performance is rated by
someone else or on a different criterion? Select a rater, a criterion
and a score event in each panel. Compare the dark lines for the **fitted
raters**. The surface shows what the model predicts if that rater’s
severity changes by up to one logit, holding discrimination, criterion
difficulty and steps fixed. Both horizontal axes are in logits. A
positive change represents a more severe rater.

Rater R01 R02 R03 R04 Criterion Accuracy Content Language Organization
Score event Score = 1 Score = 2 Score = 3 Score = 4 Score ≥ 2 Score ≥ 3
Score ≥ 4

Rater R01 R02 R03 R04 Criterion Accuracy Content Language Organization
Score event Score = 1 Score = 2 Score = 3 Score = 4 Score ≥ 2 Score ≥ 3
Score ≥ 4

Both panels use the same ability, severity-change and probability
scales. Hover to read the probability at a point. Rotate either panel to
change both viewing angles. To compare categories, set the same rater
and criterion on both sides and select different score events. For this
four-point rubric, “Score ≥ 3” adds the probabilities of scores 3 and 4.

### What the calculation holds fixed

The bundled synthetic GMFRM has rater-specific discrimination and
criterion-specific steps. On the dark line the severity change is zero,
so the probabilities come directly from the calibrated rater–criterion
combination. For this model, discrimination multiplies the full
predictor. Increasing rater severity by `d` logits therefore gives the
same category probabilities as predicting at `theta - d` in the original
context. A GMFRM that applies discrimination only to ability requires a
different adjustment.

Differences between calibrated raters can reflect both severity and
discrimination. Differences between criteria can reflect difficulty and
step locations. The surfaces show conditional point predictions. To
reproduce the two default readouts at ability zero:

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
