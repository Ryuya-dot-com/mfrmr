# The two input files were saved on macOS arm64 using the shipped synthetic
# example_core ratings. The expected WLE and SE came from predict() on the fit.
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 2L)
checked <- normalizePath(args[1L], winslash = "/", mustWork = TRUE)
.libPaths(c(checked, .libPaths()))
library(mfrmr)
stopifnot(identical(normalizePath(find.package("mfrmr"), winslash = "/"),
                    file.path(checked, "mfrmr")))

fixture <- ".github/fixtures/fixed-calibration"
bundle <- readRDS(file.path(fixture, "calibration.rds"))
mac <- readRDS(file.path(fixture, "acceptance.rds"))
batch <- score_mfrm_bundle(bundle, mac$wave)
scoring_fields <- c("scoring_R", "scoring_mfrmr", "scores_sha256")
fixed_fields <- setdiff(names(mac$manifest), scoring_fields)
stopifnot(identical(batch$manifest[fixed_fields], mac$manifest[fixed_fields]),
          identical(batch$scores$Person, mac$scores$Person),
          identical(batch$scores$Status, mac$scores$Status),
          all(abs(batch$scores$Estimate - mac$scores$Estimate) <= 1e-6),
          all(abs(batch$scores$SE - mac$scores$SE) <= 1e-6),
          identical(batch$manifest[["scoring_R"]], as.character(getRversion())),
          identical(batch$manifest[["scoring_mfrmr"]], as.character(packageVersion("mfrmr"))))

out <- args[2L]
dir.create(out, recursive = TRUE, showWarnings = FALSE)
report <- render_mfrm_report(batch, format = "html", file = file.path(out, "scoring-report.html"))
fields <- c("bundle_version", "bundle_sha256", "scoring_input_sha256", "scoring_retained_sha256", scoring_fields)
entries <- paste0("<td>", fields, "</td><td>", batch$manifest[fields], "</td>")
stopifnot(all(vapply(entries, grepl, logical(1), x = report, fixed = TRUE)))
write.csv(batch$scores, file.path(out, "scores.csv"), row.names = FALSE)
write.csv(data.frame(Field = names(batch$manifest), Value = unname(batch$manifest)),
          file.path(out, "manifest.csv"), row.names = FALSE)
print(batch$scores, digits = 10)
cat("Fixed calibration replay passed on", R.version$platform, "with R",
    batch$manifest[["scoring_R"]], "and mfrmr", batch$manifest[["scoring_mfrmr"]], "\n")
