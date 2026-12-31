# Direct profile score adjustment for a short GMFRM panel

This research prototype belongs to the development checkout. R excludes this folder from the source archive. The ordinary model fit, person scores, standard errors, reports and saved calibration remain unchanged. Use the output to study sensitivity to the simultaneous estimation of many person abilities. It is experimental and unsuitable for operational scoring or rater decisions.

## Reproduce the worked example

In an isolated R 4.6.2 environment with the tested mfrmr 0.4.26, Rcpp, nleqslv and a C++ toolchain, run `Rscript --vanilla example.R` from this directory. Use the [source checksum](source.sha256) to identify the build used in this example. The [example](example.R) generates synthetic ratings and fits the model. To try the [research function](gmfrm-bias.R) on a matching fit, run the following code from the same folder.

```r
source("gmfrm-bias.R")
sensitivity <- gmfrm_bias_study(fit, c("A", "B"))
sensitivity$scope
sensitivity$direction
sensitivity$estimates
sensitivity$nonincreasing
```

The given order requests B minus A. The next three rows give slopes for A, B and the remaining rater. The final eight rows give adjacent-category steps, centered to sum to zero. The original category direction still applies. Check the rubric before attaching a substantive meaning to the sign. The values do not imply that either endpoint is better.

The JML column reproduces the supplied fit. The remaining columns describe the adjusted estimating equation. SE is on the displayed scale. Lower and Upper are individual approximate 95% limits. FamilyLower and FamilyUpper use a Bonferroni adjustment for exactly these 12 targets. Repeating the analysis for other contrasts changes the family. An index j in nonincreasing means that step j + 1 is no higher than step j. The output preserves the step labels and ordering. In this example, the individual interval for B minus A misses the known value 0.95. Its wider family interval covers that value.

## Scope of the checks

- Fit an unpenalized JML model with no anchors or extreme adjustment, two additive facets in the order rater then task, three raters with full-predictor slopes, four tasks and common steps. Declare grades 1 through 9. All nine must occur somewhere. Each retained row must have unit weight. A rater may leave some grades unused.
- The example uses independent speakers and conditionally independent ratings. Each of 96 or 192 speakers receives scores from a pair of raters on the same two or four tasks. Every pair shares the same number of speakers. With two tasks, each rater pair receives equal numbers of the four cyclic pairs of task levels in the order encoded by the fit. These restrictions describe the studied designs. Other layouts need separate validation.
- The code checks the supplied scaling and ordinary profile score, score residual, rank and numerical conditioning. These checks cannot establish uniqueness, conditional independence or interval coverage. No estimate is reported after a failed numerical check.
- A speaker whose grades are all 1 or all 9 contributes zero limiting profile score. Other speakers contribute their full response patterns. The [compiled calculation](score.cpp) uses a convolution for each rater's score total to evaluate the fitted expectation. It applies three successive expectation subtractions to the profile score. The [solver](estimator.R) uses a second-order analytical approximation for initialization and recomputes the Jacobian at the final adjusted root. The covariance is a speaker-level sandwich with factor n/(n − 14) and a t reference with n − 1 degrees of freedom. Slopes are transformed back from the log scale after computing the limits.
- Finite adjustment leaves residual bias, especially when speakers concentrate near the ends of the scale. Threshold order reversals can be frequent in small samples. The unadjusted model likelihood, information criteria, person scores and fit diagnostics do not describe an adjusted refit.

The iterative approach follows [Dhaene and Jochmans, Profile-score adjustments for incidental-parameter problems](https://www.repository.cam.ac.uk/items/a5d03cc5-94cc-488f-aad6-a8fdc05cc937). The GMFRM implementation, finite iteration count and interval procedure require their own validation.
