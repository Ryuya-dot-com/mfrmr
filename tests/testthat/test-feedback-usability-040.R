test_that("0.4.0 usability, consistency, and pre-check contracts hold", {
  d <- load_mfrmr_data("example_core")

  # 1. Latent regression missing / non-finite covariates caught before qr/C++
  persons <- unique(d$Person)
  pdata_na <- data.frame(Person = persons, SES = seq_along(persons) * 0.1, stringsAsFactors = FALSE)
  pdata_na$SES[c(2L, 5L)] <- NA_real_
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
             population_formula = ~ SES, person_data = pdata_na),
    "missing or non-finite.*SES"
  )
  pdata_inf <- data.frame(Person = persons, SES = seq_along(persons) * 0.1, stringsAsFactors = FALSE)
  pdata_inf$SES[3L] <- Inf
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
             population_formula = ~ SES, person_data = pdata_inf),
    "missing or non-finite.*SES"
  )
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
             population_formula = ~ SES),
    "require a one-row-per-person `person_data`"
  )

  # 2. Legacy saved fit object reports version and instructs refitting from raw data
  legacy_024 <- structure(
    list(
      config = list(replay_inputs = list(package_version = "0.2.4")),
      facets = list(person = data.frame(), others = data.frame())
    ),
    class = "mfrm_fit"
  )
  expect_error(summary(legacy_024), "mfrmr 0\\.2\\.4.*Refit older saved objects")
  expect_error(diagnose_mfrm(legacy_024), "mfrmr 0\\.2\\.4.*fit_mfrm\\(\\)")

  # 3. Formal population_sd and category_policy parity across entry points
  expect_true(all(c("population_sd", "category_policy") %in% names(formals(fit_mfrm))))
  expect_true("category_policy" %in% names(formals(check_mfrm_connectivity)))
  expect_warning(
    f_fixed <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                        population_sd = 1, category_policy = "preserve",
                        control = list(quad_points = 21L, mml_integration = "fixed")),
    class = "mfrm_fixed_population_warning"
  )
  expect_equal(f_fixed$population$sigma, 1)
  expect_error(
    fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", category_policy = "collapse"),
    "category_policy = 'preserve'"
  )
  conn_pres <- check_mfrm_connectivity(d, "Person", c("Rater", "Criterion"), "Score",
                                       category_policy = "preserve")
  expect_true(conn_pres$connected)

  # 4. Omitted-facet warning names candidate column(s) in data
  expect_warning(
    check_mfrm_connectivity(d, "Person", "Rater", "Score"),
    "Repeated person-facet cells.*Criterion.*Did you omit a facet"
  )

  # 5. Quadrature display shows initial -> refined order under auto MML
  f_auto <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                     control = list(quad_points = 15L, mml_integration = "auto"))
  pr_auto <- paste(capture.output(print(f_auto)), collapse = "\n")
  expect_match(pr_auto, "15 -> ", fixed = TRUE)

  # 6. Unified diagnose_mfrm() mnsq_range and *MnSq columns
  dg <- diagnose_mfrm(f_auto)
  expect_equal(dg$mnsq_range, c(0.70, 1.30))
  expect_true(all(c("InfitMnSq", "OutfitMnSq", "PostInfitMnSq", "PostOutfitMnSq") %in% names(dg$measures)))
  expect_false(any(c("Infit", "Outfit", "PostInfit", "PostOutfit") %in% names(dg$measures)))

  # 7. Extended format_mfrm_table() across population, fit, diagnostics, bias, and DFF
  pdata_ok <- data.frame(Person = persons, SES = scale(seq_along(persons))[, 1L], stringsAsFactors = FALSE)
  f_lat <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score",
                    population_formula = ~ SES, person_data = pdata_ok,
                    control = list(quad_points = 21L, mml_integration = "fixed"))
  expect_match(format_mfrm_table(f_lat, component = "population"), "SES", fixed = TRUE)
  expect_match(format_mfrm_table(f_lat, component = "fit"), "InfitMnSq", fixed = TRUE)
  expect_match(format_mfrm_table(f_lat, component = "glance"), "logLik", fixed = TRUE)
  expect_match(format_mfrm_table(dg), "ModelReliability", fixed = TRUE)
  expect_match(format_mfrm_table(dg, component = "measures"), "InfitMnSq", fixed = TRUE)

  d_bias <- load_mfrmr_data("example_bias")
  f_bias <- fit_mfrm(d_bias, "Person", c("Rater", "Criterion"), "Score", method = "JML")
  bs <- estimate_bias(f_bias, interaction_facets = c("Rater", "Criterion"))
  expect_match(format_mfrm_table(bs), "ObsExpAvg", fixed = TRUE)
  expect_match(format_mfrm_table(bs, component = "pairwise"), "Contrast", fixed = TRUE)
  dff_rw <- analyze_dff(f_bias, facet = "Rater", group = "Group", data = d_bias, method = "raju_welch")
  expect_match(format_mfrm_table(dff_rw), "Contrast = Focal", fixed = TRUE)

  # 8. Error messages guide users to valid alternatives
  f_nc <- fit_mfrm(d_bias, "Person", c("Rater", "Criterion"), "Score",
                   method = "MML", spec = list(noncenter_facet = "Rater"),
                   control = list(quad_points = 21L, mml_integration = "fixed"))
  expect_error(
    analyze_dff(f_nc, facet = "Rater", group = "Group", data = d_bias),
    "noncenter_facet = 'Rater'.*method = 'raju_welch'"
  )
  expect_error(
    format_mfrm_table(list(Fixed = f_fixed, Free = f_auto), component = "facets"),
    "population specification.*component = 'comparison'"
  )

  # 9. render_mfrm_report() returns invisibly whenever file is supplied, and plot(show_notes = TRUE) adds caption
  wf <- mfrm_workflow(d, "Person", c("Rater", "Criterion"), "Score", fit = f_auto) |>
    step_mfrm_diagnose()
  tmp1 <- tempfile(fileext = ".html")
  tmp2 <- tempfile(fileext = ".html")
  on.exit(unlink(c(tmp1, tmp2)), add = TRUE)
  v1 <- withVisible(render_mfrm_report(wf, format = "html", file = tmp1))
  v2 <- withVisible(render_mfrm_report(wf, rater = "R01", format = "html", file = tmp2))
  expect_false(v1$visible)
  expect_false(v2$visible)
  expect_true(file.exists(tmp1) && file.exists(tmp2))

  p_notes <- plot(f_auto, type = "raters", show_notes = TRUE)
  expect_true(nzchar(p_notes$labels$caption %||% ""))

  # 10. Unified G-Study / D-Study count column aliases and composite weights
  wide <- stats::reshape(as.data.frame(d[c("Person", "Rater", "Criterion", "Score")]),
                         idvar = c("Person", "Rater"), timevar = "Criterion",
                         direction = "wide")
  names(wide) <- sub("^Score\\.", "", names(wide))
  sc_nms <- setdiff(names(wide), c("Person", "Rater"))[1:2]
  w_comp <- stats::setNames(c(0.6, 0.4), sc_nms)
  g_anova <- mfrm_g_study(wide, scores = sc_nms, person = "Person", facets = "Rater",
                          method = "anova", weights = w_comp)
  g_urg <- mfrm_g_study(wide, scores = sc_nms, person = "Person", facets = "Rater",
                        method = "urgenova", weights = w_comp)
  d_a1 <- mfrm_d_study(g_anova, design_grid = data.frame(Rater = c(2, 4)))
  d_a2 <- mfrm_d_study(g_anova, design_grid = data.frame(Raters = c(2, 4)))
  expect_equal(d_a1$coefficients, d_a2$coefficients)
  expect_true("Composite" %in% d_a1$coefficients$Kind)

  d_u1 <- mfrm_d_study(g_urg, design_grid = data.frame(Rater = c(2, 4)))
  d_u2 <- mfrm_d_study(g_urg, design_grid = data.frame(Raters = c(2, 4)), weights = w_comp)
  expect_equal(d_u1$G, d_u2$G, tolerance = 1e-10)
  expect_equal(d_u1$Phi, d_u2$Phi, tolerance = 1e-10)
})
