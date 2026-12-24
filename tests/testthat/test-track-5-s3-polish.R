test_that("tidymfrm S3 methods forward cleanly to fit and gtheory", {
  d <- load_mfrmr_data("example_core")
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score") |>
    step_mfrm_measure(model = "RSM", method = "MML")

  expect_error(mfrm_d_study(wf), "step_mfrm_gtheory")
  expect_equal(fitted(wf), fitted(wf$fit))
  expect_equal(residuals(wf, type = "pearson"), residuals(wf$fit, type = "pearson"))
  sim1 <- simulate(wf, nsim = 2L, seed = 101L)
  sim2 <- simulate(wf$fit, nsim = 2L, seed = 101L)
  expect_equal(sim1, sim2)

  upd_call <- update(wf, control = list(maxit = 200L), evaluate = FALSE)
  expect_true(is.call(upd_call))
  wf_diag <- step_mfrm_diagnose(wf)
  wf_upd <- update(wf_diag, control = list(maxit = 200L))
  expect_s3_class(wf_upd, "tidymfrm")
  expect_null(wf_upd$diagnostics)
  expect_equal(coef(wf_upd), coef(wf))

  wf_g <- step_mfrm_gtheory(wf_diag)
  df_raters <- as.data.frame(wf_g, component = "raters")
  expect_true(is.data.frame(df_raters))
  expect_equal(nrow(df_raters), 4L)
  expect_error(as.data.frame(wf_g, component = "raters", row.names = c("a", "b")), "one name per row")

  ds <- mfrm_d_study(wf_g, design_grid = data.frame(Rater = 2L, Criterion = 3L))
  expect_equal(ds, mfrm_d_study(wf_g$gtheory, design_grid = data.frame(Rater = 2L, Criterion = 3L)))
  pl <- expand.grid(Person = unique(d$Person)[1:4], Rater = unique(d$Rater)[1:2],
                    Criterion = unique(d$Criterion)[1:2], stringsAsFactors = FALSE)
  expect_equal(mfrm_d_study(wf_g, plan = pl), mfrm_d_study(wf_g$gtheory, plan = pl))
})

test_that("mfrm_fit S3 methods implement augment, formula, weights, and deviance", {
  d <- load_mfrmr_data("example_core")
  d$CaseW <- rep(c(1.0, 1.5), length.out = nrow(d))
  fit <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                  weight = "CaseW", facet_interactions = list(c("Rater", "Criterion")))
  expect_equal(formula(fit), as.formula("~ Rater + Criterion + Rater:Criterion", env = baseenv()))
  expect_equal(weights(fit), d$CaseW)
  expect_equal(deviance(fit), -2 * as.numeric(logLik(fit)), tolerance = 1e-12)

  aug <- augment(fit)
  expect_s3_class(aug, "tbl_df")
  expect_equal(nrow(aug), nrow(d))
  expect_true(all(c("Expected", "StdResidual", "UnexpectedFlag") %in% names(aug)))
  expect_error(augment(fit, extra = 1), "Unused argument")
})

test_that("mfrm_gtheory S3 methods support REML and non-likelihood estimators", {
  d <- load_mfrmr_data("example_core")
  d_inc <- d[!(d$Person == "P001" & d$Rater == "R01" & d$Criterion == "Content"), ]
  g_reml <- mfrm_g_study(d_inc, scores = "Score", person = "Person",
                         facets = c("Rater", "Criterion"), method = "reml")
  expect_equal(nobs(g_reml), nrow(d_inc))
  ll <- logLik(g_reml)
  expect_s3_class(ll, "logLik")
  expect_true(is.finite(as.numeric(ll)))
  expect_equal(AIC(g_reml), -2 * as.numeric(ll) + 2 * attr(ll, "df"), tolerance = 1e-10)
  expect_equal(BIC(g_reml), -2 * as.numeric(ll) + log(attr(ll, "nobs")) * attr(ll, "df"), tolerance = 1e-10)
  expect_true("(Intercept)" %in% names(coef(g_reml, component = "fixed")))
  expect_equal(length(coef(g_reml, component = "variance_components")), nrow(g_reml$variance_components))
  expect_true(is.data.frame(as.data.frame(g_reml, component = "variance_components")))
  expect_true(is.data.frame(as.data.frame(g_reml, component = "d_study")))
  expect_true(is.data.frame(as.data.frame(g_reml, component = "fixed_effects")))

  gl <- glance(g_reml)
  expect_s3_class(gl, "tbl_df")
  expect_equal(nrow(gl), 1L)
  expect_equal(gl$logLik, as.numeric(ll), tolerance = 1e-10)
  expect_equal(gl$AIC, AIC(g_reml), tolerance = 1e-10)
  expect_equal(gl$BIC, BIC(g_reml), tolerance = 1e-10)
  expect_true(isTRUE(gl$converged))

  # Multi-model AIC/BIC data.frame on REML fits
  g_reml2 <- mfrm_g_study(d_inc, scores = "Score", person = "Person",
                          facets = c("Rater"), method = "reml")
  aic_tbl <- AIC(g_reml, g_reml2)
  expect_s3_class(aic_tbl, "data.frame")
  expect_equal(nrow(aic_tbl), 2L)
  expect_equal(aic_tbl$AIC, c(AIC(g_reml), AIC(g_reml2)), tolerance = 1e-10)

  # Cross-verify REML logLik / AIC / BIC / intercept against lme4 when available
  if (requireNamespace("lme4", quietly = TRUE)) {
    m <- lme4::lmer(Score ~ 1 + (1 | Person) + (1 | Rater) + (1 | Criterion) +
                      (1 | Person:Rater) + (1 | Person:Criterion) + (1 | Rater:Criterion),
                    data = d_inc, REML = TRUE)
    ll_m <- stats::logLik(m, REML = TRUE)
    expect_equal(as.numeric(ll), as.numeric(ll_m), tolerance = 1e-3)
    expect_equal(attr(ll, "df"), attr(ll_m, "df"))
    expect_equal(attr(ll, "nobs"), attr(ll_m, "nobs"))
    expect_equal(unname(coef(g_reml, "fixed")["(Intercept)"]),
                 unname(lme4::fixef(m)["(Intercept)"]), tolerance = 1e-3)
  }

  # Non-likelihood Henderson fit: logLik/AIC/BIC error cleanly; others succeed
  g_urg <- mfrm_g_study(d, scores = "Score", person = "Person",
                        facets = c("Rater", "Criterion"), method = "urgenova")
  expect_equal(nobs(g_urg), nrow(d))
  expect_error(logLik(g_urg), "reml")
  expect_error(AIC(g_urg), "reml")
  expect_error(BIC(g_urg), "reml")
  expect_equal(length(coef(g_urg, "fixed")), 0L)
  expect_equal(length(coef(g_urg, "variance_components")), nrow(g_urg$variance_components))
  gl_u <- glance(g_urg)
  expect_true(is.na(gl_u$logLik) && is.na(gl_u$AIC) && is.na(gl_u$BIC))
})
