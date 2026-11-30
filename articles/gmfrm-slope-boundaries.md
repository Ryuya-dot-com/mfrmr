# When can ratings identify a discrimination slope?

A rater scored the same people on two tasks using a 0–2 rubric. Suppose
the task difficulties are known. Can the ratings tell us how sharply
this rater distinguishes levels of performance? A generalized many-facet
Rasch model (GMFRM) describes this discrimination by a positive slope.
In mfrmr 0.4.0 a joint maximum likelihood (JML) fit can print a slope
even when its standard error is unavailable. The response pairs explain
why.

### Compare three patterns of ratings

For this example, fix the easier and harder tasks at −1 and +1 logit and
fix both category steps at zero. These choices give the slope a known
scale and let us check the answer by hand. Each pair of scores belongs
to one person.

``` r

library(mfrmr)
fit_pairs <- function(easy, hard) {
  ratings <- data.frame(Person = rep(seq_along(easy), 2), Rater = "R",
                        Task = rep(c("Easy", "Hard"), each = length(easy)),
                        Score = c(easy, hard))
  fit_mfrm(ratings, "Person", c("Rater", "Task"), "Score", model = "GMFRM",
           method = "JML", slope_facet = "Rater", step_facet = "Common",
           rating_min = 0, rating_max = 2,
           anchors = data.frame(Facet = "Task", Level = c("Easy", "Hard"),
                                Anchor = c(-1, 1)),
           step_constraints = data.frame(Level = "shared", From = 0:1,
                                         To = 1:2, Value = 0))
}
```

In the first panel, four people receive 2 on the easy task and 0 on the
hard task, two receive 1 on both, and one receives the reverse pair. In
the second panel we swap the tasks’ scores while keeping their anchored
difficulties. In the third, each person receives either two minimum or
two maximum scores.

``` r

easy <- c(0, 1, 1, 2, 2, 2, 2)
hard <- 2 - easy
fits <- list(original = fit_pairs(easy, hard),
             swapped = fit_pairs(hard, easy),
             extreme = fit_pairs(c(0, 2), c(0, 2)))
do.call(rbind, lapply(fits, function(fit) {
  data.frame(slope = fit$slopes$Estimate, SE = fit$slopes$ModelSE,
             ready = fit$readiness$ready)
}))
```

    ##                 slope        SE ready
    ## original 6.931472e-01 0.3668997  TRUE
    ## swapped  6.144212e-06        NA FALSE
    ## extreme  1.000000e+00        NA FALSE

- **Original pairs.** Every person totals two points across the tasks
  and has a fitted ability of zero by symmetry. The easy-task category
  counts are 1, 2 and 4. Each adjacent category is twice as frequent as
  the previous one, giving a slope of `log(2)` (about 0.69) and a finite
  SE.
- **Swapped pairs.** People now tend to score higher on the harder task.
  The best fit under the positive-slope model is approached as the slope
  goes to zero. A tiny printed slope marks that limit. Its usual
  standard error and interval are unavailable.
- **Extreme totals.** With the default JML treatment of extreme scores,
  neither person contributes to slope calibration. Any positive slope
  fits the retained calibration information equally well. The printed
  value cannot tell us how well this rater distinguishes performances.

### Read a result from your own panel

Inspect `fit$readiness$reason_codes` and `fit$slopes$ModelSE`. If the
fit withholds the interval, inspect the original score pairs and rubric,
check the direction and spacing of any anchors, and count people whose
ratings vary across tasks. The same numerical warning can arise in both
of the last two panels. The ratings distinguish a conflict with the
anchored task order from a panel with no information about
discrimination.
