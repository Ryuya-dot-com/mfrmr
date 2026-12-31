// Research estimator. Full-predictor GMFRM, paired raters on 2 or 4 tasks.
// G0 is the derivative of the category log weight evaluated at ability zero.
// The last level of each facet is minus the sum of the free coordinates.
#include <Rcpp.h>
#include <array>
#include <algorithm>
#include <cmath>
#include <vector>
using namespace Rcpp;
namespace bias {
constexpr int d=14;
using Vec=std::array<double,d>;
inline void add(Vec& x,const Vec& y,double a) {
    for(int j=0;j<d;++j) x[j]+=a*y[j];
}
inline void contrast(Vec& x,int start,int n,int level,double z) {
    if(level==n) for(int j=0;j<n;++j)x[start+j]-=z;
    else x[start+level]+=z;
}
struct Row {
    int r; double a, w[9]; Vec g[9]{};
    void init(int rr,int t,double aa,double pos,const double *cum){
        r=rr; a=aa;
        for(int y=0;y<=8;++y){
            double b=-a*(pos*y+cum[y]);
            w[y]=std::exp(b);
            contrast(g[y],0,2,r,-a*y);
            contrast(g[y],2,3,t,-a*y);
            contrast(g[y],5,2,r,b);
            for(int k=0;k<y;++k)contrast(g[y],7,7,k,-a);
        }
    }
};
// Tilt a product polynomial. At a given rater total conditional means are
// independent of ability; convolve log-weight derivatives at the same time.
struct Poly {
    double c[33]{}, p[33]{},mean=0, var=0;
    int m=0; double a; Vec g[33]{};
    void push(const Row& row){
        a=row.a;
        for(int i=m+8;i>=0;--i){
            Vec u{}; double b=0;
            for(int j=std::max(0,i-m);j<=std::min(i,8);++j){
                double z=c[i-j]*row.w[j];
                b+=z; add(u,g[i-j],row.w[j]);add(u,row.g[j],z);
            }
            g[i]=u;c[i]=b;
        }
        m+=8;
    }
    void init(){for(int i=0;i<=m;++i)for(auto& x:g[i])x/=c[i];}
    void tilt(double t){
        double z=std::exp(-std::abs(t)*a);
        double w=1,b=0,f=0,v=0;
        for(int j=0;j<=m;++j){
            int i=t>0?m-j:j;
            double u=c[i]*w; w*=z; p[i]=u;
            b+=u;f+=i*u;v+=i*i*u;
        }
        mean=f/b;var=v/b-mean*mean;
        for(int i=0;i<=m;++i)p[i]/=b;
    }
};
double ability(Poly *q,int h1,int h2){
    int m=q[0].m;
    double lo=-80,hi=80,t=0;
    for(int j=0;j<60;++j){
        double err=0,I=0;
        for(int r=0;r<2;++r){
            q[r].tilt(t);
            err+=q[r].a*(q[r].mean-(r==0?h1:h2));
            I+=q[r].a*q[r].a*q[r].var;
        }
        if(std::abs(err)<1e-11)return t;
        if(err>0)hi=t;else lo=t;
        double tn=t-err/I;
        t=(tn>lo && tn<hi && std::abs(tn-t)<5)?tn:
          (err>0?std::max((t+lo)*.5,t-2):std::min((t+hi)*.5,t+2));
    }
    stop("Unresolved person profile");
    return 0;
}
// Build the centering term m so u(y) = G0(y) - m(h). Analytic corrections
// use central moments of independent rater totals, with mixed terms included.
void center(Poly *q,const int *r,int h1,int h2,int mode,Vec& out,Vec& baseline){
    int m=q[0].m;
    if(h1+h2==0||h1+h2==2*m){
        add(out,q[0].g[h1],1);add(out,q[1].g[h2],1);baseline=out;
        return;
    }
    double t=ability(q,h1,h2), I=0,C=0,D=0,E=0;
    Vec J{},K{},L{},M{};
    for(int b=0;b<2;++b){
        const Poly& s=q[b]; double a=s.a;
        Vec mean{};
        for(int i=0;i<=m;++i)add(mean,s.g[i],s.p[i]);
        add(baseline,mean,1);
        contrast(out,5,2,r[b],t*a*(s.mean-(b==0?h1:h2)));
        if(mode>=0)continue;
        double v=s.var*a*a, c=0,d4=0,e5=0;
        Vec j{},k{},l{},z{};
        for(int i=0;i<=m;++i){
            double x=a*(i-s.mean),p=s.p[i]*x;
            Vec u=s.g[i];add(u,mean,-1);contrast(u,5,2,r[b],t*x);
            add(j,u,p);add(k,u,p*x);c+=p*x*x;
            if(mode==-2){
                add(l,u,p*x*x);add(z,u,p*x*x*x);
                d4+=p*x*x*x;e5+=p*x*x*x*x;
            }
        }
        I+=v;C+=c;add(J,j,1);add(K,k,1);
        if(mode==-2){
            D+=d4-3*v*v; E+=e5-10*v*c;
            add(L,l,1);add(L,j,-3*v);
            add(M,z,1);add(M,k,-6*v);add(M,j,-4*c);
        }
    }
    add(out,baseline,1);
    if(mode<0){
        add(K,J,-C/I);add(out,K,-.5/I);
        if(mode==-2){
            add(L,J,-D/I);add(M,J,-E/I);
            double c=C/I;
            add(out,M,1/(8*I*I));
            add(out,L,-(5./12)*c/(I*I));
            add(out,K,(.625*c*c-.25*D/I)/(I*I));
        }
    }
}
}
// [[Rcpp::export]]
Rcpp::NumericMatrix score426(Rcpp::NumericVector beta, Rcpp::List groups,int n,int mode) {
    using namespace bias;
    if(beta.size()!=d || mode< -2 || mode>8 || n<1)stop("Invalid profile inputs");
    double a[3],loc[3],task[4],cum[9]{};
    auto read=[&](int j,int k,double* dst){
        dst[k]=0;
        for(int l=0;l<k;++l){dst[l]=beta[j+l];dst[k]-=dst[l];}
    };
    read(0,2,loc);read(2,3,task);read(5,2,a);
    for(double& x:a)x=std::exp(x);
    for(int j=1;j<=7;++j)cum[j]=cum[j-1]+beta[6+j];
    NumericMatrix score(n,d);
    for(int z=0;z<groups.size();++z){
        IntegerMatrix x=groups[z];
        int len=(x.ncol()-3)/3;
        if((len!=2 && len!=4)||x.ncol()!=3+3*len||x.nrow()==0)stop("Bad layout");
        int r[2]={x(0,1),x(0,2)};
        Poly q[2];Row rows[8];
        int m=len*8, H=(m+1)*(m+1);
        for(int b=0;b<2;++b){
            q[b].c[0]=1;
            if(r[b]<0||r[b]>2)stop("Invalid rater");
            for(int j=0;j<len;++j){
                int k=x(0,3+j);
                if(k<0||k>3)stop("Invalid task");
                Row& rr=rows[b*len+j];
                rr.init(r[b],k,a[r[b]],loc[r[b]]+task[k],cum);
                q[b].push(rr);
            }
            q[b].init();
        }
        std::vector<Vec> mu;
        if(mode>0){
            mu.resize(H);
            std::vector<Vec> base(H),next(H);
            std::vector<double> p(H*2*(m+1));
            for(int h=0;h<H;++h){
                center(q,r,h/(m+1),h%(m+1),0,mu[h],base[h]);
                for(int b=0;b<2;++b)std::copy_n(q[b].p,m+1,&p[(2*h+b)*(m+1)]);
            }
            // m_{k+1}=m_k + E[G0 | fitted ability] - P m_k
            next[0]=mu[0];next[H-1]=mu[H-1];
            for(int it=0;it<mode;++it){
                for(int h=1;h<H-1;++h){
                    const double *p1=&p[2*h*(m+1)],*p2=p1+m+1;
                    Vec s{};
                    for(int i=0;i<=m;++i){
                        if(p1[i]<1e-18)continue;
                        const Vec *v=&mu[i*(m+1)];
                        for(int j=0;j<=m;++j)add(s,v[j],p1[i]*p2[j]);
                    }
                    next[h]=mu[h];add(next[h],base[h],1);add(next[h],s,-1);
                }
                next.swap(mu);
            }
        }
        for(int i=0;i<x.nrow();++i){
            int id=x(i,0),h[2]{};
            if(id<0||id>=n)stop("Invalid person index");
            Vec u{},v{},g{};
            for(int j=0;j<2*len;++j){
                int y=x(i,3+len+j);
                if(y<0||y>8)stop("Grade out of range");
                h[j/len]+=y;add(u,rows[j].g[y],1);
            }
            if(!((h[0]+h[1])%(2*m)))continue;
            if(mode<=0)center(q,r,h[0],h[1],mode,v,g);
            else v=mu[h[0]*(m+1)+h[1]];
            for(int j=0;j<d;++j)score(id,j)=u[j]-v[j];
        }
    }
    return score;
}
