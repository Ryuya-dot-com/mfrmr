# Check the installed package against the exact supplied archive.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 3L)
archive <- args[[1L]]
sha <- args[[2L]]
dest <- args[[3L]]
lib <- .libPaths()[1L]
stopifnot(nzchar(Sys.getenv("R_LIBS")), digest::digest(file = archive, algo = "sha256") == sha)
library(mfrmr, lib.loc = lib)
stopifnot(packageVersion("mfrmr") == "0.4.27", length(getNamespaceExports("mfrmr")) == 47L,
          normalizePath(find.package("mfrmr")) == normalizePath(file.path(lib, "mfrmr")))
set.seed(424L)
results <- list()
check <- function(test, actual, expected = TRUE, severity = "block") {
  stopifnot(length(actual) == 1L, length(expected) == 1L, !test %in% names(results))
  results[[test]] <<- data.frame(Check = test, Expected = expected, Observed = actual,
    Result = if (isTRUE(actual == expected)) "pass" else severity,
    R = as.character(getRversion()), Platform = R.version$platform, SourceSHA256 = sha)
}
both <- function(lower, upper) is.finite(lower) & is.finite(upper)
ability <- function(f) {
  z <- confint(f, component = "person")
  both(z[, 1], z[, 2])
}
fair <- function(f) fair_average_table(f, reference_plan = ref, fair_se = TRUE)$reference_scores
fair_ok <- function(f) {
  z <- fair(f)
  both(z$Lower, z$Upper)
}
precision <- function(f, label, n, reason = NULL) {
  check(paste0(label, "/ability"), sum(ability(f)), n)
  z <- fair(f)
  check(paste0(label, "/fair"), sum(both(z$Lower, z$Upper)), n)
  if (!is.null(reason)) {
    ci <- confint(f, component = "person")
    check(paste0(label, "/reasons"),
          length(attr(ci, "reason_code")) == nrow(ci) &&
          all(grepl(reason, attr(ci, "reason_code"), fixed = TRUE)) &&
          all(grepl(reason, z$InferenceReason, fixed = TRUE)))
  }
}
d <- load_mfrmr_data("example_core")
fs <- c("Rater", "Criterion")
p <- d[c("Person", fs)]
ref <- unique(d[fs])
n <- length(unique(d$Person))
stopifnot(n == 48L, nrow(p) == 768L)
rec <- list(plan = p, rater = "Rater", dependence = "independent", missing = "none", sharing = "random")
fit <- function(data = d, records = rec, ...) fit_mfrm(data, "Person", fs, "Score", rating_records = records, ...)
base <- fit()
check("complete/status", base$person_intervals$status, "conditional")
precision(base, "complete", n)
unknown <- fit(records = NULL)
check("unspecified/status", unknown$person_intervals$status, "review")
precision(unknown, "unspecified", n)
check("unspecified/no-change", identical(confint(base, component = "person"), confint(unknown, component = "person")) &&
        identical(fair(base)$Estimate, fair(unknown)$Estimate))

# The same assignment gap has different implications under different declarations.
drop <- which(d$Score == 1)[1L]
x <- d[-drop, ]
precision(fit(x, modifyList(rec, list(missing = "random"))), "random-loss", n)
precision(fit(x), "inconsistent-roster", 0L, "missing_record_conflict")
loss <- modifyList(rec, list(missing = "score"))
lost <- fit(x, loss)
precision(lost, "score-loss", 0L, "score_dependent_missing")
check("score-loss/point-estimates", sum(is.finite(fair(lost)$Estimate) & fair(lost)$Status == "descriptive_only"), n)
check("score-loss/calibration", !lost$readiness$ready &&
      "score_dependent_missing" %in% lost$readiness$reason_codes && all(is.na(confint(lost))))
check("score-loss/precision", all(is.na(tidy(lost)$std.error)) && all(is.na(lost$population$table$ModelSE)))
withheld <- function(expr) tryCatch({force(expr); FALSE}, mfrm_selection_withheld = function(e) TRUE)
check("score-loss/contrast", withheld(mfrm_contrasts(lost, list(ab = c(R01=1, R02=-1)), "Rater")))
check("score-loss/anchor", withheld(make_anchor_table(lost)) && withheld(make_anchor_table(lost, readiness_policy="review")))
no_data <- fit(subset(d, Person != "P001"), modifyList(rec, list(missing = "random")))
tab <- no_data$person_intervals$by_person
check("no-data/roster", nrow(tab) == n && tab$InferenceReason[tab$Person == "P001"] == "no_usable_ratings")
precision(no_data, "no-data/others", n - 1L)

# Restrict the loss of precision to the right estimand, record set and person.
halo <- modifyList(rec, list(dependence = "halo"))
f <- fit(records = halo)
precision(f, "halo/eap", 0L, "local_dependence")
precision(fit(records = halo, person_score = "WLE"), "halo/wle", 0L, "local_dependence")
# Halo affects shared calibration. A declared score-dependent loss with
# every planned mark present still holds only person precision.
personal <- fit(records = loss)
ci <- confint(f)
ci0 <- confint(base)
check("halo/facet-intervals-withheld", nrow(ci) == 8L && identical(dimnames(ci), dimnames(ci0)) &&
      all(is.na(ci)) && identical(attr(ci, "reason_code"), "local_dependence") &&
      all(is.finite(ci0)) && identical(confint(personal), ci0))
check("halo/point-estimates-unchanged", identical(f$person$Estimate, base$person$Estimate) &&
        identical(fair(f)$Estimate, fair(base)$Estimate))
check("halo/diagnostics", identical(diagnose_mfrm(f)$person_intervals, f$person_intervals))
check("halo/refit", identical(update(f)$person_intervals, f$person_intervals))
check("halo/serialized", sum(ability(unserialize(serialize(f, NULL)))), 0L)
for (type in c("wle", "eap")) {
  z <- predict(f, type = type)
  check(paste0("halo/", type, "-predict"), all(is.finite(z$Estimate) & is.na(z$SE) & grepl("local_dependence", z$Status)))
}
tt <- tidy(f, "persons")
tt0 <- tidy(base, "persons")
uncertainty <- c("std.error", "real.se", "wle.se", "interval.se", "conf.low", "conf.high")
check("halo/tidy", nrow(tt) == n && identical(tt[c("term", "estimate")], tt0[c("term", "estimate")]) &&
      all(is.na(tt[uncertainty])) && all(is.finite(as.matrix(tt0[uncertainty]))) &&
      all(tt$inference_status == "unavailable" & tt$person_interval_status == "withheld" &
          tt$inference_reason == "Review: local_dependence"))
check("halo/shrinkage", all(is.na(suppressWarnings(apply_empirical_bayes_shrinkage(f, shrink_person = TRUE))$person$ShrunkSE)))
regression <- function(records) fit(records = records, population_formula = ~ Group,
                                    person_data = unique(d[c("Person", "Group")]))
reg <- regression(halo)
reg_person <- regression(loss)
reg_base <- regression(rec)
nd <- transform(d[1:2, ], Person = c("P001", "new"))
held_prediction <- function(z, control) {
  length(z$fit) == 2L && identical(z$fit, control$fit) && all(is.finite(z$fit)) &&
    identical(z$inference_reason, rep("local_dependence", 2L)) &&
    length(z$se.fit) == 2L && all(is.na(z$se.fit)) &&
    length(control$se.fit) == 2L && all(is.finite(control$se.fit))
}
for (type in c("response", "link")) {
  mixed <- function(obj) suppressMessages(predict(obj, nd, type = type, se.fit = TRUE,
                                                 population_reference = d[1L, "Group", drop = FALSE]))
  given <- function(obj) predict(obj, nd, type = type, se.fit = TRUE, theta = 0)
  pred <- mixed(reg_person)
  check(paste0("regression/", type, "-person-vs-population"),
        held_prediction(mixed(reg), mixed(reg_base)) &&
        identical(is.finite(pred$se.fit), c(FALSE, TRUE)) && is.na(pred$se.fit[1]) &&
        identical(pred$inference_reason, c("score_dependent_missing", "")))
  check(paste0("regression/", type, "-given-theta"), held_prediction(given(reg), given(reg_base)) &&
        identical(given(reg_person)$se.fit, given(reg_base)$se.fit))
}
fixed <- fit(anchors = data.frame(Facet = "Person", Level = "P001", Anchor = 0))
z <- fair(fixed)
check("anchor/own-reason", z$InferenceReason[z$Person == "P001"] == "fixed_by_design" &&
        is.finite(z$Estimate[z$Person == "P001"]) && is.na(z$Lower[z$Person == "P001"]))
precision(fixed, "anchor/others", n - 1L)
adaptive <- fit(control = list(mml_integration = "adaptive", quad_points = 5L))
pending <- adaptive$person_quadrature_check$blocked
check("integration/eap-by-id", any(pending) && any(!pending) &&
        identical(unname(ability(adaptive)), !unname(pending)) && identical(unname(fair_ok(adaptive)), !unname(pending)))
precision(fit(control = list(mml_integration = "adaptive", quad_points = 5L), person_score = "WLE"),
          "integration/wle", n)

# Original 0.4.24 score-selection counterexample, including first ratings lost elsewhere.
index <- as.integer(sub("P", "", d$Person)) %% 4L
first <- d$Rater == sprintf("R%02d", index + 1L)
extra <- d$Rater == sprintf("R%02d", (index + 1L) %% 4L + 1L)
total <- tapply(d$Score[first], d$Person[first], sum)[d$Person]
keep <- first | (total <= 8 & extra & d$Criterion %in% c("Content", "Organization"))
plan <- transform(p[keep, ], Initial = first[keep], Selected = total[keep] <= 8)
route <- modifyList(rec, list(sharing = "score", cutoff = 8))
route$plan <- plan[rev(seq_len(nrow(plan))), ]
precision(fit(d[keep, ], route), "reread/retained", n)
quota <- route
quota$sharing <- "quota"
quota$cutoff <- NULL
q <- fit(d[keep, ], quota)
check("quota/unknown-rule", q$person_intervals$status == "review" && "selection_rule_unverified" %in% q$person_intervals$reason_codes)
precision(q, "quota/review", n)
incomplete <- d[keep & !(first & total <= 6), ]
route$missing <- "random"
a <- fit(incomplete, route)
precision(a, "reread/lost", 0L, "initial_ratings_unavailable")
route$cutoff <- 7
b <- fit(incomplete, route)
check("reread/conflict-despite-loss", all(c("initial_ratings_unavailable", "selection_rule_conflict") %in% b$person_intervals$hold_codes) &&
        !"selection_rule_conflict" %in% a$person_intervals$hold_codes)
precision(b, "reread/wrong-cutoff", 0L, "selection_rule_conflict")

# Frozen parameters carry a shared calibration hold. Incoming copies are local.
wave <- transform(subset(d, Person %in% c("P001", "P002")), Person = paste0("new-", Person))
bundle <- function(z) unserialize(serialize(mfrm_calibration_bundle(z, "audit"), NULL))
batch <- score_mfrm_bundle(bundle(f), wave, "Rater", list(logit = 0))
check("frozen/shared", all(is.finite(batch$scores$Estimate) & is.na(batch$scores$SE) & is.na(batch$scores$Category)) &&
        all(!batch$influence$Comparable & is.na(batch$influence$DecisionChanged)))
check("frozen/report", grepl("local_dependence", render_mfrm_report(batch), fixed = TRUE))
clean <- bundle(base)
z <- score_mfrm_bundle(clean, wave, cut_scores = list(logit = 0))$scores
dup <- suppressWarnings(score_mfrm_bundle(clean, rbind(wave, wave[1, ]), cut_scores = list(logit = 0)))$scores
check("frozen/individual-repeat", identical(dup[2, ], z[2, ]) &&
        dup$Status[1] == "repeated_rating_cells_require_review" && all(is.na(dup[1, c("Estimate", "SE", "Category")])))
plot_p <- plot(f, "persons")
check("plots/person", all(is.finite(plot_p$data$FairM) & is.na(plot_p$data$Low) & is.na(plot_p$data$High)))
for (type in c("persons", "wright")) {
  fig <- if (type == "persons") plot_p else plot(f, "wright", person_display = "dots")
  check(paste0("plots/", type, "-notice"), any(grepl("local_dependence", attr(fig, "mfrm_notes", exact = TRUE))))
}
path <- plot(f, "pathway")$data
path0 <- plot(base, "pathway")$data
bars <- c("ModelSE", "RealSE", "SandwichSE", "Low", "High")
check("plots/pathway-facets", nrow(path) == 8L && all(is.na(path[bars])) &&
      all(is.finite(as.matrix(path0[bars]))) &&
      identical(path[setdiff(names(path), bars)], path0[setdiff(names(path0), bars)]) &&
      identical(plot(personal, "pathway")$data, path0))
out <- export_facets_tables(f, format = "list")[[1L]]
out0 <- export_facets_tables(base, format = "list")[[1L]]
out_person <- export_facets_tables(personal, format = "list")[[1L]]
i <- out$Facet == "Person"
se_cols <- c("Model S.E.", "Real S.E.")
keys <- c("Facet", "Element", "Measure")
check("export/scope", sum(i) == n && sum(!i) == 8L && identical(out[keys], out0[keys]) &&
      all(is.na(out[se_cols])) && all(out$Reason == "local_dependence") &&
      all(is.finite(as.matrix(out0[se_cols]))) && identical(out_person[!i, ], out0[!i, ]) &&
      all(is.na(out_person[i, se_cols])) && all(out_person$Reason[i] == "score_dependent_missing"))
forecast <- function(z) classification_table(z, unique(d[d$Rater == "R01", fs]), list(logit = 0), list(category_sum = 6), theta = 0)
cf <- forecast(f)
cf0 <- forecast(base)$table
scope <- c("SourceRecordStatus", "SourceRecordHold")
check("hypothetical-plan/conditional", nrow(cf$table) == 2L &&
      identical(cf$table[setdiff(names(cf$table), scope)], cf0[setdiff(names(cf0), scope)]) &&
      all(cf$table$SourceRecordStatus == "withheld" & cf$table$SourceRecordHold == "local_dependence") &&
      all(cf0$SourceRecordStatus == "conditional" & cf0$SourceRecordHold == "") &&
      identical(cf$source$person_record_hold, "local_dependence"))

# Positive and negative controls for the three workflow engines on identical retained rows.
d$Wave <- 1L + (as.integer(factor(d$Person)) + as.integer(factor(d$Criterion))) %% 2L
x <- d[-drop, ]
workflow <- function(records) mfrm_analysis(x, "Person", fs, "Score", testlet = "Rater", occasion = "Wave",
  cut_scores = list(fair = 2.5), measure = list(rating_records = records))
for (mechanism in c("random", "score")) {
  expected <- if (mechanism == "score") 0L else n
  w <- workflow(modifyList(rec, list(missing = mechanism)))
  label <- paste0("workflow-", mechanism, "/")
  check(paste0(label, "main"), sum(ability(w)), expected)
  check(paste0(label, "main-fair"), sum(fair_ok(w$fit)), expected)
  decisions <- summary(w)$decisions
  check(paste0(label, "interval-count"), decisions$ModelIntervalCount, expected)
  check(paste0(label, "probability-count"), decisions$Available_ModelSE, expected)
  if (mechanism == "score") {
    check("workflow-score/report", grepl("score_dependent_missing", render_mfrm_report(w), fixed = TRUE))
    w <- unserialize(serialize(w, NULL))
  }
  for (engine in c("drift", "testlet")) {
    z <- w[[engine]]
    if (is.null(z)) {
      check(paste0(label, engine), expected == 0L &&
             any(grepl("score_dependent_missing", w[[paste0(engine, "_reason")]], fixed = TRUE)))
      next
    }
    tab <- tidy(z, "persons")
    check(paste0(label, engine), sum(both(tab$conf.low, tab$conf.high)), expected)
    if (engine == "drift") {
      check(paste0(label, "drift-prediction"), sum(is.finite(predict(z)$ThetaPSD)), expected)
    } else {
      pt <- predict(z, type = "person")
      check(paste0(label, "testlet-fair"), sum(both(pt$FairLower, pt$FairUpper)), expected)
      pr <- predict(z, type = "decision", cut_scores = list(logit = 0))
      check(paste0(label, "testlet-probability"), sum(is.finite(pr$PassProb)), expected)
      sc <- score_mfrm_bundle(bundle(z), wave, cut_scores = list(logit = 0))$scores
      check(paste0(label, "testlet-frozen"), sum(is.finite(sc$SE) & !is.na(sc$Category)), if (expected) 2L else 0L)
    }
  }
}
# Reuse a fit, remeasure and attach the same roster via a second entry point.
w0 <- mfrm_analysis(x, "Person", fs, "Score", measure = list(rating_records = loss))
check("remeasure/unchanged", sum(ability(step_mfrm_measure(w0))), 0L)
warnings <- character()
w1 <- withCallingHandlers(step_mfrm_measure(w0, rating_records = list(sharing = "random")),
  warning = function(e) { warnings <<- c(warnings, conditionMessage(e)); invokeRestart("muffleWarning") })
check("remeasure/partial-silent-release", sum(ability(w1)), 0L, "review")

attach_plan <- function(plan) mfrm_workflow(d, "Person", fs, "Score", fit = base, expected_design = plan)
double_plan <- function(plan) mfrm_analysis(d, "Person", fs, "Score", expected_design = plan, measure = list(rating_records = rec))
roster_error <- function(expr) tryCatch(expr, error = function(e) {
  if (!grepl("single assignment roster", conditionMessage(e), fixed = TRUE)) stop(e)
  NULL
})
check("attach/same", sum(ability(attach_plan(p))), n)
check("dual-plan/same", sum(ability(double_plan(p))), n)
check("dual-plan/conflict-refused", is.null(roster_error(double_plan(p[-1, ]))))
conflict <- roster_error(attach_plan(p[-1, ]))
if (!is.null(conflict)) stopifnot(conflict$planned_coverage$UnexpectedObservedCells == 1L)
check("attach/conflict", if (is.null(conflict)) 0L else sum(ability(conflict)), 0L)
reverse_plan <- p[rev(seq_len(nrow(p))), ]
reordered <- roster_error(double_plan(reverse_plan))
check("dual-plan/reordered", if (is.null(reordered)) 0L else sum(ability(reordered)), n, "review")

# A single explicit selection flag already contradicts the absence of extra readings.
for (field in c("Initial", "Selected", "both")) {
  none <- modifyList(rec, list(sharing = "none"))
  if (field != "Selected") none$plan$Initial <- p$Rater == "R01"
  if (field != "Initial") none$plan$Selected <- TRUE
  z <- fit(records = none)
  check(paste0("no-sharing/", field), sum(ability(z)), 0L, "review")
}

report <- do.call(rbind, results)
write.csv(report, dest, row.names = FALSE)
print(table(report$Result))
print(report[report$Result != "pass", 1:4], row.names = FALSE)
if (nrow(report) != 96L || any(report$Result != "pass")) quit(status = 1L)
