# Full predictor, two raters per speaker. No ability distribution is fitted.
cache426<-Sys.getenv("BIAS_CACHE",unset=tempdir())
Rcpp::sourceCpp("score.cpp",cacheDir=cache426,env=environment())
targets<-c("Gap","A","B","C",paste0("Step",1:8))
L<-matrix(0,12,14,dimnames=list(targets,NULL))
L[1,1:2]<-c(-1,1);L[2:4,6:7]<-contr.sum(3);L[5:12,8:14]<-contr.sum(8)
unlog<-function(v){v[2:4]<-exp(v[2:4]);v}
unpack<-function(p)unlog(drop(L%*%p))
pack426<-function(x){
 i<-match(x$Person,sort(unique(x$Person)))
 r<-match(x$Rater,LETTERS[1:3])-1L
 t<-match(x$Task,paste0("T",1:4))-1L
 y<-x$Grade-1L
 stopifnot(!anyNA(c(i,r,t)),all(y%in%0:8),all(0:8%in%y),length(unique(r))==3,
           length(unique(t))==4,!anyDuplicated(paste(i,r,t)))
 n<-max(i);m<-nrow(x)/n/2
 stopifnot(m%in%c(2,4),all(tabulate(i)==2*m))
 o<-order(i,r,t)
 layout<-function(v)matrix(as.integer(v[o]),n,byrow=TRUE)
 a<-layout(r);b<-layout(t);w<-layout(y)
 stopifnot(all(a[,1]<a[,m+1]),all(a[,1:m]==a[,1]),all(a[,m+1:m]==a[,m+1]),
           all(b[,1:m]==b[,m+1:m]))
 des<-cbind(a[,c(1,m+1)],b[,1:m])
 pos<-split(seq_len(n),drop(des%*%5^(0:(ncol(des)-1))))
 d<-cbind(seq_len(n)-1L,des,w)
 list(n=n,groups=lapply(pos,function(j)d[j,,drop=FALSE]),extreme=sum(rowSums(w)%in%c(0,16*m)))
}
start426<-c(rep(0,7),seq(-1.75,1.25,.5))
scores<-function(z,p,mode){
 if(any(!is.finite(p)) || any(abs(c(p,-sum(p[8:14])))>10) ||
    max(abs(c(p[6:7],sum(p[6:7]))))>3)stop("parameter safeguard")
 s<-score426(p,z$groups,z$n,mode)
 if(any(!is.finite(s)))stop("nonfinite score")
 s
}
jac426<-function(f,p,central=FALSE){
 h<-if(central) 1e-5 else 1e-6; I<-diag(h,14); base<-f(p)
 vapply(1:14,function(j)if(central)(f(p+I[,j])-f(p-I[,j]))/(2*h) else
               (f(p+I[,j])-base)/h,numeric(14))
}
root426<-function(z,mode=-1,p=start426,anchor=NULL,central=FALSE){
 f<-function(q)colMeans(scores(z,q,mode))
 if(mode>0&&!is.null(anchor)){
  # Only use the approximate derivative during iteration, never for inference.
  B<-anchor
  for(i in 1:15){
   val<-f(p)
   if(max(abs(val))<1e-9)break
   p<-p-drop(solve(B,val))
   if(i%%6L==0L)B<-jac426(f,p)
  }
 }else{
  res<-nleqslv::nleqslv(p,f,method="Broyden",global="dbldog",
               control=list(ftol=1e-10,xtol=1e-11,stepmax=1,maxit=80))
  p<-res$x;i<-res$nfcnt
 }
 s<-scores(z,p,mode)
 residual<-max(abs(colMeans(s)))
 if(residual>1e-7)stop("profile equation residual")
 J<-jac426(f,p,central)
 if(!is.finite(rcond(J))||rcond(J)<1e-8)stop("singular derivative")
 inv<-solve(J);n<-z$n
 if(n<=14||qr(s)$rank<14)stop("insufficient score rank")
 influence<-s%*%t(inv)/n
 V<-crossprod(influence)*n/(n-14)
 se<-sqrt(diag(L%*%V%*%t(L)))
 if(any(!is.finite(se)|se<=0))stop("unavailable SE")
 b<-drop(L%*%p)
 interval<-function(a)unlog(b+a*se)
 t1<-qt(1-.05/2,n-1);t2<-qt(1-.05/24,n-1)
 list(p=p,J=J,V=V,n=n,iterations=i,maxerr=residual,condition=rcond(J),
      estimate=interval(0),se=se*c(1,exp(b[2:4]),rep(1,8)),
      lower=interval(-t1),upper=interval(t1),simlo=interval(-t2),simhi=interval(t2))
}
