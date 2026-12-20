# Package index

## Start an assessment and report results

Begin here for one-stop calibration, FACETS term lookup, tidy
extractors, plots, and publication reports.

- [`mfrm_analysis()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  [`tidymfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_analysis.md)
  : One-Stop End-to-End Many-Facet Measurement, Generalizability, and
  Audit
- [`mfrm_workflow()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_workflow.md)
  : Initialize a Pipeable Many-Facet Assessment Workflow
- [`mfrmr_output_guide()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_output_guide.md)
  : Look up FACETS report terms in mfrmr
- [`step_mfrm_measure()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_measure.md)
  : Step 1: Estimate Many-Facet Rasch or Generalized Partial Credit
  Model
- [`mfrm_calibration_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  [`score_mfrm_bundle()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  [`predict(`*`<mfrm_calibration_bundle>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_calibration_bundle.md)
  : Freeze a calibration and score a new cohort
- [`mfrm_step_thresholds()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
  [`print(`*`<mfrm_step_thresholds>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_step_thresholds.md)
  : Adjacent-category crossings for two-facet step models
- [`step_mfrm_gtheory()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_gtheory.md)
  : Step 2: Run Generalizability (G-Study) and Decision (D-Study)
  Planning
- [`step_mfrm_diagnose()`](https://ryuya-dot-com.github.io/mfrmr/reference/step_mfrm_diagnose.md)
  : Step 3: Diagnose Raters, Fair(M), Real SE, Bias (RajuSA-Welch), and
  DFF
- [`tidy()`](https://ryuya-dot-com.github.io/mfrmr/reference/tidy.md) :
  Tidy a Many-Facet Model or Workflow Object
- [`glance()`](https://ryuya-dot-com.github.io/mfrmr/reference/glance.md)
  : Glance at a Single-Row Summary of a Many-Facet Workflow or Fit
- [`augment()`](https://ryuya-dot-com.github.io/mfrmr/reference/augment.md)
  : Augment Observation Rows with Expected Scores and Standardized
  Residuals
- [`plot(`*`<tidymfrm>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.tidymfrm.md)
  : Plot End-to-End Many-Facet Measurement, Generalizability, and Rater
  Diagnostics
- [`render_mfrm_report()`](https://ryuya-dot-com.github.io/mfrmr/reference/render_mfrm_report.md)
  : Render Reproducible APA-Style & Individual Rater Feedback Reports
- [`export_facets_tables()`](https://ryuya-dot-com.github.io/mfrmr/reference/export_facets_tables.md)
  : Export FACETS-style element, local bias and pairwise tables
- [`format_mfrm_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/format_mfrm_table.md)
  : Format Measurement Model and Workflow Tables
- [`anova(`*`<tidymfrm>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/tidymfrm-s3-methods.md)
  : Standard S3 Methods for tidymfrm Workflow Objects

## Calibration and model comparison

Direct model fitting for RSM, PCM, GMFRM, Markov drift, and hierarchical
random testlets, plus signed contrasts and model comparisons.

- [`fit_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm.md)
  : Estimate Many-Facet Ordered-Response Measurement Models (RSM, PCM,
  and GMFRM)
- [`fit_mfrm_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_drift.md)
  : Estimate Dynamic Multi-Wave and Markov Rater Severity Drift Models
- [`fit_mfrm_testlet()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`mfrm_testlet_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`summary(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`anova(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`predict(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`confint(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`vcov(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`coef(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  [`as.data.frame(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/fit_mfrm_testlet.md)
  : Estimate 1-Stage and 2-Stage Hierarchical Random-Testlet MFRM
  Calibrations
- [`mfrm_batch_fit()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_batch_fit.md)
  : Multi-Threaded C++ Batch MFRM Estimator for Monte Carlo and
  Bootstrap Studies
- [`simulate(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/simulate.mfrm_fit.md)
  : Simulate Ordered Ratings from a Fitted Many-Facet Rasch Calibration
- [`mfrm_contrasts()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  [`summary(`*`<mfrm_contrasts>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  [`print(`*`<mfrm_contrasts>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  [`coef(`*`<mfrm_contrasts>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  [`vcov(`*`<mfrm_contrasts>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  [`confint(`*`<mfrm_contrasts>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_contrasts.md)
  : Signed contrasts of calibrated facet locations
- [`mfrm_change_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
  [`mfrm_change_estimates()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_change_design.md)
  : Define and estimate changes between two occasions
- [`compare_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/compare_mfrm.md)
  : Compare Many-Facet Models, Person Scores and Facet Contrasts
- [`convert_mfrm_metric()`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)
  [`print(`*`<mfrm_metric_conversion>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/convert_mfrm_metric.md)
  : Report a Calibration on the Normal (Scaled-Logistic) Metric
- [`apply_empirical_bayes_shrinkage()`](https://ryuya-dot-com.github.io/mfrmr/reference/apply_empirical_bayes_shrinkage.md)
  : Apply Empirical Bayes Shrinkage to Facet and Person Estimates
- [`print(`*`<mfrm_dff>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`print(`*`<summary.mfrm_dff>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`predict(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`residuals(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`coef(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`vcov(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`confint(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`anova(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  [`confint(`*`<mfrm_gtheory>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-s3-methods.md)
  : Standard S3 Extractor, Prediction, Inference, and Comparison Methods
  for mfrmr Objects

## Rating design and linking

Load bundled datasets, audit missing rosters, verify connectivity and
testlet replication, and link sessions with anchors.

- [`load_mfrmr_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/load_mfrmr_data.md)
  : Load Bundled Synthetic Many-Facet Example Datasets
- [`describe_mfrm_data()`](https://ryuya-dot-com.github.io/mfrmr/reference/describe_mfrm_data.md)
  : Summarize Rating Design Structure, Sparsity, Overlap, and Missing
  Codes
- [`check_mfrm_connectivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  [`print(`*`<mfrm_connectivity>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  [`summary(`*`<mfrm_connectivity>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  [`print(`*`<summary.mfrm_connectivity>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  [`plot(`*`<mfrm_connectivity>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_connectivity.md)
  : Check Rating Assignments, Design Rank and Category Support
- [`check_mfrm_testlet_design()`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.md)
  [`print(`*`<mfrm_testlet_design>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/check_mfrm_testlet_design.md)
  : Check Within-Person Replication Before Testlet Calibration
- [`make_anchor_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/make_anchor_table.md)
  : Extract Direct Calibration Anchor Tables from a Fitted Model
- [`mfrm_anchor_sensitivity()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_anchor_sensitivity.md)
  : Sensitivity of facet contrasts to individual ability benchmarks
- [`anchor_to_baseline()`](https://ryuya-dot-com.github.io/mfrmr/reference/anchor_to_baseline.md)
  : Link and Calibrate New Ratings Against Baseline Facet Anchors
- [`detect_anchor_drift()`](https://ryuya-dot-com.github.io/mfrmr/reference/detect_anchor_drift.md)
  : Screen Element Parameter Displacement and Anchor Drift Across Waves

## Diagnostics, scores, and decisions

Inspect element and person fit, Fair Average scores, cut-score accuracy,
FACETS local/pairwise bias, and group DFF.

- [`diagnose_mfrm()`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  [`summary(`*`<mfrm_diagnostics>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/diagnose_mfrm.md)
  : Compute Element Fit Diagnostics, Reliability, Separation, and
  Unexpected Cells
- [`compute_person_fit_indices()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_person_fit_indices.md)
  : Compute Parametric Person-Fit Statistics (lz and Outfit/Infit
  Screening)
- [`plot(`*`<mfrm_bias>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_diagnostics>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_dff>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_drift>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_fit>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_gtheory>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_information>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_testlet>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  [`plot(`*`<mfrm_multivariate_d_study>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/plot.mfrm_fit.md)
  : Color-Vision-Safe ggplot2 Visualizations for Many-Facet Models and
  Diagnostics
- [`fair_average_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/fair_average_table.md)
  : Compute Reference-Standardized Fair(M) and Zero-Reference Fair(Z)
  Expected Scores
- [`classification_table()`](https://ryuya-dot-com.github.io/mfrmr/reference/classification_table.md)
  : Compute Cut-Score Classification Accuracy and Consistency Indices
- [`estimate_bias()`](https://ryuya-dot-com.github.io/mfrmr/reference/estimate_bias.md)
  : Estimate 2-Way and All-Pairs Facet Bias with FACETS 4.5.3
  RajuSA-Welch Contrasts
- [`analyze_dff()`](https://ryuya-dot-com.github.io/mfrmr/reference/analyze_dff.md)
  : Differential Facet Functioning (Parallel Split-Element LRT,
  RajuSA-Welch, MH, and Logistic)
- [`interrater_agreement()`](https://ryuya-dot-com.github.io/mfrmr/reference/interrater_agreement.md)
  : Measure Agreement Between Raters or with Independent Reference
  Grades

## Generalizability, dependability, and information

Decompose observed score variance (G-study), project G and Phi across
rating plans (D-study), and evaluate conditional Fisher information.

- [`mfrm_g_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_g_study.md)
  : Estimate Univariate and Multivariate Generalizability Study Variance
  Components
- [`mfrm_d_study()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_d_study.md)
  : Project Decision-Study Generalizability (G), Dependability (Phi),
  and SEM
- [`compute_information()`](https://ryuya-dot-com.github.io/mfrmr/reference/compute_information.md)
  : Compute Category Probability and Fisher Test Information Curves
- [`mfrm_plan_comparison()`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)
  [`print(`*`<mfrm_plan_comparison>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)
  [`summary(`*`<mfrm_plan_comparison>`*`)`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrm_plan_comparison.md)
  : Compare Known-Panel Latent Precision and Observed-Score D-Study
  Coefficients

## Example data and package information

Bundled operational, bias, agreement, and generalizability rating
datasets.

- [`ej2021_data`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  [`ej2021_study1`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  [`ej2021_study2`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  [`ej2021_combined`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  [`ej2021_study1_itercal`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  [`ej2021_study2_itercal`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  [`ej2021_combined_itercal`](https://ryuya-dot-com.github.io/mfrmr/reference/ej2021_data.md)
  : Legacy synthetic MFRM datasets inspired by Eckes and Jin (2021)
- [`mfrmr_agreement_data`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_agreement_data.md)
  [`mfrmr_example_agreement`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_agreement_data.md)
  : Synthetic ratings illustrating agreement, offsets and missing scores
- [`mfrmr_example_data`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_example_data.md)
  [`mfrmr_example_operational`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_example_data.md)
  [`mfrmr_example_core`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_example_data.md)
  [`mfrmr_example_bias`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_example_data.md)
  : Synthetic many-facet rating examples
- [`mfrmr_example_operational_design`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_example_operational_design.md)
  : Planned assignment roster for the operational example
- [`mfrmr_gtheory_data`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_gtheory_data.md)
  [`mfrmr_example_gtheory_crossed`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_gtheory_data.md)
  [`mfrmr_example_gtheory_nested`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr_gtheory_data.md)
  : Synthetic crossed and nested data for learning G theory
- [`mfrmr`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-package.md)
  [`mfrmr-package`](https://ryuya-dot-com.github.io/mfrmr/reference/mfrmr-package.md)
  : Fast Estimation, Diagnostics, and Generalizability for Many-Facet
  Models
