library(mfrmr, lib.loc = .libPaths()[1L])
has_viewer <- "mfrmr_viewer" %in% getNamespaceExports("mfrmr")
stopifnot(packageVersion("mfrmr") == "0.4.26", has_viewer == FALSE)
loaded <- "shiny" %in% loadedNamespaces()
stopifnot(!loaded)
if (has_viewer) {
  stopifnot(requireNamespace("shiny", quietly = TRUE),
            packageVersion("shiny") >= "1.7.0",
            inherits(mfrmr::mfrmr_viewer(run = FALSE), "shiny.appobj"))
}
write.csv(data.frame(Version = as.character(packageVersion("mfrmr")),
                     ViewerExported = has_viewer, ShinyOnLoad = loaded,
                     Shiny = if (has_viewer) as.character(packageVersion("shiny")) else NA_character_,
                     SHA256 = Sys.getenv("ARCHIVE_SHA")), commandArgs(TRUE)[1L], row.names = FALSE)
