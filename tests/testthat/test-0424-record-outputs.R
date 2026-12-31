test_that("halo review survives scoring, including a serialized calibration", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  f <- fit_mfrm(d, "Person", fs, "Score", rating_records = list(dependence = "halo"))
  expect_true(f$readiness$ready)
  for (type in c("wle", "eap")) {
    p <- predict(f, type = type)
    expect_identical(p$Estimate, f$person[[toupper(type)]])
    expect_true(all(is.na(p$SE) & grepl("local_dependence", p$Status)))
  }
  independent <- fit_mfrm(d, "Person", fs, "Score", rating_records = list(dependence = "independent"))
  for (type in c("response", "link")) {
    p <- predict(f, type = type, se.fit = TRUE)
    expect_true(all(is.finite(p$fit) & is.na(p$se.fit)))
    expect_true(all(p$inference_reason == "local_dependence"))
    nd <- d[1:2, ]
    expect_true(all(is.na(predict(f, nd, type = type, se.fit = TRUE)$se.fit)))
    # A supplied ability still relies on calibration precision.
    given <- predict(f, nd, type = type, theta = c(0, 1), se.fit = TRUE)
    expect_true(all(is.na(given$se.fit) & given$inference_reason == "local_dependence"))
    expect_true(all(is.finite(predict(independent, nd, type = type, theta = c(0,1), se.fit = TRUE)$se.fit)))
  }
  b <- unserialize(serialize(mfrm_calibration_bundle(f, "review"), NULL))
  wave <- d[d$Person %in% c("P001", "P002"), ]
  wave$Person <- paste0("new-", wave$Person)
  batch <- score_mfrm_bundle(b, wave, "Rater", list(logit = 0))
  expect_identical(predict(f, wave, type = "wle"), predict(b, wave))
  expect_true(all(is.finite(batch$scores$Estimate) & is.na(batch$scores$SE) & is.na(batch$scores$Category)))
  expect_true(all(!batch$influence$Comparable & is.na(batch$influence$DecisionChanged)))
  expect_match(render_mfrm_report(batch), "withheld.*local_dependence")
})

test_that("derived outputs separate person precision from facet and plan results", {
  d <- load_mfrmr_data("example_core")
  fs <- c("Rater", "Criterion")
  base <- fit_mfrm(d, "Person", fs, "Score")
  f <- fit_mfrm(d, "Person", fs, "Score", rating_records = list(dependence = "halo"))
  cuts <- .tidymfrm_cut_decisions(f, 2.5)
  expect_equal(cuts$PassCount, .tidymfrm_cut_decisions(base, 2.5)$PassCount)
  expect_true(cuts$ModelIntervalCount == 0 && cuts$Available_ModelSE == 0 && cuts$Available_RealSE == 0)
  expect_match(cuts$InferenceReason, "local_dependence")
  persons <- plot(f, "persons")
  expect_true(all(is.finite(persons$data$FairM) & is.na(persons$data$Low) & is.na(persons$data$High)))
  for (p in list(persons, plot(f, "wright", person_display = "dots")))
    expect_true(any(grepl("local_dependence", attr(p, "mfrm_notes", exact = TRUE))))
  tbl <- export_facets_tables(f, format = "list")[[1L]]
  i <- tbl$Facet == "Person"
  expect_true(all(is.na(tbl[i, c("Model S.E.", "Real S.E.")])))
  expect_true(all(is.finite(tbl$`Fair(M) Average`[i]) & tbl$Reason[i] == "local_dependence"))
  expect_true(all(is.na(tbl$`Model S.E.`[!i]) & tbl$Reason[!i] == "local_dependence"))
  expect_true(all(is.finite(export_facets_tables(base, format = "list")[[1L]]$`Model S.E.`[!i])))
  # Force independent waves solely to exercise the calculation on matched IDs.
  drift <- detect_anchor_drift(list(f, base), include_person = TRUE,
                               independent_waves = TRUE, alignment = "none")$table
  i <- drift$Facet == "Person"
  expect_true(all(drift$Status[i] == "local_dependence" & is.na(drift$SE[i]) & is.finite(drift$Drift[i])))
  expect_true(all(is.na(drift$SE[!i]) & drift$Status[!i] == "local_dependence"))
  control <- detect_anchor_drift(list(base, base), independent_waves = TRUE, alignment = "none")$table
  expect_true(all(is.finite(control$SE)))
  plan <- function(x) classification_table(x, unique(d[d$Rater == "R01", fs]), list(logit = 0),
                                          list(category_sum = 6), theta = 0)
  projected <- plan(f)
  original <- plan(base)$table
  scope <- c("SourceRecordStatus", "SourceRecordHold")
  expect_equal(projected$table[setdiff(names(projected$table), scope)],
               original[setdiff(names(original), scope)])
  expect_true(all(projected$table$SourceRecordStatus == "withheld" &
                  projected$table$SourceRecordHold == "local_dependence"))
  expect_true(all(original$SourceRecordStatus == "review" & !nzchar(original$SourceRecordHold)))
  expect_identical(projected$source$person_record_hold, "local_dependence")

  block <- fit_mfrm_testlet(d, "Person", "Rater", fs, "Score",
    fixed_testlet_variance = 0, verify_quadrature = TRUE, quad_points = tail(f$quadrature_check$orders, 1L))
  comparison <- compare_mfrm(f, block)
  expect_true(all(is.finite(comparison$persons$FirstEAP) & is.na(comparison$persons$FirstSD)))
  expect_identical(comparison$comparison_basis$person_record_hold, "local_dependence")
})
