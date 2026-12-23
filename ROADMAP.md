# mfrmr roadmap

## In development for 0.4.7

This version is unreleased. Changes since 0.4.5 include tools to compare
rater contrasts under different MML population assumptions, report unresolved screening
decisions and explain changes when refitting an earlier study. See
the migration and message guides in the development checkout. Diagnostic
reports may contain identifiers even when individual cards are omitted.

## Available in 0.4.5

Version [0.4.5](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.5)
supports additive and pair-specific category steps for raters and criteria
in selected MML models. The [worked example](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.html)
shows how to compare these models and inspect the uncertainty of category
thresholds.

For other features, see the [guide index](https://ryuya-dot-com.github.io/mfrmr/articles/index.html)
and [release history](https://ryuya-dot-com.github.io/mfrmr/news/index.html).
Check the version installed in R with `packageVersion("mfrmr")`.

## Questions under study

- **Group assessment.** The first MFRM-GA calculation follows
  [Jin and Eckes (2024)](https://doi.org/10.1111/jedm.12375). Each person
  completes an individual task and a group activity with fixed membership.
  We have checked the joint likelihood and the uncertainty of the combined
  score at known parameter values. In a paired speaking test, can the
  assignment of raters distinguish a contribution shared by the pair
  from differences in rater severity? There is no public fitting
  function for this model yet. Such a function will require checks
  of identifiability, recovery and interval coverage, including small groups
  and zero group variance. Changing group membership remains a separate
  research question.
- **Population assumptions.** How sensitive are rater comparisons to
  differences between the examinees assigned to each rater? The existing
  `population_formula` argument supports latent regression. We are
  evaluating uncertainty in adjusted group comparisons.
- **Shared sources of variation.** How does uncertainty change when a new
  rater scores a performance? We are investigating effects shared across
  examinees alongside dependence within a performance.

Before recommending a new analysis, we need to identify the designs that
support it, check estimates against independent calculations and evaluate
interval coverage in finite samples. These questions do not imply a release
date or a commitment to a particular interface.

## Reproducing an analysis

Keep the package version, rating design, scoring bounds, anchors, estimator
and population settings with your analysis. Our goals for 0.5.0 include
stable interfaces and examples for reproducing earlier analyses when
defaults change. The [previous roadmap](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.4.5/ROADMAP.md)
preserves the longer development history.
