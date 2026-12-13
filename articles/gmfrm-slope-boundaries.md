# Identification and Likelihood Boundaries for GMFRM Discrimination Slopes

In a Generalized Many-Facet Rasch Model (`GMFRM`), a positive slope
parameter measures how sharply ratings separate examinee abilities
across categories. Under joint maximum likelihood (`method = "JML"`), an
optimizer can terminate at a numerical slope value even when the
likelihood has no interior maximum and standard errors cannot be formed.
Three minimal paired-task response patterns illustrate how interior
solutions differ from zero-slope boundaries and extreme-score
nonidentification.

## Paired-task specification with anchored difficulties and zero thresholds

Consider one rater scoring examinees on two tasks (`Easy` and `Hard`)
using a `0–2` rubric. Fixing task difficulties at `-1` and `+1` logits
and fixing both adjacent-category thresholds at `0` establishes the
logit scale directly so the maximum-likelihood slope can be verified
analytically:

``` r

library(mfrmr)

fit_pairs <- function(easy, hard) {
  ratings <- data.frame(
    Person = rep(seq_along(easy), 2),
    Rater  = "R",
    Task   = rep(c("Easy", "Hard"), each = length(easy)),
    Score  = c(easy, hard)
  )
  fit_mfrm(
    ratings, "Person", c("Rater", "Task"), "Score",
    model = "GMFRM", method = "JML",
    slope_facet = "Rater", step_facet = "Common",
    rating_min = 0, rating_max = 2,
    anchors = data.frame(Facet = "Task", Level = c("Easy", "Hard"), Anchor = c(-1, 1)),
    step_constraints = data.frame(Level = "shared", From = 0:1, To = 1:2, Value = 0)
  )
}
```

## Interior maximum, zero-slope boundary, and extreme-score nonidentification

Compare three paired-score configurations under the anchored task order:

1.  **Aligned pairs (`original`)**: Four examinees score `(2, 0)` on
    `(Easy, Hard)`, two score `(1, 1)`, and one scores `(0, 2)`.
2.  **Reversed pairs (`swapped`)**: Scores on `Easy` and `Hard` are
    exchanged while keeping the task anchors at `-1` and `+1`.
3.  **Extreme totals (`extreme`)**: Every examinee receives either
    `(0, 0)` or `(2, 2)`.

``` r

easy <- c(0, 1, 1, 2, 2, 2, 2)
hard <- 2 - easy
fits <- list(
  original = fit_pairs(easy, hard),
  swapped  = fit_pairs(hard, easy),
  extreme  = fit_pairs(c(0, 2), c(0, 2))
)
do.call(rbind, lapply(fits, function(fit) {
  data.frame(
    slope = fit$slopes$Estimate,
    SE    = fit$slopes$ModelSE,
    ready = fit$readiness$ready
  )
}))
```

    ##                 slope        SE ready
    ## original 6.931472e-01 0.3668997  TRUE
    ## swapped  6.144212e-06        NA FALSE
    ## extreme  1.000000e+00        NA FALSE

- **Interior maximum (`original`)**: Every examinee has a total score of
  `2`, so each fitted examinee ability is `0` by symmetry. Category
  counts on `Easy` are `1, 2, 4`; each adjacent category is twice as
  frequent as the lower one, yielding an exact interior
  maximum-likelihood slope of $`\log(2) \approx 0.693`$ with a finite
  `ModelSE` and `ready = TRUE`.
- **Zero-slope boundary (`swapped`)**: Examinees score higher on the
  task anchored as harder (`+1` logit) than on the task anchored as
  easier (`-1` logit). Under the positivity constraint on slopes, the
  log-likelihood increases monotonically as the slope approaches `0`
  from above. The small printed value reflects the numerical boundary
  stop, and both `ModelSE` and confidence intervals are withheld
  (`ready = FALSE`).
- **Extreme-score nonidentification (`extreme`)**: Under standard `JML`
  handling of all-minimum and all-maximum examinee totals, neither
  examinee contributes interior information about discrimination. Every
  positive slope yields the same retained conditional fit, so the
  returned coordinate carries no information about rater discrimination.

## Auditing missing slope intervals via readiness reason codes

Before interpreting any `GMFRM` discrimination estimate, inspect
`fit$readiness$ready`, `fit$readiness$reason_codes`, and
`fit$slopes$ModelSE`. When slope intervals are withheld, cross-tabulate
observed score pairs across tasks or criteria, verify the sign and
ordering of any external location anchors, and count examinees with
non-extreme variation across rated elements. Inspecting the raw score
pairs separates a substantive reversal against anchored task
difficulties (`swapped`) from complete absence of within-person contrast
(`extreme`).
