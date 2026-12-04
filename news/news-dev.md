# Version dev

## mfrmr 0.2.3.1

CRAN release: 2026-08-25

mfrmr 0.2.3.1 was a focused CRAN maintenance release. It did not change
the public R API or fitted-model contracts introduced in 0.2.3.

- Corrected the compiled-header configuration used under link-time
  optimization so all C++ translation units use R’s configured
  `Rboolean` definition.
- Removed expired FACETS/Winsteps hyperlinks while retaining the
  substantive model distinctions and bibliographic references.

## mfrmr 0.4.0.9000

Unreleased.

- Jeffreys-penalized JML now raises an R error when the joint
  information is numerically singular. Unlinked rater panels without
  sufficient anchors could previously terminate the R session during
  fitting.
