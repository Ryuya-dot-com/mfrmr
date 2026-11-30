# Compute Parametric Person-Fit Statistics (lz and Outfit/Infit Screening)

Computes the standardized log-likelihood person-fit index \\l_z\\
(Drasgow, Levine, & Williams, 1985) alongside person-level `InfitMnSq`
and `OutfitMnSq` from a fitted Many-Facet model or diagnostic bundle to
screen aberrant examinee rating patterns.

## Usage

``` r
compute_person_fit_indices(
  diagnostics, fit = NULL)
```

## Arguments

- diagnostics :

  Either a fitted model object from
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  or a diagnostic bundle from
  [`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md).

- fit :

  Optional matching
  [`fit_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  object when `diagnostics` is a legacy diagnostic bundle.

## Value

A data frame of class `mfrm_person_fit_indices` for either engine.
`TotalN`, `N` and `UnavailableN` count retained, usable and unavailable
response terms. `LogLik`, `lz`, `lz_star` and `lz_star_status` describe
the statistics and correction eligibility. `ReportIndex`, `ReportValue`
and `ReportFlag` use the corrected index when available, otherwise
uncorrected \\l_z\\. `ReportCaveat` records the interpretation limits.
Infit and Outfit are separate descriptive indices. Compatibility aliases
`ObsCount`, `L0` and `Flagged` refer to `N`, `LogLik` and `ReportFlag`;
`x$table` returns the same table as a plain data frame. Use `summary(x)`
for an overview.

## Details

For each retained response, category probabilities give the
log-probability mean and variance. If any response term for a person is
unavailable, the person statistic is withheld rather than computed on a
selected subset.

For converged, unpenalized JML person estimates with unit weights, the
conditional ability correction projects centered log likelihood off the
person likelihood score. With total log-likelihood variance \\V\\, score
information \\I\\, log-likelihood/score covariance \\C\\, centered log
likelihood \\L-E(L)\\ and observed score derivative \\U\\, the reported
correction is \$\$l_z^\* = \frac{L-E(L)-(C/I)U}{\sqrt{V-C^2/I}}.\$\$
These moments sum over the person's observed rating design and condition
on the fitted non-person calibration. They do not include calibration
uncertainty. The correction is not supplied for EAP, WLE, penalized or
adjusted person scores, non-unit weights, nonconvergence, or
insufficient information. Their status remains explicit.

The two-sided normal-reference cutoffs \\1.96\\ and \\2.58\\ are
screening references, not calibrated individual or familywise error
rates. Under MML, plugging an EAP estimate into plain lz also changes
its null distribution. Interpret the reported percentages as labels for
normal-reference thresholds. Short, sparse or dependent rating patterns
need design-specific validation. The plot uses the same reported index
and flags; Outfit above 1.50 is shown separately. Neither flag alone
establishes aberrant behavior.

## References

Snijders, T. A. B. (2001). Asymptotic null distribution of person fit
statistics with estimated person parameter. Psychometrika, 66, 331–342.
[doi:10.1007/BF02294437](https://doi.org/10.1007/BF02294437) .

Sinharay, S. (2016). Asymptotically correct standardization of
person-fit statistics beyond dichotomous items. Psychometrika, 81,
992–1013.
[doi:10.1007/s11336-015-9465-x](https://doi.org/10.1007/s11336-015-9465-x)
.

## See also

[`diagnose_mfrm`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md),
[`plot.mfrm_fit`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)

## Examples

``` r
ratings <- load_mfrmr_data("example_core")
fit <- fit_mfrm(ratings, person = "Person", facets = c("Rater", "Criterion"), score = "Score")

pfit <- compute_person_fit_indices(fit)
summary(pfit)
#> Person-Fit Summary
#> 
#> Overview
#>  Persons Available Unavailable Flagged Flag rate
#>       48        48           0       0         0
#> Ability-corrected lz*: 0; uncorrected lz: 48.
#> Person identifiers are omitted; use include_person = TRUE to display the review rows.
#> 
#> Interpretation
#>  - lz is an uncorrected, unweighted response-pattern screen. The implemented
#>    correction does not apply to MML/EAP person scores.
#>  - The reported index uses lz* when its conditional ability correction is
#>    available; otherwise it uses uncorrected lz where possible.
#>  - The two-sided normal cutoffs are screening references; neither individual
#>    nor multiple-person false-positive rates are calibrated for these fitted
#>    scores.
#>  - Person-fit flags are screening evidence. Review response-level evidence
#>    before making substantive claims about a person.
plot(fit, type = "person_fit")
```
