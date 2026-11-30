# Generalizability (G-Study) and Decision (D-Study) Planning

## 1. Crossed Observed-Score Generalizability and Decision Studies

Suppose an assessment team can afford eight ratings per person. Would
two raters using four criteria or four raters using two criteria give
more precise scores? A G-Study estimates how observed-score variation is
distributed across persons, raters, criteria and their interactions. A
D-Study uses those estimated components to project precision under
candidate rating plans; no latent-trait MFRM fit is required.

First decide what the score is for. Use $`G`$ for relative decisions,
such as ranking persons, and $`\Phi`$ for absolute decisions against a
fixed standard. Systematic rater or criterion differences enter absolute
error even when they do not change relative ordering. Neither
coefficient is a probability that an individual pass/fail decision is
correct.

The bundled `example_core` contains 1-to-4 ratings. For this
illustration we treat both raters and criteria as random samples from
the intended assessment universe. This assumption matters: deleting
fixed, substantively required rubric criteria changes what is assessed
and is not justified by this D-Study.

``` r

library(mfrmr)

ratings <- load_mfrmr_data("example_core")

gt <- mfrm_g_study(
  ratings,
  scores = "Score",
  person = "Person",
  facets = c("Rater", "Criterion"),
  method = "urgenova",
  d_study_grid = expand.grid(Rater = c(1, 2, 3, 4), Criterion = c(2, 3, 4))
)
print(gt)
#> Generalizability (G-Study) / Decision (D-Study) [Henderson Method 1 (urGENOVA) | N = 768 ratings, 48 persons | 1.9660 s]
#> 
#> Variance Components:
#>                 Component Estimate     SE RawEstimate PercentVariance
#>                    Person   0.3412 0.0794      0.3412           34.37
#>                     Rater   0.0279 0.0256      0.0279            2.81
#>                 Criterion   0.0234 0.0217      0.0234            2.36
#>              Person:Rater   0.0198 0.0219      0.0198            2.00
#>          Person:Criterion   0.0044 0.0203      0.0044            0.44
#>           Rater:Criterion   0.0000 0.0057     -0.0062            0.00
#>  Person:Rater:Criterion,e   0.5761 0.0396      0.5761           58.03
#> 
#> Observed Harmonic Design: G = 0.8903 (RelSEM = 0.2051), Phi = 0.8614 (AbsSEM = 0.2343)
#>   G: Available | Phi: Available
confint(gt)
#>                                 2.5%       97.5%
#> Person                   0.226713365 0.571234407
#> Rater                    0.008131560 0.671859233
#> Criterion                0.006776605 0.592307944
#> Person:Rater             0.004941776 1.556746806
#> Person:Criterion                  NA          NA
#> Rater:Criterion          0.000000000 0.004994485
#> Person:Rater:Criterion,e 0.505701336 0.662353429
#> G                        0.818879047 0.935715641
#> Phi                      0.770718275 0.919965753
#> attr(,"status")
#>                       Person                        Rater 
#>  "approximate_satterthwaite"  "approximate_satterthwaite" 
#>                    Criterion                 Person:Rater 
#>  "approximate_satterthwaite"  "approximate_satterthwaite" 
#>             Person:Criterion              Rater:Criterion 
#>  "unstable_satterthwaite_df" "approximate_truncated_wald" 
#>     Person:Rater:Criterion,e                            G 
#>  "approximate_satterthwaite"    "approximate_logit_delta" 
#>                          Phi 
#>    "approximate_logit_delta"
plans <- mfrm_d_study(gt)
plans
#>    Rater Criterion TotalRatingsPerPerson UniverseVar RelErrorVar AbsErrorVar
#> 1      1         2                     2   0.3411705  0.31006975  0.34967710
#> 2      2         2                     4   0.3411705  0.15612302  0.18178299
#> 3      3         2                     6   0.3411705  0.10480745  0.12581829
#> 4      4         2                     8   0.3411705  0.07914966  0.09783594
#> 5      1         3                     3   0.3411705  0.21332927  0.24903242
#> 6      2         3                     6   0.3411705  0.10739007  0.12914584
#> 7      3         3                     9   0.3411705  0.07207700  0.08918364
#> 8      4         3                    12   0.3411705  0.05442047  0.06920255
#> 9      1         4                     4   0.3411705  0.16495903  0.19871008
#> 10     2         4                     8   0.3411705  0.08302359  0.10282726
#> 11     3         4                    12   0.3411705  0.05571177  0.07086632
#> 12     4         4                    16   0.3411705  0.04205587  0.05488585
#>       RelSEM    AbsSEM         G       Phi   GStatus PhiStatus MeetsG80
#> 1  0.5568391 0.5913350 0.5238781 0.4938433 Available Available    FALSE
#> 2  0.3951241 0.4263602 0.6860546 0.6523916 Available Available    FALSE
#> 3  0.3237398 0.3547087 0.7649941 0.7305753 Available Available    FALSE
#> 4  0.2813355 0.3127874 0.8116920 0.7771423 Available Available     TRUE
#> 5  0.4618758 0.4990315 0.6152762 0.5780562 Available Available    FALSE
#> 6  0.3277042 0.3593687 0.7605896 0.7254064 Available Available    FALSE
#> 7  0.2684716 0.2986363 0.8255839 0.7927668 Available Available     TRUE
#> 8  0.2332819 0.2630638 0.8624325 0.8313667 Available Available     TRUE
#> 9  0.4061515 0.4457691 0.6740774 0.6319370 Available Available    FALSE
#> 10 0.2881381 0.3206669 0.8042792 0.7684059 Available Available     TRUE
#> 11 0.2360334 0.2662073 0.8596264 0.8280097 Available Available     TRUE
#> 12 0.2050753 0.2342773 0.8902584 0.8614191 Available Available     TRUE
#>    MeetsPhi80
#> 1       FALSE
#> 2       FALSE
#> 3       FALSE
#> 4       FALSE
#> 5       FALSE
#> 6       FALSE
#> 7       FALSE
#> 8        TRUE
#> 9       FALSE
#> 10      FALSE
#> 11       TRUE
#> 12       TRUE
equal_budget <- plans[plans$TotalRatingsPerPerson == 8, ]
equal_budget[, c("Rater", "Criterion", "TotalRatingsPerPerson", "G", "Phi", "AbsSEM")]
#>    Rater Criterion TotalRatingsPerPerson         G       Phi    AbsSEM
#> 4      4         2                     8 0.8116920 0.7771423 0.3127874
#> 10     2         4                     8 0.8042792 0.7684059 0.3206669
plot(gt, type = "dstudy", palette = "okabe_ito")
```

![](mfrmr-gtheory_files/figure-html/unnamed-chunk-2-1.png)

Read the equal-budget rows together: the larger relevant coefficient and
the smaller corresponding SEM indicate greater projected precision.
`AbsSEM` is on the original score scale, whereas $`G`$ and $`\Phi`$ are
variance ratios. These rows answer the allocation question only under
the same universe and scoring conditions as the G-Study. Costs, content
coverage and feasible assignments can still rule out the statistically
more precise plan.

For these data, four raters with two criteria give $`\Phi =
0.777`$, compared with 0.768 for two raters with four criteria. Thus the
former has a slightly higher point projection for absolute decisions.
Both are below 0.80, an illustrative planning target rather than a
universal acceptability threshold. The difference is too small to
establish a preferred design from these point estimates alone.

Inspect `gt$variance_components` and `confint(gt)` before relying on
small differences. Negative raw component estimates remain visible in
`RawEstimate` and are truncated to zero in the default projections. The
reported intervals use a Gaussian plug-in covariance and Satterthwaite
or delta approximations; they do not provide exact small-sample
coverage. In this example, `Person:Criterion` has an estimate much
smaller than its SE. Its Satterthwaite degrees of freedom are below 1,
so the approximate interval is withheld with status
`unstable_satterthwaite_df`. This reporting guard avoids presenting an
extremely large, unstable upper bound as informative uncertainty. It
does not establish coverage for the remaining components. An unavailable
interval is `NA`, not zero uncertainty.
[`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)
reports point projections, so this table alone does not establish that
one plan is reliably superior. See
[`?mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
for assumptions and
[`?mfrm_d_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)
for the output definitions.

## 2. Nested Designs and Multivariate Composite Weights

The next example answers a different question: how dependable is a
prespecified 60% Content / 40% Organization composite when each task has
its own rater panel? Declaring `Rater` nested within `Task` represents
that assignment; treating the panels as crossed would describe a
different design. The component covariances matter because the two
subscores come from the same ratings. Specify the weights from the
assessment purpose before inspecting reliability:

``` r

nested_ratings <- load_mfrmr_data("example_gtheory_nested")
head(nested_ratings, 4)
#>   Person Task Rater Organization    Content
#> 1      1    1    R1    -1.794591 -2.7166217
#> 2      2    1    R1     1.728080  1.5039467
#> 3      3    1    R1     1.224649  1.2985221
#> 4      4    1    R1     1.166801 -0.1208148

gt_nested <- mfrm_g_study(
  nested_ratings,
  scores = c("Content", "Organization"),
  weights = c(0.6, 0.4),
  person = "Person",
  facets = c("Rater", "Task"),
  nesting = c(Rater = "Task"),
  method = "urgenova"
)
print(gt_nested)
#> Generalizability (G-Study) / Decision (D-Study) [Henderson Method 1 (urGENOVA) | N = 540 ratings, 30 persons | 0.3140 s]
#>   Nesting: Rater : Task 
#>   Composite Scores: Content (w=0.60), Organization (w=0.40) 
#> 
#> Variance Components:
#>            Component Estimate     SE RawEstimate PercentVariance
#>               Person   0.6696 0.2168      0.6696           19.61
#>                 Task   0.0000 0.3648     -0.2172            0.00
#>          Person:Task   0.6972 0.1092      0.6972           20.42
#>           Rater:Task   1.3821 0.5733      1.3821           40.49
#>  Person:Rater:Task,e   0.6650 0.0504      0.6650           19.48
#> 
#> Observed Harmonic Design: G = 0.8139 (RelSEM = 0.3913), Phi = 0.7444 (AbsSEM = 0.4795)
#>   G: Available | Phi: Available
gt_nested$univariate
#>          Score Weight UniverseVar RelErrorVar AbsErrorVar    RelSEM    AbsSEM
#> 1      Content    0.6    0.953477   0.2127335   0.3434164 0.4612304 0.5860174
#> 2 Organization    0.4    1.373501   0.2431418   0.3252080 0.4930941 0.5702701
#>           G       Phi   GStatus PhiStatus
#> 1 0.8175857 0.7352008 Available Available
#> 2 0.8496008 0.8085558 Available Available
confint(gt_nested, component = "coefficients")
#>          2.5%     97.5%
#> G   0.6862131 0.8973453
#> Phi 0.5867331 0.8565942
#> attr(,"status")
#>                         G                       Phi 
#> "approximate_logit_delta" "approximate_logit_delta"
```

Explicit composite weights retain their scale: `c(1, 1)` defines a sum
and `c(.5, .5)` an average. Multiplying all weights by two doubles SEM
and quadruples variance components without changing G or Phi. Omitted
weights define an equal-weight average.

The composite summary answers the question for the stated weights, while
`gt_nested$univariate` describes the separate subscores. A dependable
composite does not establish that either subscore supports individual
reporting. When planning further ratings with
`mfrm_d_study(gt_nested, design_grid = ...)`, a `Rater` count is per
task, not the total number across tasks. The nested design, score
definitions and intended populations must remain appropriate for the
proposed assessment.
