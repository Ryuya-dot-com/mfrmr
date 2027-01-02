# Contributing to mfrmr

Check [open issues](https://github.com/Ryuya-dot-com/mfrmr/issues) for related
work. A bug report is easiest to reproduce with the package version, the
model and arguments, and a small synthetic rating table with the same design.

Include `packageVersion("mfrmr")`, the R version, the expected result and
what happened. Keep individual scores, identifiers and unredacted reports
out of public issues.

- [Report a suspected vulnerability privately](https://github.com/Ryuya-dot-com/mfrmr/blob/main/SECURITY.md).
- [Report a conduct concern](https://github.com/Ryuya-dot-com/mfrmr/blob/main/CODE_OF_CONDUCT.md).

## Work from a checkout

From the package root, install the package dependencies and the development
tools. Load the checkout in a fresh R session.

```r
install.packages(c("devtools", "pkgload", "testthat"))
pkgload::load_all(".", export_all = FALSE)
getNamespaceInfo(asNamespace("mfrmr"), "path")
```

Use `Rscript scripts/check-publication-boundary.R` to check source boundaries
and version metadata. For changes to the public interface, update the
corresponding help and NEWS entry. Review examples from a clean session using
the same exported functions as package users.

## Build and check

Stage the package source outside the checkout so build tools only copy files
intended for the source package.

```sh
mfrmr_build_dir=$(mktemp -d)
Rscript --vanilla scripts/stage-package.R "$mfrmr_build_dir/mfrmr"
cd "$mfrmr_build_dir"
NOT_CRAN=true R_BUILD_TAR=internal R CMD build mfrmr
R CMD check --as-cran mfrmr_*.tar.gz
```

The submission archive includes both prebuilt vignette outputs and the
`build/vignette.rds` index created by this build command.

For regression tests on a particular feature, use the relevant file in
`tests/testthat/`. Run the package check on the exact tarball you intend to
distribute. Use short help examples with real calculations and run longer
examples explicitly when their model or dependencies change.

## Test suites

`R CMD check` runs live model fits, independent numerical comparisons,
inference guards, viewer checks and reporting tests. On platforms running
this selection, CI also requires the integration files on the same checked
installation. They cover additional refits, end-to-end workflows and output
formats. Both selections use `NOT_CRAN=false`. Report the package check and
the additional run separately when comparing times across releases.

The Ubuntu release cell uses `NOT_CRAN=true` for all package tests, including
the two selections, historical regressions and full Word output.

After installing the current source, run each selection with saved per-test
results and timings:

```sh
Rscript scripts/run-regression.R . cran /tmp/mfrmr-cran-tests
Rscript scripts/run-regression.R . integration /tmp/mfrmr-integration-tests
Rscript scripts/run-regression.R . all /tmp/mfrmr-all-tests
```

After changing test selection or exports, check which functions the
routine suite reaches in a separate session.

```sh
Rscript --vanilla scripts/run-regression.R . inventory /tmp/mfrmr-inventory
```

This writes `calls.csv` and fails if a local export is absent from every
completed case with a passing expectation. Calls through other functions
count. The inventory groups identical workflow aliases and omits re-exports.
Review the numerical checks and S3 methods separately. Use the untraced
`cran` run for timing.

The full suite in a checkout also includes repository-only checks that
are excluded from the source package. State which source and suite you
tested. For the historical test breakdown and example provenance, see
the [0.4.5 contributor notes](https://github.com/Ryuya-dot-com/mfrmr/blob/v0.4.5/CONTRIBUTING.md#test-suites).

## Updating the documentation for a new version

Write the change log in `NEWS.md`. Summarise changes since the last
CRAN release by the decisions they affect. Preserve earlier release
entries. Put instructions and worked examples in `?mfrmr_migration`.
Link both from the README and the site menu.

Update the citation metadata and first NEWS entry with the package
version. Use `## In development for X.Y.Z` in the README and `unreleased`
in the pkgdown development settings until release. Then switch to
`## Highlights in X.Y.Z` and `release`.

Re-run affected examples and check the rendered guides and gallery against
the estimates, intervals, screening labels and figure descriptions. Revisit
support coverage, reporting contacts, conduct and contribution procedures.
Update them when the policy or process changes. Describe features that readers
can use with the documented version.

## Documentation

For a function help page, start with the question, required input and
the first result to inspect. Include a short example that runs on its
own, names the score scale and shows how to read the result. Explain
the assumptions for a comparison and when to withhold it. Use a longer
example for optional computations. Keep shared topics searchable by
all function names. Regenerate only the pages owned by roxygen2.
Several reference pages are maintained directly in `man/`.

The comparison example and two guides reuse the one-stage testlet fit from
the `fit_mfrm_testlet()` example. Both suites compare the saved ratings,
estimates and covariance matrices with a live fit. When the example data or
calibration changes, review any discrepancy before refreshing the file.
From the package root with the current package loaded, run

```r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm_testlet(ratings, "Person", "Rater", c("Rater", "Criterion"), "Score")
stopifnot(fit$readiness$ready, fit$checks$QuadratureStable)
fit$elapsed_sec <- NA_real_
saveRDS(fit, "inst/examples/core-testlet.rds", compress = "xz")
```

The source package includes reference help and four offline vignettes
covering a quick start, applied workflows, generalizability studies, and
rating dependence.
The GitHub Pages site also builds the guides in `vignettes/articles/`.
For a local site preview, run the following from the repository root
with the website dependencies installed. The site build executes examples.

```r
Sys.setenv(NOT_CRAN = "true")
pkgdown::build_site(preview = FALSE)
```

Check the rendered examples, links and figure descriptions. Compare
rankings, units, interval limits and withheld results with the fit.
Repository documents may appear on the site even when excluded from
the R source package.

The [documentation archive](https://github.com/Ryuya-dot-com/mfrmr/tree/v0.3.2/website-archive)
preserves earlier APIs and examples with their version context.

Use standard statistical terminology. In an example or report, name the
ratings, model, estimator, scale and conditions that matter for interpreting
the result. Use a suitable packaged dataset in introductory examples and
explain the meaning of one row. For design or numerical studies, preserve the
source, software versions and inputs needed to reproduce the cited result.
