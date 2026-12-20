# Articles

### Fit your first model

Start with a FACETS comparison, prepare ratings in R, and choose an
estimator. Check the model equations and the standard errors for your
analysis.

- [Get Started: FACETS-Aligned Many-Facet Rasch
  Analysis](https://ryuya-dot-com.github.io/mfrmr/articles/get-started.md):

  Start with a FACETS-aligned RSM + JML analysis, read Fair Average and
  Infit tables, screen local bias, evaluate signed rater contrasts, and
  decide when to move to MML, CML, PCM, GMFRM, or testlet models.

- [R User's Companion: Pipelines, S3 Methods, and Reproducible
  Workflows](https://ryuya-dot-com.github.io/mfrmr/articles/r-companion.md):

  An intermediate R guide to reshaping wide rubric tables, chaining
  pipeable mfrm_workflow() stages, using S3 and tidy/glance/augment
  extractors, running estimator sensitivity loops, customizing ggplot2
  figures, and automating reports.

- [Choosing an Estimator: JML, MML, CML, and Jeffreys-Penalized
  JML](https://ryuya-dot-com.github.io/mfrmr/articles/choosing-an-estimator.md):

  Visual comparisons of JML, MML, CML, and Jeffreys-penalized JML across
  operational incomplete panels, short vs long rating designs, and
  extreme examinee scores, with a practical scenario-by-scenario guide.

- [Measurement Models, Likelihood Estimators, and Standard
  Errors](https://ryuya-dot-com.github.io/mfrmr/articles/models-and-estimators.md):

  Mathematical specifications, identification constraints, likelihood
  objective functions, person scoring rules, and standard error
  definitions in mfrmr.

### Interpret scores and compare raters

Read Fair Average scores and FACETS tables, investigate group
differences, and check whether anchors or rater severity change across
occasions.

- [Interpreting Fair Average Scores and Reconciling FACETS Table
  7](https://ryuya-dot-com.github.io/mfrmr/articles/fair-average-guide.md):

  How Fair(M), Fair(Z), and common reference plans translate logit
  measures onto the rubric scale, why observed averages can reverse
  rater order on incomplete panels, how to reconcile outputs column by
  column with FACETS Table 7, and common interpretation pitfalls.

- [Rater Diagnostics, FACETS Alignment, and Subscore
  Dependability](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-assessment.md):

  FACETS Table 4/6/7/13/14 correspondence, unrounded fit and local bias
  screening, compression vs halo checks, cohort linking, Monte Carlo
  recovery, and domain subscores.

- [Applied Workflows: Contrasts, Testlets, Fixed Bundles, and Item
  Calibration](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-workflow.md):

  Operational missing-roster audits, confounded panel contrasts,
  fixed-calibration scoring bundles, hierarchical random-testlet fits,
  item-only IRT, and C++ batch estimation.

- [Anchoring, Wave Linking, and Rater Drift in
  Practice](https://ryuya-dot-com.github.io/mfrmr/articles/anchoring-and-drift.md):

  Link administrations onto a shared logit scale with facet anchors,
  group anchors, and benchmark scripts, screen anchor drift with mean vs
  median alignment, audit benchmark sensitivity, and model dynamic
  Markov rater drift.

- [Measuring Two-Occasion Change: Rater Training and Pre/Post
  Studies](https://ryuya-dot-com.github.io/mfrmr/articles/two-occasion-change.md):

  Design and estimate baseline-to-follow-up rater or examinee changes on
  a common logit scale with mfrm_change_design() and
  mfrm_change_estimates(), including trained-vs-control group contrasts,
  tolerance bands, Holm adjustments, and missing-target safeguards.

### Choose a rating design

Check dependence among ratings of the same performance, compare numbers
of raters and tasks, and decide when a second score could change a
classification.

- [When Ratings on the Same Essay Move
  Together](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-rating-dependence.md):

  Compare residual patterns, rater severity intervals and individual
  decisions on one partially double-scored set of essays.

- [Generalizability and Decision Studies for Rating
  Designs](https://ryuya-dot-com.github.io/mfrmr/articles/mfrmr-gtheory.md):

  Crossed, nested, and multivariate composite variance components
  (urGENOVA Henderson Method 1) and D-study G and Phi dependability
  projections.

- [Cut-Score Accuracy, Second-Scoring Plans, and
  Sensitivity](https://ryuya-dot-com.github.io/mfrmr/articles/cut-scores-and-rescoring.md):

  Forecast classification accuracy and consistency (Lee and Rudner),
  evaluate targeted second scoring by initial total score, stress-test
  assumptions with shared_fraction and severity_shift, pair latent
  precision with D-study reliability, and audit single-rater
  classification sensitivity.

### Model discrimination and category use

Explore rater and criterion discrimination in GMFRM, check
identification and boundary estimates, and inspect category
probabilities.

- [GMFRM in Practice: Modeling Rater and Criterion
  Discrimination](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-practice.md):

  When to move from RSM/PCM to the Generalized Many-Facet Rasch Model
  (GMFRM), how to interpret discrimination slopes, category curves,
  Fisher information, examinee score shifts, two-family slopes,
  normal-metric conversion (D = 1.7), and manuscript reporting.

- [Choosing Rater and Criterion
  Steps](https://ryuya-dot-com.github.io/mfrmr/articles/two-facet-steps.md):

  Compare additive and pair-specific category steps in writing ratings,
  estimate a crossing contrast and check predictions for held-out
  students.

- [Identification and Likelihood Boundaries for GMFRM Discrimination
  Slopes](https://ryuya-dot-com.github.io/mfrmr/articles/gmfrm-slope-boundaries.md):

  Interior slope maxima, zero-slope boundaries, and extreme-score
  nonidentification in paired-task GMFRM calibrations.

- [Category Probability Surfaces Across Ability and Rater
  Severity](https://ryuya-dot-com.github.io/mfrmr/articles/probability-surfaces.md):

  Joint response probability surfaces over examinee ability and rater
  severity under full-predictor vs ability-only GMFRM slope scaling.

### Check results and run simulations

Assess agreement before fitting, investigate withheld intervals, and run
batch estimation or simulation studies.

- [Paired-Score Agreement, Response Codes, and Rater Model
  Requirements](https://ryuya-dot-com.github.io/mfrmr/articles/application-double-scoring.md):

  Separate raw response-code agreement from point-score agreement with
  explicit valid-pair denominators, then verify whether the data
  identify individual rater severity.

- [Troubleshooting Readiness Checks and Withheld
  Inference](https://ryuya-dot-com.github.io/mfrmr/articles/troubleshooting-readiness.md):

  Why mfrmr separates optimizer convergence from inference readiness, a
  diagnostic checklist, a lookup dictionary of readiness reason codes
  across calibration, contrasts, DFF, testlets, and G-studies, and five
  reproducible examples.

- [Simulation Studies, Design Precision, and Fast C++ Batch
  Estimation](https://ryuya-dot-com.github.io/mfrmr/articles/simulation-and-batch.md):

  Simulate ratings from a pilot calibration with simulate(), compare
  full versus sparse rating plans using multi-threaded mfrm_batch_fit(),
  track full denominators for coverage and interval width, stream
  memory-efficient testlet batches, and run parametric bootstraps.

### Visualize results

Browse Wright maps, diagnostic plots, and interactive category
probability curves.

- [Visualization and Diagnostic
  Gallery](https://ryuya-dot-com.github.io/mfrmr/articles/visual-gallery.md):

  Reproducible ggplot2 diagnostics for rating connectivity, Wright maps,
  rater fit screening, category probabilities, conditional information,
  local bias, and D-study frontiers.
