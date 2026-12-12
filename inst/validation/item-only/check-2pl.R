# Secondary numerical check for four fits where mirt stopped at the cycle limit.
# Run from the package root. The scheduled mirt comparisons remain unavailable.
source("inst/validation/item-only/calibrate.R")
direct <- function(X, step) {
  # Standard normal density on a regular grid; optimize intercepts and log slopes.
  # Use scores from posterior-weighted responses for the likelihood gradient.
  t <- seq(-9,9,by=step)
  w <- dnorm(t)*step
  calc <- function(par, what) {
    a <- exp(par[1:8])
    h <- outer(t,a) + rep(par[9:16],each=length(t))
    marginal <- exp(tcrossprod(X,h) - rep(rowSums(pmax(h,0)+log1p(exp(-abs(h)))),each=nrow(X)))
    marginal <- marginal * rep(w,each=nrow(X))
    mass <- rowSums(marginal)
    if (what=="value") return(-sum(log(mass)))
    post <- marginal/mass
    if (what=="EAP") return(drop(post %*% t))
    residual <- crossprod(post,X) - colSums(post)*plogis(h)
    -c(a*colSums(t*residual),colSums(residual))
  }
  start <- c(rep(0,8),qlogis(colMeans(X)))
  ans <- optim(start,function(x)calc(x,"value"),function(x)calc(x,"gradient"),
               method="BFGS",control=list(maxit=500,reltol=1e-14))
  stopifnot(ans$convergence==0)
  # Refine against the score equations when likelihood increments round to zero.
  x <- ans$par
  for (k in 1:2) {
    grad <- function(x) calc(x,"gradient")
    H <- optimHess(x,function(x)calc(x,"value"),grad)
    stopifnot(min(eigen(H,symmetric=TRUE,only.values=TRUE)$values)>0)
    x <- x - solve(H,grad(x))
  }
  a <- exp(x[1:8])
  list(a=a,z=matrix(-x[9:16]/a,ncol=1),ll=-calc(x,"value"),eap=calc(x,"EAP"),
       maxScore=max(abs(grad(x))))
}
results <- lapply(c(28,124,152,167),function(id){
  X <- draw(id,"2PL")[1:150,]
  ref <- direct(X, .025)
  fine <- direct(X, .0125)
  fit <- calibrate(X,"2PL","MML")
  stopifnot(fit$readiness$ready)
  c(id=id, maxSlope=max(fit$slopes$Estimate), maxSE=max(fit$slopes$ModelSE),
    score=fine$maxScore, gridChange=max(abs(unlist(ref)-unlist(fine))), discrepancy(fit,fine))
})
print(do.call(rbind,results),digits=6)
