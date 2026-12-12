# Rscript simulate.R number_of_replications workers output_directory
args <- commandArgs(TRUE)
B <- as.integer(args[1])
workers <- as.integer(args[2])
out <- args[3]
stopifnot(B >= 1, B <= 1000, workers >= 1, length(args) == 3L)
dir.create(out, recursive = TRUE, showWarnings = FALSE)
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
core <- file.path(dirname(normalizePath(script)), "calibrate.R")
source(core)
signature <- list(code=unname(tools::md5sum(c(script,core))), R=R.version.string,
  versions=sapply(c("mfrmr","mirt","eRm","TAM"), function(p) as.character(packageVersion(p))))
run <- function(ids) {
  dest <- file.path(out, sprintf("block-%04d-%04d.rds",min(ids),max(ids)))
  if (file.exists(dest)) {
    s <- readRDS(dest)
    stopifnot(identical(s$signature,signature),identical(s$ids,ids),nrow(s$fit)==16*length(ids))
    return(NULL)
  }
  elapsed <- system.time({
    results <- list()
    for (id in ids) for (m in models) {
      data <- draw(id,m)
      for (n in c(150L,500L)) for (method in if (m %in% c("2PL","GPCM")) "MML" else c("CML","MML")) {
        results[[length(results)+1L]] <- trial(id, data[1:n,], m, method)
      }
    }
    bind <- function(k) do.call(rbind, lapply(results, "[[", k))
    block <- list(signature=signature, ids=ids, fit=bind("fit"), ci=bind("ci"))
    stopifnot(nrow(block$fit)==16*length(ids), nrow(block$ci)==56*length(ids))
    saveRDS(block,paste0(dest,".part"))
    stopifnot(file.rename(paste0(dest,".part"),dest))
  })
  c(pid=Sys.getpid(),first=ids[1],elapsed=unname(elapsed["elapsed"]))
}
ids <- seq_len(B)
blocks <- split(ids,(ids-1L)%/%10L)
print(signature)
print(Sys.getenv(c("OMP_NUM_THREADS","VECLIB_MAXIMUM_THREADS","OPENBLAS_NUM_THREADS")))
if (workers == 1) {
  print(lapply(blocks,run))
} else {
  cl <- parallel::makeCluster(workers)
  parallel::clusterExport(cl, c("core","out","signature","run"))
  print(parallel::clusterEvalQ(cl, {
    source(core)
    c(pid=Sys.getpid(), blas=as.integer(Sys.getenv("VECLIB_MAXIMUM_THREADS")), omp=as.integer(Sys.getenv("OMP_NUM_THREADS")))
  }))
  print(parallel::parLapplyLB(cl, blocks, run,chunk.size=1L))
  parallel::stopCluster(cl)
}
print(sessionInfo())
