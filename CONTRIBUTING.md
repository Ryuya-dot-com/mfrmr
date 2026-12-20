# Contributing to mfrmr

Check [open issues](https://github.com/Ryuya-dot-com/mfrmr/issues) for
related work. A bug report is easiest to reproduce with the package
version, the model and arguments, and a small synthetic rating table
with the same design.

## Work from a checkout

From the package root, install the package dependencies and the
development tools. Load the checkout in a fresh R session.

``` r

install.packages(c("devtools", "pkgload", "testthat"))
pkgload::load_all(".", export_all = FALSE)
getNamespaceInfo(asNamespace("mfrmr"), "path")
```

Use `Rscript scripts/check-publication-boundary.R` to check source
boundaries and version metadata. For changes to the public interface,
update the corresponding help and NEWS entry. Review examples from a
clean session using the same exported functions as package users.

## Build and check

Stage the package source outside the checkout so build tools only copy
files intended for the source package.

``` sh
mfrmr_build_dir=$(mktemp -d)
Rscript --vanilla scripts/stage-package.R "$mfrmr_build_dir/mfrmr"
cd "$mfrmr_build_dir"
NOT_CRAN=true R_BUILD_TAR=internal R CMD build mfrmr
R CMD check --as-cran mfrmr_*.tar.gz
```

The submission archive includes both prebuilt vignette outputs and the
`build/vignette.rds` index created by this build command.

For regression tests on a particular feature, use the relevant file in
`tests/testthat/`. Run the package check on the exact tarball you intend
to distribute. Use short help examples with real calculations and run
longer examples explicitly when their model or dependencies change.

## Test suites

`tests/testthat.R` selects representative live calculations, S3
contracts, inference guards and reporting tests for CRAN.
`NOT_CRAN=true` runs every package test, including independent numerical
checks, repeated refits and full Word output. The Ubuntu release CI cell
runs the full suite on pull requests and pushes to the branches listed
in the check workflow. Other cells run the CRAN selection.

After installing the current source, run either suite with saved
per-test results and timings:

``` sh
Rscript scripts/run-regression.R . cran /tmp/mfrmr-cran-tests
Rscript scripts/run-regression.R . all /tmp/mfrmr-all-tests
```

After changing test selection or exports, check which functions the
routine suite reaches in a separate session.

``` sh
Rscript --vanilla scripts/run-regression.R . inventory /tmp/mfrmr-inventory
```

This writes `calls.csv` and fails if a local export is absent from every
completed case with a passing expectation. Calls through other functions
count. The inventory groups identical workflow aliases and omits
re-exports. Review the numerical checks and S3 methods separately. Use
the untraced `cran` run for timing.

The CRAN workflow test runs estimation, a method comparison, DFF,
G/D-Study, diagnostics and reporting. The full suite adds all method
comparisons and ten bootstrap replications; these check execution, not
coverage or recovery. Downstream table, interval and information tests
also load the existing calibrations in `inst/examples/`. They test the
current extraction/calculation code and the saved-object contract, not
the optimizer. Live estimator and boundary tests remain separate. The
full suite regenerates the ordinary examples and compares their
coefficients and predictions with the saved files. The input-integrity
case uses the first 24 people in the routine suite. They cover all three
assignment patterns and all 18 rater-by-criterion cells. Full runs use
the original 96 people. The other calibration tests keep their original
data in both suites.

Keep a routine calculation for each public feature. Include independent
numerical comparisons, boundary cases and checks for invalid or withheld
results. A function call alone does not verify a numerical result. Use
`skip_on_cran()` for additional scenarios and `mfrmr_full_regression()`
for extra combinations within an otherwise representative test. Keep the
full run on CI when moving tests between suites.

Both suites check baseline linking and GMFRM probabilities. Routine
checks shift the task origin under automatic integration and the rater
origin under adaptive integration. Full runs cross both origins with
both settings and check every model alias against both slope references.
Both suites check JML person-fit flags against the adjusted statistic.
Full runs also recompute that statistic from category probabilities.

Routine tests construct all four network views and render the assignment
view. The interactive colour check uses the response graph because it
has two components. Full runs render all four views, check both grouping
units and repeat the interactive Wright map notes check through a
workflow.

Classification, planning, simulation, scoring, diagnostic and table
tests share one live MML fit of the unchanged core data per R process.
The same fit provides the ordinary model for the legacy testlet audit.
Origin, metric conversion and linking checks share the default
two-family GMFRM calibration with adaptive integration. Plot and
interval tests also share the unconstrained rater testlet fits for the
core and operational data. Keep changed inputs, constraints, refits and
independent checks separate. Compare elapsed seconds for the whole suite
and for affected cases in fresh sessions, reversing the run order.
Parallel worker timings can overlap.

Both suites check DFF eligibility and repeated-rating safeguards for all
five methods. Routine checks compare the workflow with direct MML
likelihood-ratio and Mantel-Haenszel analyses. They verify shrinkage
with covariance and sandwich estimates, exercise sensitivity plots in
monochrome and trace source rows through Markdown and HTML reports. When
officer is installed, both suites also write and read back a small Word
design report before calibration, verifying the rating count and
calibration status.

With `NOT_CRAN=true`, the same cases cover all five workflow
comparisons, profile intervals for every facet level with and without
shrinkage, three sensitivity palettes and both Word report layouts when
officer is installed. The full suite also checks finite-difference drift
derivatives and fine quadrature refinement. Extraction and display
examples reuse the documented fits in `inst/examples/`; the estimation
and workflow entry points still estimate from supplied data.

## Documentation

The comparison example and two guides reuse the one-stage testlet fit
from the
[`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
example. Both suites compare the saved ratings, estimates and covariance
matrices with a live fit. When the example data or calibration changes,
review any discrepancy before refreshing the file. From the package root
with the current package loaded, run

``` r

ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm_testlet(ratings, "Person", "Rater", c("Rater", "Criterion"), "Score")
stopifnot(fit$readiness$ready, fit$checks$QuadratureStable)
fit$elapsed_sec <- NA_real_
saveRDS(fit, "inst/examples/core-testlet.rds", compress = "xz")
```

The source package includes reference help and three offline vignettes
covering applied workflows, generalizability studies, and rating
dependence. The GitHub Pages site also builds the guides in
`vignettes/articles/`. Run
[`pkgdown::build_site()`](https://pkgdown.r-lib.org/reference/build_site.html)
locally and check the rendered links and examples. The [documentation
archive](https://github.com/Ryuya-dot-com/mfrmr/tree/v0.3.2/website-archive)
preserves earlier APIs and examples with their version context.

Use standard statistical terminology. In an example or report, name the
ratings, model, estimator, scale and conditions that matter for
interpreting the result. Use a suitable packaged dataset in introductory
examples and explain the meaning of one row. For design or numerical
studies, preserve the source, software versions and inputs needed to
reproduce the cited result.
