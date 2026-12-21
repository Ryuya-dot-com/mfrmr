# Generalizability and Decision Studies for Rating Designs

## How G-theory complements MFRM

Many-facet Rasch measurement
([`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md))
and generalizability theory
([`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md),
[`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md))
answer complementary questions on the same rating sheet:

| Perspective | What it estimates | Primary operational use |
|----|----|----|
| **MFRM ([`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md))** | Latent logit locations for **specific** examinees, raters, and criteria, plus `FairM`, `Infit`/`Outfit`, and local bias | Score individual examinees fairly under incomplete panels, audit specific raters, and link sessions |
| **G-Study ([`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md))** | Observed-score **variance components** attributed to persons, raters, criteria, tasks, and their interactions | Diagnose which sources of error dominate raw scores across an exchangeable universe |
| **D-Study ([`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md))** | Projected relative ($`G`$) and absolute ($`\Phi`$) reliability and `SEM` across candidate numbers of raters, criteria, or tasks | Decide how to allocate a fixed scoring budget before operational administration |

Notice that MFRM separation reliability summarizes how well a
**specific** calibrated panel distinguishes levels on the latent logit
scale, whereas $`G`$ and $`\Phi`$ quantify observed-score
generalizability over **random** facets drawn from a universe. The first
half of this guide covers G/D-study variance decomposition, error
budgets, fixed vs. random facets, and nested multivariate designs; the
second half pairs G-study variances with calibrated MFRM precision and
random-testlet block checks.

### Choosing a variance-component estimator (`method`)

| `method` | Supported designs | When to use |
|----|----|----|
| `"urgenova"` *(Henderson Method 1)* | Balanced or unbalanced crossed and nested designs (up to 4 random facets) and weighted composites | **Default for operational rating data**, incomplete assignments, and [`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md) workflows |
| `"anova"` | Balanced complete crossed/nested designs (up to 2 random facets) and full score covariance matrices | Inspecting exact multivariate variance-covariance matrices and balanced normal-model `MLS` intervals |
| `"minque0"` | Complete or unbalanced designs (up to 2 random facets) with multivariate covariance output | Sensitivity checks against ANOVA/Henderson when comparing score covariance components |

## Crossed G-study variance components and D-study allocations

Suppose an assessment program budgets eight ratings per examinee and
wants to compare two raters scoring four rubric criteria against four
raters scoring two criteria. An observed-score G-Study decomposes raw
score variation across persons, raters, criteria, and their
interactions; a D-Study uses those estimated variance components to
project measurement precision across candidate allocations without
fitting a latent-trait Rasch model.

Match the coefficient to the intended score use: $`G`$ evaluates
relative ordering among examinees, whereas $`\Phi`$ evaluates absolute
decisions against a fixed standard on the score scale. Systematic rater
or criterion shifts enter absolute error even when they preserve rank
order. Neither coefficient gives the probability that an individual
pass/fail classification is accurate.

The bundled `example_core` dataset contains 1–4 analytic ratings. Below,
both raters and criteria are treated as random draws from an
exchangeable assessment universe. Deleting substantively required rubric
dimensions changes the measured construct and is not justified by a
D-Study projection alone.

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
#> Generalizability (G-Study) / Decision (D-Study) [Henderson Method 1 (urGENOVA) | N = 768 ratings, 48 persons | 0.0930 s]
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
plot(gt, type = "dstudy", palette = "viridis") +
  ggplot2::theme_classic(base_size = 10) +
  ggplot2::theme(legend.position = "bottom", legend.box = "vertical")
```

![Projected G and Phi increase from one to four raters. For a given
number of raters, both coefficients are higher with four criteria than
with two.](mfrmr-gtheory_files/figure-html/crossed-plans-1.png)

### Reading the variance components: Relative error ($`G`$) vs. absolute error ($`\Phi`$)

Each estimated variance component plays a specific role in the D-study
denominator:

- **Universe score (`Person`)**: True examinee differences we want to
  measure (appears in the numerator of both $`G`$ and $`\Phi`$).
- **Relative and absolute error (`ContainsPerson = TRUE`, excluding
  `Person`)**: Interactions involving persons (`Person:Rater`,
  `Person:Criterion`, and the residual `Person:Rater:Criterion,e`)
  change the rank ordering of examinees and enter **both** $`G`$ and
  $`\Phi`$.
- **Absolute error only (`ContainsPerson = FALSE`)**: Facet main effects
  and facet-by-facet interactions (`Rater`, `Criterion`,
  `Rater:Criterion`) shift everyone’s score level without changing rank
  order under crossed designs; they enter **$`\Phi`$ only**.

Plotting `gt$variance_components$PercentVariance` by error role shows
immediately where measurement error originates—and whether adding raters
or adding criteria gives larger gains:

``` r

vc <- gt$variance_components
vc$Role <- ifelse(
  vc$Component == "Person", "Universe score (Person)",
  ifelse(vc$ContainsPerson, "Relative & absolute (G, Phi)", "Absolute only (Phi)")
)
vc$Role <- factor(
  vc$Role,
  levels = c(
    "Universe score (Person)",
    "Relative & absolute (G, Phi)",
    "Absolute only (Phi)"
  )
)
vc$Component <- factor(vc$Component, levels = rev(vc$Component))

ggplot2::ggplot(vc, ggplot2::aes(x = PercentVariance, y = Component, fill = Role)) +
  ggplot2::geom_col(width = 0.65) +
  ggplot2::scale_fill_viridis_d(option = "D", end = 0.80) +
  ggplot2::guides(fill = ggplot2::guide_legend(nrow = 2, byrow = TRUE)) +
  ggplot2::labs(
    x = "Share of observed score variance (%)",
    y = "Variance component",
    fill = NULL
  ) +
  ggplot2::theme_classic(base_size = 11) +
  ggplot2::theme(legend.position = "bottom")
```

![Horizontal bar chart of percent observed score variance for
example_core grouped into universe score (Person), relative and absolute
error (Person interactions and residual), and absolute-only error (Rater
and Criterion main effects). Residual and Person dominate, followed by
Rater, Criterion, and
Person-by-Rater.](mfrmr-gtheory_files/figure-html/gstudy-variance-breakdown-1.png)

Because `Rater` (2.8%) and `Person:Rater` (2.0%) are larger than
`Criterion` (2.4%) and `Person:Criterion` (0.4%), reallocating a fixed
8-rating budget toward more raters reduces rater-linked error
faster—though the largest single source remains the three-way residual
(58.0%), which shrinks with total ratings per examinee regardless of
split.

## Equal-workload comparisons and Satterthwaite interval guards

Compare equal-budget rows by reading the relevant dependability
coefficient alongside its standard error of measurement (`AbsSEM`,
reported in original rubric units, whereas $`G`$ and $`\Phi`$ are
dimensionless variance ratios). Projections assume the same universe and
scoring conditions as the source G-Study; staffing constraints, rubric
coverage, and operational feasibility remain separate requirements.

On `example_core`, four raters with two criteria yield $`\Phi = 0.777`$,
compared with 0.768 for two raters with four criteria. Both point
projections lie below `0.80` (an illustrative planning benchmark rather
than a universal cutoff), and the gap between them is too small to
establish superiority from point estimates alone.

Inspect `gt$variance_components` and `confint(gt)` before acting on
small projected differences. Negative raw Henderson estimates remain
visible in `RawEstimate` and are truncated to zero in default
projections. Component intervals use a Gaussian plug-in covariance with
Satterthwaite or delta approximations and do not guarantee exact
finite-sample coverage. Here `Person:Criterion` is much smaller than its
standard error, yielding Satterthwaite degrees of freedom below `1`;
`confint(gt)` withholds the interval with status
`unstable_satterthwaite_df` rather than printing an unstable upper
bound. An `NA` endpoint marks an unavailable interval, not zero
uncertainty. See
[`?mfrm_g_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
and
[`?mfrm_d_study`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)
for full estimator and output definitions.

## Which parts of the assessment will change?

Suppose the rubric always requires the same four criteria. Each new
rater scores all four. Specify the weights before comparing plans. The
following illustration gives more weight to content than to accuracy.

``` r

rubric <- mfrm_g_study(
  ratings, score = "Score", facets = c("Rater", "Criterion"),
  facet_roles = c(Rater = "random", Criterion = "fixed"),
  fixed_weights = list(Criterion = c(Content = .4, Organization = .3,
                                     Language = .2, Accuracy = .1))
)
rubric$design$fixed_weights
#> $Criterion
#>     Accuracy      Content     Language Organization 
#>          0.1          0.4          0.2          0.3
future <- summary(mfrm_d_study(rubric, data.frame(Rater = 1:4)))
future[, c("Rater", "TotalRatingsPerPerson", "G", "Phi", "AbsoluteSEM")]
#>   Rater TotalRatingsPerPerson         G       Phi AbsoluteSEM
#> 1     1                     4 0.6440175 0.6145071   0.4600536
#> 2     2                     8 0.7834679 0.7612318   0.3253070
#> 3     3                    12 0.8444156 0.8270568   0.2656121
#> 4     4                    16 0.8785893 0.8644311   0.2300268
```

With two raters the plan needs eight marks per person. One possible
report is “We used all four rubric criteria with fixed weights of 40%
for content, 30% for organization, 20% for language and 10% for
accuracy. For two raters drawn from the same pool, the projected
relative coefficient was 0.783 and absolute dependability was 0.761.”
The score in each person-by-rater cell is the weighted average of four
marks. This retains the contribution of covariances between marks. Use
separate score columns to inspect those covariances directly.

### Same ratings, different generalizations

In this synthetic example 40 people completed six tasks and all eight
raters scored every performance. We average two subscores equally. For
each comparison we keep the number of rating rows at 48 per person.

``` r

crossed <- load_mfrmr_data("example_gtheory_crossed")
crossed$Score <- (crossed$Content + crossed$Organization) / 2
project <- function(rater, task) {
  g <- mfrm_g_study(crossed, score = "Score", facets = c("Rater", "Task"),
                    facet_roles = c(Rater = rater, Task = task))
  d <- summary(mfrm_d_study(g))
  data.frame(Rater = rater, Task = task, G = d$G, Phi = d$Phi)
}
universes <- rbind(project("random", "random"), project("random", "fixed"),
                          project("fixed", "random"))
knitr::kable(universes, digits = 3)
```

| Rater  | Task   |     G |   Phi |
|:-------|:-------|------:|------:|
| random | random | 0.763 | 0.578 |
| random | fixed  | 0.880 | 0.773 |
| fixed  | random | 0.865 | 0.720 |

Keeping the six tasks fixes the task mix. A person’s consistent
performance on that mix can contribute to universe score variance.
Keeping the eight raters instead conditions the results on that panel.
Choose the row that matches future use. Choosing the largest coefficient
after seeing the results would change the question.

Mixed roles require one complete row for every combination. Gaps,
duplicate cells and nesting need a different analysis. With all facets
fixed and no repeat ratings, this design cannot separate repeat error
from the person differences of interest. The role settings apply only to
the observed-score study. A workflow accepts them as `g_facet_roles` and
`g_fixed_weights` and leaves the measurement fit unchanged.

## Which variation is shared?

A Wright map locates people and facets. To see how precisely the
locations are estimated alongside variation in scores, start with the
same 768 ratings. Here all four criteria have equal weight. Each person
and rater combination contributes one mean to the G-study. The response
model uses all four ratings.

``` r

facets <- c("Rater", "Criterion")
wf <- mfrm_workflow(ratings, "Person", facets, "Score") |>
  step_mfrm_measure(method = "MML") |>
  step_mfrm_gtheory(g_facet_roles = c(Rater = "random", Criterion = "fixed"))
p <- plot(wf, type = "facet_precision", facet = "Rater", draw = FALSE)
p
```

![Observed score variance components and four rater severity estimates
with separate uncertainty
intervals.](mfrmr-gtheory_files/figure-html/facet-precision-1.png)

``` r

p$data[c("Term", "Estimate", "SE", "Lower", "Upper", "Status")]
#>                          Term    Estimate         SE        Lower       Upper
#> Person                 Person  0.34225861 0.07920398  0.227871236  0.57132088
#> Rater                   Rater  0.02634179 0.02429889  0.007647643  0.65102739
#> Person:Rater,e Person:Rater,e  0.16387088 0.01951674  0.131458514  0.21001484
#> 1                 Rater / R01 -0.18292095 0.08200060 -0.343639176 -0.02220272
#> 2                 Rater / R02 -0.30735561 0.08308526 -0.470199732 -0.14451149
#> 3                 Rater / R03  0.17863661 0.08192437  0.018067798  0.33920542
#> 4                 Rater / R04  0.31163995 0.08305055  0.148863864  0.47441603
#>                                   Status
#> Person         approximate_satterthwaite
#> Rater          approximate_satterthwaite
#> Person:Rater,e approximate_satterthwaite
#> 1                              Estimated
#> 2                              Estimated
#> 3                              Estimated
#> 4                              Estimated
```

The four rater locations each draw on 192 ratings. The rater variance
describes a population of raters sampled here through only four members.
Its uncertainty can be large even when individual locations have small
SEs. The workflow uses Henderson Method 1 and the approximate intervals
from `confint(wf$gtheory)`. The observed-score components are in squared
score units. Fixing the rubric defines a composite, leaving the location
estimates free. Omit `facet` to inspect the criteria as well.

Now suppose one impression of an essay shifts the scores on all four
criteria assigned by a particular rater. The model estimates a random
effect for each person-by-rater block. Each person has four such blocks.
Rater severity is still estimated as a common location across persons.
For this plot, load the fit from the
[`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
help example on the same `example_core` ratings.

``` r

blocks <- readRDS(system.file("examples", "core-testlet.rds",
                             package = "mfrmr", mustWork = TRUE))
plot(blocks, type = "facet_precision", facet = "Rater")
```

![Between-person variance and within-person rater block variance in
squared logits alongside the four rater
locations.](mfrmr-gtheory_files/figure-html/block-precision-1.png)

``` r

confint(blocks, "variance")[, c("Component", "Estimate", "Lower", "Upper")]
#>               Component     Estimate      Lower     Upper
#> 1        PopulationMean -0.003198402 -0.2995256 0.2931288
#> 2        PersonVariance  0.964916127  0.4754891 1.4543432
#> 3 TestletVariance:Rater  0.040015447  0.0000000 0.1620783
```

The block variance is 0.040 squared logits. Its approximate interval
reaches zero. A crossed random rater effect would link the same rater’s
ratings of different people. Here a new block begins for each person.
Even the G-study person-by-rater component includes other residual
variation. The components have different units and cannot be substituted
for one another or added together.

For several essays per person, `testlet = c("Task", "Rater")` represents
a shared shift within a person’s task and a second shift for each rater
within that task. Check the actual replication and block structure
first. See
[`vignette("mfrmr-rating-dependence")`](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.md)
for a comparison of contrasts and individual decisions under partial
double scoring.

## Which ratings share a testlet?

On the agreement example, six people each respond to two tasks. Three
raters are available. One of the 36 possible cells has no row and one
stored row has a missing score. Keep the same facets in all three
checks.

``` r

agreement <- load_mfrmr_data("example_agreement")
check_blocks <- function(stages) {
  check_mfrm_testlet_design(agreement, testlet = stages,
                            facets = c("Task", "Rater"))
}
by_task <- check_blocks("Task")
by_rater <- check_blocks("Rater")
nested <- check_blocks(c("Task", "Rater"))
rbind(by_task$stages, by_rater$stages)
#>   Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#> 1     1  Task       6            6     12             12          32
#> 2     1 Rater       6            6     18             16          16
#>   DeepestPairs Replicated AtMinimum
#> 1           32       TRUE     FALSE
#> 2           16       TRUE     FALSE
nested$stages
#>   Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#> 1     1  Task       6            6     12             12          32
#> 2     2 Rater      12           12     34              0           0
#>   DeepestPairs Replicated AtMinimum
#> 1           32       TRUE     FALSE
#> 2            0      FALSE     FALSE
nested$problems
#> [1] "2-stage testlet estimation requires multiple 'Rater' sub-blocks within at least 2 'Task' blocks and at least 2 sub-blocks with repeated ratings (observed 12 split blocks and 0 repeated sub-blocks)."
head(cbind(nested$rows, agreement[nested$rows$InputRow, c("Task", "Rater")]))
#>   InputRow Person Block SubBlock Task Rater
#> 1        1    P01     1        1   T1    R1
#> 2        2    P01     2        4   T2    R1
#> 3        3    P02     3        7   T1    R1
#> 4        4    P02     4       10   T2    R1
#> 5        5    P03     5       12   T1    R1
#> 6        6    P03     6       15   T2    R1
```

The 34 retained ratings produce **32 pairs** sharing the same person’s
task across raters. Grouping by rater instead gives **16 pairs** sharing
a person and rater across tasks. For example, R1 scores both tasks for
P01. Those two ratings share a random shift under `"Rater"` and separate
shifts under `"Task"`. Neither grouping links R1’s shifts across people.

The nested design has 12 outer blocks and 34 inner blocks. Every inner
block contains just one rating. Its replication check fails even though
the two single-stage designs both pass. A rubric with multiple criteria
per person, task and rater could provide the missing within-block
repeats. Splitting or copying a score would not create new information.

`WithinPairs` counts pairs in each block, so nested pairs enter both
levels. Use `DeepestPairs` when counting each pair just once. Pairs can
share ratings and are not independent observations. Passing the check
does not demonstrate that a variance is estimable. Examine the
assignment, category support, model fit and uncertainty before
interpreting a component.

For the four-criterion model above, the stored grouping is available
without refitting. The 192 person-by-rater blocks each contain six
pairs.

``` r

summary(blocks)$block_design
#>   Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#> 1     1 Rater      48           48    192            192        1152
#>   DeepestPairs Replicated AtMinimum
#> 1         1152       TRUE     FALSE
```

## When is a variance interval available?

For illustration, keep only the first criterion from each of the 192
blocks and restore a second criterion in two blocks. The grouping still
passes the replication check. Only those two blocks contribute a pair.

``` r

key <- interaction(ratings$Person, ratings$Rater, drop = TRUE)
first <- !duplicated(key)
others <- which(!first)
second <- others[!duplicated(key[others])][1:2]
sparse <- ratings[sort(c(which(first), second)), ]
check <- check_mfrm_testlet_design(sparse, testlet = "Rater", facets = facets)
print(check)
#> Within-person design: 194 ratings, 48 persons, 0 rows omitted.
#>  Stage Block Parents SplitParents Blocks RepeatedBlocks WithinPairs
#>      1 Rater      48           48    192              2           2
#>  DeepestPairs Replicated AtMinimum
#>             2       TRUE      TRUE
#> Stage 1 (Rater) meets the minimum with two blocks with multiple ratings. Check variance precision.
```

`AtMinimum` flags an observed count at the current minimum. It does not
set a new threshold for estimation. On the original complete data,
inspect the fit and component separately.

``` r

result <- summary(blocks)
result$overview[c("Converged", "InferenceReady")]
#>   Converged InferenceReady
#> 1      TRUE           TRUE
result$readiness$reason_codes
#> NULL
result$variance_intervals[c("Component", "Estimate", "Lower", "Upper", "Status")]
#>               Component   Estimate     Lower     Upper    Status
#> 2        PersonVariance 0.96491613 0.4754891 1.4543432 Estimated
#> 3 TestletVariance:Rater 0.04001545 0.0000000 0.1620783 Estimated
```

The block estimate is positive even though its interval includes zero.
An estimated variance exactly at zero has no Wald interval. A variance
set by design and a variance at the optimizer’s upper limit each have
their own status.

## Nested rater panels and weighted multivariate composites

When each task is scored by its own dedicated rater pool, `Rater` is
nested within `Task` (`nesting = c(Rater = "Task")`). Treating nested
panels as crossed misstates the error structure. When an assessment
reports a weighted composite across multiple analytic dimensions—such as
`60% Content` and `40% Organization`—cross-dimension covariances within
each variance component enter the composite error because both subscores
come from the same rating event. Declare the composite weights from the
scoring specification before examining reliability:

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
#> Generalizability (G-Study) / Decision (D-Study) [Henderson Method 1 (urGENOVA) | N = 540 ratings, 30 persons | 0.0370 s]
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

Explicit composite weights preserve their scale: `c(1, 1)` defines a
sum, whereas `c(0.5, 0.5)` defines an average. Multiplying all weights
by `2` doubles `SEM` and quadruples variance components while leaving
`G` and `Phi` invariant. Omitting `weights` defaults to an equal-weight
mean.

The composite table evaluates precision for the weighted total, whereas
`gt_nested$univariate` evaluates each subscore separately. High
composite dependability does not imply that individual subscores are
precise enough for standalone reporting. When sampling covariance
matrices are singular or non-positive-definite,
[`confint()`](https://rdrr.io/r/stats/confint.html) records the reason
in its status column and withholds affected limits.
