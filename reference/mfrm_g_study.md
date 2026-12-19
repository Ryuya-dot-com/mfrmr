# Estimate Univariate and Multivariate Generalizability Study Variance Components

Estimates variance and covariance components for balanced or unbalanced
crossed and nested rating designs using Henderson Method 1
(`method = "urgenova"`), ANOVA, or `MINQUE(0)`.

## Usage

``` r
mfrm_g_study(
  data, scores = NULL, person = "Person", rater = "Rater", task = "Task",
  method = c("anova", "minque0", "urgenova"), missing = c("error", "omit"),
  facets = NULL, nesting = NULL, score = NULL, weights = NULL,
  d_study_grid = NULL, truncate_negative = TRUE,
  facet_roles = NULL, fixed_weights = NULL)
```

## Arguments

- data:

  A `data.frame` of observed ratings.

- scores:

  Character vector naming one or more score columns.

- person:

  Character string naming the person identifier column.

- rater:

  Character string naming the rater column when `facets = NULL`.

- task:

  Character string naming the task column when `facets = NULL`.

- method:

  Variance-component estimator (`"anova"`, `"minque0"`, or
  `"urgenova"`).

- missing:

  Missing-value policy (`"error"` or `"omit"`).

- facets:

  Character vector of non-person facet column names.

- facet_roles:

  Optional character vector naming each non-person facet column exactly
  once with `"random"` or `"fixed"`. Use the column names in the data,
  including when `facets` has display labels. By default all declared
  facets are random. The person is the object of measurement. A fixed
  facet retains the observed levels in every plan.

- fixed_weights:

  Optional list named by fixed facet column. Each entry is a nonnegative
  numeric vector summing to one, named by all observed levels. Omitted
  facets receive equal weights. Weights multiply across fixed facets.
  Use `weights` separately for score columns.

- nesting:

  Optional named character vector `c(Child = "Parent")` declaring nested
  facets.

- score:

  Alias for `scores` in univariate designs.

- weights:

  Optional composite weights matching `scores` (accepted across
  `"anova"`, `"minque0"`, and `"urgenova"`, and never overriding the
  selected `method`). Weights are used as supplied: `c(1, 1)` forms a
  sum, while `c(.5, .5)` forms an average. For multi-score `"anova"` or
  `"minque0"`, name every score in the vector or matrix rows (e.g.,
  `c(Content = 0.6, Organization = 0.4)`); for `"urgenova"`, weights
  must be nonnegative with positive sum. Composite weights can also be
  supplied or overridden in
  [`mfrm_d_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md).

- d_study_grid:

  Optional candidate D-Study design grid `data.frame` (or named list),
  accepting either singular facet names (`Rater`, `Criterion`), plural
  names (`Raters`, `Tasks`, `Criteria`), or `n_<facet>` with positive
  integer counts. Supply counts for random facets only. Nested-facet
  counts are per parent level.

- truncate_negative:

  Logical; whether to clamp negative variance estimates at zero.

## Value

An `mfrm_gtheory` object for every estimator, with `method_code`,
`design`, raw score covariance matrices in `components`, composite
`variance_components`, `g_study_summary`, and a `d_study` table.
Method-specific numerical ingredients and unavailable summaries are
recorded explicitly. Incomplete ANOVA/MINQUE designs require a future
`design_grid`; observed pool sizes are not silently interpreted as
planned replication. Use `summary(g)$component_diagnostics` to inspect
covariance definiteness. For Henderson, `vc_vcov` describes the supplied
composite. For ANOVA/MINQUE,
`vcov(g, score = ..., assumption = "normal")` selects score or composite
sampling uncertainty. Balanced ANOVA supports
`confint(g, method = "mls", assumption = "normal")`; this interval
construction is not applied to unbalanced Henderson estimates. `tidy(g)`
reports covariance entries for ANOVA/MINQUE; Henderson's composite table
additionally includes interval status.

## Details

### Fixed and random facets

Supply a complete crossed table with one row per person and combination
of all observed facet levels. Missing identifiers, missing scores,
repeated cells and nesting are unsupported with fixed facets, even with
`missing = "omit"`. At least one random facet must remain. With all
facets fixed and no replicate observations, independent repeat error
cannot be identified by this procedure.

Each score is averaged over the specified fixed levels within each
person-by-random-facet cell before fitting the selected estimator. This
preserves covariance contributions to the weighted score. For example,
with common fixed tasks, a person's stable pattern across those tasks
contributes to universe score variance. Rater-by-task variation still
contributes to error when drawing new raters. The analysis does not
estimate separate fixed-level effects or their covariance matrices. For
separate covariance matrices, supply the levels as score columns and use
`weights`. ANOVA and MINQUE(0) allow one or two remaining random facets.
Henderson allows up to four.

For mixed roles, `design$facet_roles`, `design$fixed_weights` and
`design$source_rows` retain the specification and original row count.
`data` and `n_obs` refer to weighted cells. The D-study varies only the
random counts and reports the number of original rows per person,
including all fixed levels. Refit from the original rows to change the
roles or level weights. These choices concern observed scores and do not
change the Rasch calibration or set anchors.

### Henderson Method 1 (urGENOVA) estimation

Henderson Method 1 solves the expected mean-product equations for the
declared crossed or nested random-effects design. A rank-deficient
coefficient matrix is rejected: the data cannot distinguish the
requested variance components. For `urgenova`, unidentified components
and too few complete observations signal an error of class
`"mfrm_gstudy_unavailable"`. Negative raw estimates are retained in
`RawEstimate`; `truncate_negative` controls their use in projected point
estimates. For `urgenova`, zero total variance or negative
universe/projected error variance gives an unavailable G/Phi (`NA`),
with the reason in `GStatus`/`PhiStatus`; see
[`mfrm_d_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md).
When within-cell replicates or unequal allocations are present,
`g_study_summary` and `univariate` weight each non-person variance
component by the mean across persons of \\\sum_c (n\_{p,j,c}/N_p)^2\\,
where \\n\_{p,j,c}\\ is the number of person \\p\\'s \\N_p\\ observed
ratings sharing level \\c\\ of component \\j\\ (and \\1/N_p\\ for the
independent within-cell replicate residual), corresponding to each
person's equal-weight average of all observed ratings; `d_study`
evaluates future balanced candidate designs with one rating per planned
cell (`TotalRatingsPerPerson = prod(facets)`). Reloading saved Henderson
results refreshes these observed multipliers from stored `data`, or
marks observed `G`/`Phi` and their intervals unavailable if `data` was
removed.

### Sampling covariance and confidence intervals

The `urgenova` sampling covariance uses the Gaussian quadratic-form
identity \\\operatorname{Cov}(y'Ay,y'By)=2\operatorname{tr}(AVBV)\\ with
the actual assignment pattern, including imbalance and replication. The
working covariance \\V\\ substitutes nonnegative component estimates
(negative raw estimates are zeroed for this calculation). This is a
plug-in covariance, not an exact finite-sample distribution or a
model-free uncertainty estimate.
[`confint()`](https://rdrr.io/r/stats/confint.html) uses Satterthwaite
chi-square approximations for positive components and logit delta
intervals for G/Phi (matching `truncate_negative`: clamped components
have zero derivative when `TRUE`, while all finite components contribute
when `FALSE`); boundary coefficients may have unavailable intervals
(`NA`). The approximation is particularly limited near zero components
and in sparse designs. As a conservative reporting guard, positive
components with Satterthwaite degrees of freedom below 1 have both
endpoints set to `NA`. This cutoff is not a coverage guarantee for other
components. The named `status` attribute of the interval matrix records
`unstable_satterthwaite_df`, the approximation used, or numerical
unavailability. `tidy(gt)` and workflow reports carry these statuses and
95% component intervals. MLS intervals for the balanced ANOVA
representation use different mean-product information and are not
substituted for this unbalanced Henderson approximation.

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
gt <- mfrm_g_study(ratings, scores = "Score", person = "Person",
                   facets = c("Rater", "Criterion"), method = "urgenova")
mfrm_d_study(gt)
#>    Rater Criterion TotalRatingsPerPerson UniverseVar RelErrorVar AbsErrorVar
#> 1      1         1                     1   0.3411705  0.60029120  0.65161114
#> 2      2         1                     2   0.3411705  0.30232189  0.33969446
#> 3      3         1                     3   0.3411705  0.20299879  0.23572223
#> 4      4         1                     4   0.3411705  0.15333724  0.18373612
#> 5      6         1                     6   0.3411705  0.10367569  0.13175000
#> 6      8         1                     8   0.3411705  0.07884492  0.10575695
#> 7      1         2                     2   0.3411705  0.31006975  0.34967710
#> 8      2         2                     4   0.3411705  0.15612302  0.18178299
#> 9      3         2                     6   0.3411705  0.10480745  0.12581829
#> 10     4         2                     8   0.3411705  0.07914966  0.09783594
#> 11     6         2                    12   0.3411705  0.05349187  0.06985359
#> 12     8         2                    16   0.3411705  0.04066298  0.05586241
#> 13     1         3                     3   0.3411705  0.21332927  0.24903242
#> 14     2         3                     6   0.3411705  0.10739007  0.12914584
#> 15     3         3                     9   0.3411705  0.07207700  0.08918364
#> 16     4         3                    12   0.3411705  0.05442047  0.06920255
#> 17     6         3                    18   0.3411705  0.03676393  0.04922145
#> 18     8         3                    24   0.3411705  0.02793566  0.03923090
#> 19     1         4                     4   0.3411705  0.16495903  0.19871008
#> 20     2         4                     8   0.3411705  0.08302359  0.10282726
#> 21     3         4                    12   0.3411705  0.05571177  0.07086632
#> 22     4         4                    16   0.3411705  0.04205587  0.05488585
#> 23     6         4                    24   0.3411705  0.02839996  0.03890538
#> 24     8         4                    32   0.3411705  0.02157201  0.03091515
#> 25     1         6                     6   0.3411705  0.11658879  0.14838774
#> 26     2         6                    12   0.3411705  0.05865711  0.07650868
#> 27     3         6                    18   0.3411705  0.03934655  0.05254900
#> 28     4         6                    24   0.3411705  0.02969127  0.04056916
#> 29     6         6                    36   0.3411705  0.02003599  0.02858931
#> 30     8         6                    48   0.3411705  0.01520835  0.02259939
#> 31     1         8                     8   0.3411705  0.09240367  0.12322657
#> 32     2         8                    16   0.3411705  0.04647387  0.06334939
#> 33     3         8                    24   0.3411705  0.03116394  0.04339034
#> 34     4         8                    32   0.3411705  0.02350897  0.03341081
#> 35     6         8                    48   0.3411705  0.01585401  0.02343128
#> 36     8         8                    64   0.3411705  0.01202652  0.01844152
#>       RelSEM    AbsSEM         G       Phi   GStatus PhiStatus MeetsG80
#> 1  0.7747846 0.8072243 0.3623838 0.3436511 Available Available    FALSE
#> 2  0.5498381 0.5828331 0.5301857 0.5010839 Available Available    FALSE
#> 3  0.4505539 0.4855123 0.6269565 0.5913933 Available Available    FALSE
#> 4  0.3915830 0.4286445 0.6899194 0.6499642 Available Available    FALSE
#> 5  0.3219871 0.3629738 0.7669403 0.7214119 Available Available    FALSE
#> 6  0.2807934 0.3252029 0.8122809 0.7633688 Available Available     TRUE
#> 7  0.5568391 0.5913350 0.5238781 0.4938433 Available Available    FALSE
#> 8  0.3951241 0.4263602 0.6860546 0.6523916 Available Available    FALSE
#> 9  0.3237398 0.3547087 0.7649941 0.7305753 Available Available    FALSE
#> 10 0.2813355 0.3127874 0.8116920 0.7771423 Available Available     TRUE
#> 11 0.2312831 0.2642983 0.8644617 0.8300499 Available Available     TRUE
#> 12 0.2016506 0.2363523 0.8935060 0.8593003 Available Available     TRUE
#> 13 0.4618758 0.4990315 0.6152762 0.5780562 Available Available    FALSE
#> 14 0.3277042 0.3593687 0.7605896 0.7254064 Available Available    FALSE
#> 15 0.2684716 0.2986363 0.8255839 0.7927668 Available Available     TRUE
#> 16 0.2332819 0.2630638 0.8624325 0.8313667 Available Available     TRUE
#> 17 0.1917392 0.2218591 0.9027240 0.8739178 Available Available     TRUE
#> 18 0.1671397 0.1980679 0.9243154 0.8968697 Available Available     TRUE
#> 19 0.4061515 0.4457691 0.6740774 0.6319370 Available Available    FALSE
#> 20 0.2881381 0.3206669 0.8042792 0.7684059 Available Available     TRUE
#> 21 0.2360334 0.2662073 0.8596264 0.8280097 Available Available     TRUE
#> 22 0.2050753 0.2342773 0.8902584 0.8614191 Available Available     TRUE
#> 23 0.1685229 0.1972445 0.9231541 0.8976378 Available Available     TRUE
#> 24 0.1468741 0.1758270 0.9405308 0.9169139 Available Available     TRUE
#> 25 0.3414510 0.3852113 0.7453054 0.6968946 Available Available    FALSE
#> 26 0.2421923 0.2766020 0.8532940 0.8168243 Available Available     TRUE
#> 27 0.1983596 0.2292357 0.8965971 0.8665319 Available Available     TRUE
#> 28 0.1723116 0.2014179 0.9199398 0.8937256 Available Available     TRUE
#> 29 0.1415485 0.1690837 0.9445304 0.9226814 Available Available     TRUE
#> 30 0.1233221 0.1503309 0.9573253 0.9378745 Available Available     TRUE
#> 31 0.3039797 0.3510364 0.7868792 0.7346526 Available Available    FALSE
#> 32 0.2155780 0.2516931 0.8801121 0.8433961 Available Available     TRUE
#> 33 0.1765331 0.2083035 0.9163012 0.8871691 Available Available     TRUE
#> 34 0.1533264 0.1827862 0.9355352 0.9108049 Available Available     TRUE
#> 35 0.1259127 0.1530728 0.9555941 0.9357346 Available Available     TRUE
#> 36 0.1096655 0.1357995 0.9659495 0.9487183 Available Available     TRUE
#>    MeetsPhi80
#> 1       FALSE
#> 2       FALSE
#> 3       FALSE
#> 4       FALSE
#> 5       FALSE
#> 6       FALSE
#> 7       FALSE
#> 8       FALSE
#> 9       FALSE
#> 10      FALSE
#> 11       TRUE
#> 12       TRUE
#> 13      FALSE
#> 14      FALSE
#> 15      FALSE
#> 16       TRUE
#> 17       TRUE
#> 18       TRUE
#> 19      FALSE
#> 20      FALSE
#> 21       TRUE
#> 22       TRUE
#> 23       TRUE
#> 24       TRUE
#> 25      FALSE
#> 26       TRUE
#> 27       TRUE
#> 28       TRUE
#> 29       TRUE
#> 30       TRUE
#> 31      FALSE
#> 32       TRUE
#> 33       TRUE
#> 34       TRUE
#> 35       TRUE
#> 36       TRUE

# Keep these four criteria in every assessment and sample new raters.
rubric <- mfrm_g_study(ratings, score = "Score", facets = c("Rater", "Criterion"),
  facet_roles = c(Rater = "random", Criterion = "fixed"),
  fixed_weights = list(Criterion = c(Content = .4, Organization = .3,
                                    Language = .2, Accuracy = .1)))
summary(mfrm_d_study(rubric, data.frame(Rater = 1:3)))
#>   Scenario Rater  Kind Score UniverseVariance RelativeErrorVariance
#> 1        1     1 Score Score        0.3373862            0.18649121
#> 2        2     2 Score Score        0.3373862            0.09324560
#> 3        3     3 Score Score        0.3373862            0.06216374
#>   AbsoluteErrorVariance         G       Phi RelativeSEM AbsoluteSEM    Status
#> 1            0.21164931 0.6440175 0.6145071   0.4318463   0.4600536 Available
#> 2            0.10582465 0.7834679 0.7612318   0.3053614   0.3253070 Available
#> 3            0.07054977 0.8444156 0.8270568   0.2493266   0.2656121 Available
#>     GStatus PhiStatus RelativeSEMStatus AbsoluteSEMStatus ComponentPSD
#> 1 Available Available         Available         Available         TRUE
#> 2 Available Available         Available         Available         TRUE
#> 3 Available Available         Available         Available         TRUE
#>   ComponentTreatment TotalRatingsPerPerson
#> 1                raw                     4
#> 2                raw                     8
#> 3                raw                    12
```
