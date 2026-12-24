# mfrmr roadmap

## In development for 0.4.8

This version is unreleased.

- **Check a paired assessment.** With one individual task and one
  shared activity per fixed pair, `check_mfrm_connectivity(pair_plan = plan)`
  shows which comparisons the schedule supports. Add the ratings to
  inspect missing scores, rater changes and a separation pattern in
  two-rater designs. The check does not estimate group effects.
- **Compare rater severity.** Use `mfrm_contrasts()` with
  `population_alternative` to see how a comparison changes under
  different assumptions about the examinees assigned to each rater.
- **Revisit an earlier analysis.** See `?mfrmr_migration` for changes
  to defaults and `?mfrmr_messages` for steps to take when a result
  is withheld.

## Available in 0.4.5

Version [0.4.5](https://github.com/Ryuya-dot-com/mfrmr/releases/tag/v0.4.5)
supports additive and pair-specific category steps for raters and criteria
in selected MML models. The [worked example](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.html)
shows how to compare these models and inspect threshold uncertainty.

## Open questions

- **Group assessment.** When can individual and shared variation be
  estimated separately? How much does a second conversation help
  distinguish a persistent pair effect from an effect specific to one
  conversation? See
  [Jin and Eckes (2024)](https://doi.org/10.1111/jedm.12375) for the
  group assessment model.
- **Population assumptions.** How much uncertainty remains in rater
  comparisons after adjusting for differences between examinee groups?
- **New raters.** How does uncertainty change when someone outside the
  original panel scores a performance?

These questions describe research interests. No release date is set.

## Reproducing an analysis

Save the package version, rating assignments, score bounds, anchors,
estimator and population settings. Check `packageVersion("mfrmr")` in R
and consult the [release history](https://ryuya-dot-com.github.io/mfrmr/news/index.html)
for changes affecting your results.
