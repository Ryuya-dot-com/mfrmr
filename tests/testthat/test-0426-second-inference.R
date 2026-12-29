# Both groups have many people, but only the added R02 ratings on Content
# separate that criterion from the location of R01 in group A.
split_bridge_data <- function(n, multi = FALSE) {
  d <- load_mfrmr_data("example_core")
  d$Group <- ifelse(d$Person <= "P024", "A", ifelse(multi & d$Person > "P036", "C", "B"))
  bridge <- d$Person %in% sprintf("P%03d", seq_len(n)) &
    d$Rater == "R02" & d$Criterion == "Content"
  d[((d$Rater == "R01" & d$Group == "A") == (d$Criterion == "Content")) | bridge, ]
}

test_that("DFF checks the split contrast before using a sandwich test for purification", {
  for (n in 1:2) {
    d <- split_bridge_data(n)
    f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", rating_min = 1, rating_max = 4)
    a <- analyze_dff(f, "Rater", "Group", method = "mml_lrt")
    r <- a$table[a$table$Level == "R01", ]
    # Independently fit the split and request precisely the same difference.
    d$Split <- ifelse(d$Rater == "R01", paste0("R01", d$Group), as.character(d$Rater))
    g <- fit_mfrm(d, "Person", c("Split", "Criterion"), "Score", rating_min = 1, rating_max = 4,
                  population_formula = ~ Group, person_data = unique(d[c("Person", "Group")]))
    direct <- function(se) mfrm_contrasts(g, list(diff = c(R01B = 1, R01A = -1)), "Split",
                                         se_type = se)$estimates
    expect_equal(r$Contrast, direct("model")$Estimate, tolerance = 1e-5)
    expect_equal(r$SE, direct("model")$SE, tolerance = 1e-5)
    expect_identical(is.finite(r$SandwichSE), is.finite(direct("sandwich")$SE))
    expect_identical(is.finite(r$SandwichPAdj), n == 2L)
    expect_identical(r$SandwichReason, if (n == 1L) "single_person_facet" else "")
    expect_true(all(is.finite(a$table$SandwichP[a$table$Level != "R01"])))
    if (n == 1L) {
      s <- summary(unserialize(serialize(a, NULL)))
      expect_match(s$review$NextCheck[s$review$Level == "R01"], "one person")
      p <- analyze_dff(f, "Rater", "Group", method = "mml_lrt", purify = TRUE)
      expect_identical(p$purification$criterion, "sandwich")
      expect_false("R01" %in% p$purification$split_elements)
      a$table$SandwichReason <- NULL
      legacy <- summary(a)$table
      expect_true(all(is.na(legacy$SandwichP)))
      expect_identical(legacy$pValue, a$table$pValue)
    }
  }
})

test_that("an unsupported omnibus sandwich test preserves supported follow-ups", {
  d <- split_bridge_data(1L, TRUE)
  f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", rating_min = 1, rating_max = 4)
  a <- analyze_dff(f, "Rater", "Group", method = "mml_lrt")
  r <- a$table[a$table$Level == "R01", ]
  expect_true(is.finite(r$pValue) && is.na(r$SandwichP))
  pairs <- a$pairwise[a$pairwise$Level == "R01", ]
  expect_equal(nrow(pairs), 3L)
  expect_true(all(is.finite(pairs$SE)))
  expect_identical(is.finite(pairs$SandwichP), pairs$ReferenceGroup == "B")
  expect_identical(is.finite(pairs$SandwichSE), pairs$ReferenceGroup == "B")
})

test_that("selecting groups retains the population mean space without empty or aliased columns", {
  d <- load_mfrmr_data("example_core")
  d$Group <- factor(LETTERS[ceiling(as.integer(sub("P", "", d$Person)) / 16)])
  fit <- function(z) fit_mfrm(z, "Person", c("Rater", "Criterion"), "Score",
    rating_min = 1, rating_max = 4, population_formula = ~ Group,
    person_data = unique(z[c("Person", "Group")]))
  all_groups <- fit(d)
  for (pair in list(c("A", "B"), c("B", "C"))) {
    extract <- function(f) analyze_dff(f, "Rater", "Group", method = "mml_lrt",
      reference = pair[1], focal = pair[2])$table
    x <- extract(all_groups)
    y <- extract(fit(droplevels(d[d$Group %in% pair, ])))
    expect_true(all(is.finite(x$SandwichSE)))
    fields <- c("Level", "Contrast", "SE", "pAdj", "SandwichSE", "SandwichPAdj")
    expect_equal(x[fields], y[fields], tolerance = 1e-5)
  }
})

test_that("regression coefficients and supported combinations have separate sandwich checks", {
  d <- load_mfrmr_data("example_core")
  p <- unique(d["Person"])
  p$G <- factor(ifelse(p$Person <= "P024", "A", "B"))
  for (n in 1:2) {
    p$X <- as.numeric(p$G == "B")
    p$X[p$G == "A"] <- rep(0:1, 12)
    p$X[match(c("P036", "P026")[seq_len(n)], p$Person)] <- 0
    f <- fit_mfrm(d, "Person", c("Rater", "Criterion"), "Score", population_formula = ~ X * G,
                  person_data = p, rating_min = 1, rating_max = 4)
    for (se in c("model", "sandwich")) {
      contrast <- mfrm_group_contrasts(f, "G", "X", 0:1, "A", se_type = se)
      ci <- confint(f, component = "population", se_type = se)
      expect_equal(unname(ci["Pop:GB", ]), c(contrast$Lower[1], contrast$Upper[1]), tolerance = 1e-5)
      expect_true(is.finite(contrast$SE[2]))
      expect_identical(is.finite(contrast$SE[1]), n == 2L || se == "model")
    }
    if (n == 2L) next
    keys <- c("Pop:GB", "Pop:X:GB")
    expect_identical(unname(attr(ci, "reason_code")[keys]), rep("single_person_regression", 2))
    expect_true(all(is.na(confint(f, component = "free", se_type = "sandwich")[keys, ])))
    for (part in c("design", "population", "reported_population")) {
      v <- vcov(f, component = part, se_type = "sandwich")
      expect_true(all(is.na(v[keys, ])) && all(is.na(v[, keys])))
      expect_true(all(is.finite(diag(v)[!rownames(v) %in% keys])))
    }
    expect_true(all(is.na(f$population$table$SandwichSE[3:4])))
    # An older fit cached only the facet checks.
    f$single_person_population <- NULL
    f$population$table$SandwichSE[3:4] <- 1
    f <- unserialize(serialize(f, NULL))
    expect_true(all(is.na(summary(f)$population$table$SandwichSE[3:4])))
    tb <- tidy(f, component = "population", se_type = "sandwich")
    expect_identical(tb$inference_reason[3:4], rep("single_person_regression", 2))
    expect_true(all(is.na(tb$sandwich.se[3:4])) && all(is.finite(tb$estimate)))
    expect_true(is.finite(mfrm_group_contrasts(f, "G", "X", 1, "A", se_type = "sandwich")$SE[1]))
  }
})
