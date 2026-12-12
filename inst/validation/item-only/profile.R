# Exploratory follow-up, selected after inspecting the Wald coverage results.
# Rscript profile.R path/to/blocks workers
args <- commandArgs(TRUE)
out <- args[1]
dest <- file.path(dirname(out), "profile")
dir.create(dest, showWarnings=FALSE)
script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value=TRUE))
core <- file.path(dirname(normalizePath(script)), "calibrate.R")
files <- list.files(out,pattern="^block-[0-9]+-[0-9]+[.]rds$",full.names=TRUE)
job <- function(path) {
  to <- file.path(dest,basename(path))
  block <- readRDS(path)
  x <- subset(block$ci, n==150 & model=="2PL" & target=="facets.Item:I1")
  if (file.exists(to)) {
    old <- readRDS(to)
    stopifnot(identical(old[names(x)],x))
    return(NULL)
  }
  x$profileLower <- x$profileUpper <- NA_real_
  x$reason <- "original fit unavailable"
  for (i in which(is.finite(x$lower) & is.finite(x$upper))) {
    # Original fits are not stored. Verify the regenerated fit against the saved interval.
    f <- calibrate(draw(x$id[i],"2PL")[1:150,],"2PL","MML")
    w <- confint(f, parm="Item:I1")
    stopifnot(f$readiness$ready, max(abs(c(w)-c(x$lower[i],x$upper[i])))<1e-6)
    msg <- character()
    p <- withCallingHandlers(confint(f,parm="Item:I1",se_type="profile"), warning=function(w) {
      msg <<- c(msg, conditionMessage(w))
      invokeRestart("muffleWarning")
    })
    x$profileLower[i] <- p[1]
    x$profileUpper[i] <- p[2]
    x$reason[i] <- paste(msg,collapse=" / ")
  }
  saveRDS(x,paste0(to,".part"))
  stopifnot(file.rename(paste0(to,".part"),to))
  NULL
}
cl <- parallel::makeCluster(as.integer(args[2]))
parallel::clusterExport(cl,c("core","dest","job"))
print(parallel::clusterEvalQ(cl,{source(core); c(pid=Sys.getpid(),threads=Sys.getenv("OMP_NUM_THREADS"))}))
invisible(parallel::parLapplyLB(cl,files,job,chunk.size=1L))
parallel::stopCluster(cl)
x <- do.call(rbind,lapply(file.path(dest,basename(files)),readRDS))
stopifnot(identical(x$id,1:1000))
write.csv(x,file.path(dirname(out),"profile.csv"),row.names=FALSE)
report <- function(l,u) {
  provided <- is.finite(l) & is.finite(u) & l<=u
  covered <- provided & x$truth>=l & x$truth<=u
  w <- u[provided]-l[provided]
  p <- mean(covered[provided])
  q <- mean(covered)
  print(c(planned=length(l), finite=sum(provided), covered=sum(covered),
    conditional=p, conditionalMCSE=sqrt(p*(1-p)/sum(provided)),
    overall=q, overallMCSE=sqrt(q*(1-q)/length(l)),
    meanWidth=mean(w), widthMCSE=sd(w)/sqrt(length(w)), medianWidth=median(w)))
  list(provided=provided,covered=covered)
}
wald <- report(x$lower,x$upper)
profile <- report(x$profileLower,x$profileUpper)
both <- wald$provided & profile$provided
print(table(is.finite(x$profileLower),is.finite(x$profileUpper)))
print(table(wald$covered[both],profile$covered[both]))
delta <- profile$covered - wald$covered
print(c(difference=mean(delta), pairedMCSE=sd(delta)/sqrt(length(delta))))
print(table(x$reason))
