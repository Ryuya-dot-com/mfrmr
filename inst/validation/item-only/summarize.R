# Rscript summarize.R output_directory
out <- commandArgs(TRUE)[1L]
files <- list.files(out,pattern="^block-[0-9]+-[0-9]+[.]rds$",full.names=TRUE)
blocks <- lapply(files,readRDS)
stopifnot(length(blocks)>0, all(vapply(blocks,function(b)
  identical(b$signature,blocks[[1]]$signature),logical(1))))
f <- do.call(rbind,lapply(blocks, "[[", "fit"))
ci <- do.call(rbind,lapply(blocks, "[[", "ci"))
keys <- c("id","n","model","method")
stopifnot(nrow(f)==16000, !anyDuplicated(f[keys]), nrow(ci)==56000,
          !anyDuplicated(ci[c(keys,"target")]),all(f$seed==4262000L+f$id))
ci <- merge(ci,f[c(keys,"converged","ready","status")],by=keys)
stopifnot(nrow(ci)==56000)
by_condition <- function(d, group, fun) {
  ans <- lapply(split(d, d[group], drop=TRUE),function(r){
    stopifnot(identical(sort(r$id),seq_len(1000L)))
    cbind(r[1,group,drop=FALSE], fun(r))
  })
  do.call(rbind,ans)
}
mean_se <- function(v) if(length(v)>1) sd(v)/sqrt(length(v)) else NA_real_
rate_se <- function(p,n) if(n>0) sqrt(p*(1-p)/n) else NA_real_
coverage <- by_condition(ci,c("model","method","n","target"),function(x){
  ok <- is.finite(x$lower) & is.finite(x$upper) & x$lower<=x$upper
  width <- x$upper[ok]-x$lower[ok]
  hits <- sum(x$lower[ok]<=x$truth[ok] & x$truth[ok]<=x$upper[ok])
  n <- nrow(x)
  k <- sum(ok)
  p <- if(k>0) hits/k else NA_real_
  e <- x$estimate[ok]-x$truth[ok]
  data.frame(truth=x$truth[1], planned=n, converged=sum(x$converged), ready=sum(x$ready),
    finite=k, covered=hits, availability=k/n, availabilityMCSE=rate_se(k/n,n),
    conditional=p, conditionalMCSE=rate_se(p,k), coveredPerPlanned=hits/n,
    overallMCSE=rate_se(hits/n,n), meanWidth=mean(width), widthMCSE=mean_se(width),
    medianWidth=median(width), bias=mean(e), RMSE=sqrt(mean(e^2)),
    flag=abs(p-.95)>2*rate_se(p,k))
})
agreement <- by_condition(f,c("model","method","n"), function(x){
  r <- x[x$id<=200L,]
  both <- r$check %in% c("match","flag")
  peak <- function(col) if(any(is.finite(col[both]))) max(col[both],na.rm=TRUE) else NA_real_
  data.frame(planned=nrow(r), unavailable=sum(!r$ready), missingCategory=sum(r$check=="category absent"),
    other=sum(!both & r$ready & r$check!="category absent"), compared=sum(both),
    matched=sum(r$check=="match"), flagged=sum(r$check=="flag"),
    maxLocation=peak(r$b), maxThreshold=peak(r$threshold), maxSlope=peak(r$a),
    maxEAP=peak(r$EAP), maxLogLik=peak(r$ll))
})
stopifnot(nrow(coverage)==56L, nrow(agreement)==16L,
          all(with(agreement,planned==unavailable+missingCategory+other+compared)))
for (name in c("coverage","agreement"))
  write.csv(get(name),file.path(dirname(out),paste0(name,".csv")),row.names=FALSE)
write.csv(f[f$check!="match" & f$id<=200L | !f$ready,],file.path(dirname(out),"exceptions.csv"),row.names=FALSE)
print(blocks[[1]]$signature)
print(agreement,row.names=FALSE,digits=5)
print(with(f,table(model,n,ready)))
print(subset(coverage,flag,select=c(model,method,n,target,finite,covered,conditional,conditionalMCSE,meanWidth)),
      row.names=FALSE,digits=5)
