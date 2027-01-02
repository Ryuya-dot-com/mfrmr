# Run the second part of the routine suite on the package that R CMD check
# installed. Read the test sources from the very same archive. A second
# argument is accepted only for local checks with a separate library.
args <- commandArgs(TRUE)
stopifnot(length(args) %in% 1:2)
root <- normalizePath(args[1L], winslash = "/", mustWork = TRUE)
local <- length(args) == 2L
lib <- normalizePath(if (local) args[2L] else file.path(root, "check/mfrmr.Rcheck"),
                     winslash = "/", mustWork = TRUE)
out <- file.path(root, "integration")
archive <- list.files(root, pattern = "^mfrmr_[0-9.]+[.]tar[.]gz$", full.names = TRUE)
stopifnot(length(archive) == 1L, !dir.exists(out))
hash <- digest::digest(file = archive, algo = "sha256")
if (!local) {
  receipt <- readRDS(file.path(root, "release-check-receipt.rds"))
  stopifnot(isTRUE(receipt$CheckComplete), receipt$Errors == 0L, receipt$Warnings == 0L,
            identical(hash, receipt$SourceTarballSHA256),
            identical(receipt$CheckLogSHA256,
                      digest::digest(file = file.path(lib, "00check.log"), algo = "sha256")))
}
src <- tempfile("integration-")
dir.create(src)
utils::untar(archive, exdir = src)
package <- file.path(src, "mfrmr")
version <- read.dcf(file.path(package, "DESCRIPTION"))[1, "Version"]
stopifnot(packageVersion("mfrmr", lib.loc = lib) == version)
# R_LIBS must be visible to testthat's worker processes as well.
Sys.setenv(R_LIBS = paste(unique(c(lib, .libPaths())), collapse = .Platform$path.sep),
           MFRMR_TEST_LIBRARY = lib)
dir.create(out)
start <- proc.time()[["elapsed"]]
status <- system2(file.path(R.home("bin"), "Rscript"),
                  c("--vanilla", "scripts/run-regression.R", shQuote(package),
                    "integration", shQuote(out)))
seconds <- proc.time()[["elapsed"]] - start
stopifnot(status == 0L)
cases <- read.csv(file.path(out, "integration-results.csv"), na.strings = character())
stopifnot(nrow(cases) > 0, all(cases$failed == 0 & !cases$error), sum(cases$passed) > 0)
record <- data.frame(ArchiveSHA256 = hash, Version = unname(version),
                     Files = length(unique(cases$file)), Cases = nrow(cases),
                     Passed = sum(cases$passed), Warnings = sum(cases$warning),
                     Skipped = sum(cases$skipped), Seconds = seconds)
write.csv(record, file.path(out, "summary.csv"), row.names = FALSE)
print(record, row.names = FALSE)
