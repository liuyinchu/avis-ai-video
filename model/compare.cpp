// Rigid 6-DOF linearisation about a statically balanced platform. SI unless specified.
// clang++ -std=c++17 -O3 model/compare.cpp -o .build/compare && .build/compare
#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <complex>
#include <fstream>
#include <iostream>
#include <iomanip>
#include <random>
#include <string>
#include <vector>
using namespace std;
using Z=complex<double>;
using V=array<Z,6>;
using A=array<V,6>;
const double tau=2*acos(-1.), g=9.80665, m=1200, fs=sqrt(g/1.2)/tau;
const double M[]={m,m,m,310,650,880};
const V point={1,0,0,0,0.38,0.40}; // x at P=(.78,-.40,.38)
const V vertical={0,0,1,-.40,-.78,0};
const V lateral={0,1,0,-.38,0,.78};
const V ox={1}, oz={0,0,1}, oy={0,1};
Z dot(const V& a,const V& b) {Z r=0;for(int i=0;i<6;++i)r+=a[i]*b[i];return r;}
V mul(const A& a,const V& b){V y;for(int i=0;i<6;++i)y[i]=dot(a[i],b);return y;}
V solve(A a,V b){
 for(int i=0;i<6;++i){
  int p=i;for(int k=i+1;k<6;++k)if(abs(a[k][i])>abs(a[p][i]))p=k;
  assert(abs(a[p][i])>1e-13);swap(a[i],a[p]);swap(b[i],b[p]);
  Z d=a[i][i];for(int j=i;j<6;++j)a[i][j]/=d;b[i]/=d;
  for(int k=0;k<6;++k)if(k!=i){Z x=a[k][i];for(int j=i;j<6;++j)a[k][j]-=x*a[i][j];b[k]-=x*b[i];}
 } return b;
}
struct Rig{
 A k{},c{},b{},gram{};array<V,12> rows{};double gain;
 Rig(double fh,double h,double alpha=1.4,double fv=1.8,double damp=.05,double skew=0,double a=.98,double d=.62):gain(alpha*tau){
 int l=0;
 for(double x:{-a,a})for(double y:{-d,d}){
  for(V t:{V{1,0,0,0,h,-y},V{0,1,0,-h,0,x},V{0,0,1,y,-x,0}}){
   double w=tau*(l%3==2?fv:fh),eps=1+(l<3?skew:0);rows[l++]=t;
   for(int i=0;i<6;++i)for(int j=0;j<6;++j){
    Z e=t[i]*t[j];gram[i][j]+=e;k[i][j]+=eps*m*w*w*e/4.;c[i][j]+=eps*2*damp*m*w*e/4.;
   }
  }
 }
 b=k;for(int i:{3,4})k[i][i]+=m*g*h; // load-height tangent stiffness, absent in imposed translations
 }
 A dyn(Z s)const{
  A p=k;for(int i=0;i<6;++i){for(int j=0;j<6;++j)p[i][j]+=s*c[i][j];p[i][i]+=M[i]*s*(s+gain);}return p;
 }
 V ground(Z s,V u=ox)const{V v=mul(b,u),w=mul(c,u);for(int i=0;i<6;i++)v[i]+=s*w[i];return v;}
 array<double,6> modes()const{
  A a=k;for(int i=0;i<6;i++)for(int j=0;j<6;j++)a[i][j]/=sqrt(M[i]*M[j]);
  for(int n=0;n<100;n++){
   int p=0,q=1;for(int i=0;i<6;i++)for(int j=i+1;j<6;j++)if(abs(a[i][j])>abs(a[p][q]))p=i,q=j;
   if(abs(a[p][q])<1e-11)break;
   double t=.5*atan2(2*a[p][q].real(),(a[q][q]-a[p][p]).real()),u=cos(t),v=sin(t);
   for(int i=0;i<6;i++){auto x=a[i][p],y=a[i][q];a[i][p]=u*x-v*y;a[i][q]=v*x+u*y;}
   for(int j=0;j<6;j++){auto x=a[p][j],y=a[q][j];a[p][j]=u*x-v*y;a[q][j]=v*x+u*y;}
  }
  array<double,6> f;for(int i=0;i<6;i++){assert(a[i][i].real()>0);f[i]=sqrt(a[i][i].real())/tau;}sort(f.begin(),f.end());return f;
 }
 double demand(V q,Z s)const{
  for(int i=0;i<6;i++)q[i]*=-s*gain*M[i];V w=solve(gram,q),sum{};double r=0;
  for(auto u:rows){Z f=dot(u,w);r=max(r,abs(f));for(int i=0;i<6;i++)sum[i]+=u[i]*f;}
  for(int i=0;i<6;i++)assert(abs(q[i]-sum[i])<1e-8*(1+abs(q[i])));return r;
 }
};
struct Response{double t,h,tc,pitch,tz,ty,hz,u,ug,stroke;};
Response response(const Rig&r,double f){
 Z s(0,tau*f);A a=r.dyn(s);V x=solve(a,r.ground(s)),y=solve(a,r.ground(s,oy)),z=solve(a,r.ground(s,oz)),q=solve(a,point);
 double dr=0;for(auto row:r.rows)dr=max(dr,abs(dot(row,q)));
 return {abs(dot(point,x)),abs(dot(point,q))*1e6,abs(x[0]),abs(x[4]),abs(dot(vertical,z)),abs(dot(lateral,y)),abs(dot(vertical,solve(a,vertical)))*1e6,r.demand(q,s),r.demand(x,s)*1e-6,dr*1e6};
}
// log-uniform power: f*S(f) constant, trapezoidal average over ln f.
struct Band{double t,h;};
Band band(const Rig&r,int n=700,double lo=.2,double hi=8){
 double t=0,h=0;for(int i=0;i<=n;i++){double f=lo*pow(hi/lo,double(i)/n),wt=(i==0||i==n?.5:1.);
 Z s(0,tau*f);A a=r.dyn(s);t+=wt*norm(dot(point,solve(a,r.ground(s))));h+=wt*norm(dot(point,solve(a,point)));}
 return {sqrt(t/n),1e6*sqrt(h/n)};
}
double cross(Band a,Band b){double t=a.t*a.t-b.t*b.t, h=b.h*b.h-a.h*a.h; if(abs(h)<1e-11 || t/h<0)return NAN;return sqrt(t/h);}
using State=array<double,12>;
State deriv(const Rig&r,const State&q,double t){
 State a{};for(int i=0;i<6;i++){a[i]=q[i+6];double force=(t<.25?sin(tau*2*t):0)*point[i].real();
 for(int j=0;j<6;j++)force-=r.k[i][j].real()*q[j]+r.c[i][j].real()*q[j+6];
 a[i+6]=force/M[i]-r.gain*q[i+6];}return a;
}
State step(State q,const State&k,double dt){for(int i=0;i<12;i++)q[i]+=dt*k[i];return q;}
array<double,4> pulse(const Rig&r,ostream*o,double dt){
 double peak=0,last=0,umax=0,rel=0;State x{};
 for(int j=0;j<=int(10/dt);j++){double t=j*dt;V v{},q{};
 for(int i=0;i<6;i++){q[i]=x[i];v[i]=x[6+i];}
 double p=dot(point,q).real()*1e6,u=r.demand(v,1.);
 peak=max(peak,abs(p));umax=max(umax,u);if(abs(p)>.1)last=t;
 for(auto row:r.rows)rel=max(rel,abs(dot(row,q))*1e6);
 if(o&&j%5==0)*o<<t<<","<<p<<","<<u<<"\n";
 auto a=deriv(r,x,t),b=deriv(r,step(x,a,.5*dt),t+.5*dt),c=deriv(r,step(x,b,.5*dt),t+.5*dt),d=deriv(r,step(x,c,dt),t+dt);
 for(int i=0;i<12;i++)x[i]+=dt*(a[i]+2*b[i]+2*c[i]+d[i])/6.;
 }assert(last<9.9);return {peak,last+dt,umax,rel};
}
int main(){
 cout<<setprecision(8);
 Rig D(1.2,-.18),S(fs,.18);Band d=band(D),s=band(S);
 ofstream resp("results/frf.csv"),sweep("results/sweep.csv"),mix("results/mix.csv"),unc("results/uncertainty.csv");
 resp<<"rig,control,f_Hz,Tx_P,Hx_um_N,Tx_COM,pitch_rad_per_m,Tz_P,Ty_P,Hz_um_N,u_max_N_N,u_max_N_per_um_base,stroke_um_N\n"<<setprecision(12);
 for(int j:{0,1})for(int on:{1,0}){
   string id=j?"S":"D";Rig r(j?fs:1.2,j?.18:-.18,on?1.4:0);auto b=band(r);
   cout<<id<<" "<<on<<" modes";for(double f:r.modes())cout<<" "<<f;
   cout<<" | band "<<b.t<<" "<<b.h<<" | static um/N "<<response(r,0).h<<"\n";
   for(int i=0;i<=900;i++){double f=.05*pow(400.,i/900.);auto v=response(r,f);
    resp<<id<<","<<on<<","<<f<<","<<v.t<<","<<v.h<<","<<v.tc<<","<<v.pitch<<","<<v.tz<<","<<v.ty<<","<<v.hz<<","<<v.u<<","<<v.ug<<","<<v.stroke<<"\n";}
   if(on){
    for(double f:{.2,.5,1.,2.,5.,8.}){auto v=response(r,f);cout<<f<<" Hz Tx "<<v.t<<" H "<<v.h<<" Ty "<<v.ty<<" Tz "<<v.tz<<" Hz "<<v.hz<<" pitch "<<v.pitch<<" COM "<<v.tc<<" max_u "<<v.u<<"\n";}
    ofstream p("results/pulse_"+id+".csv");p<<"t_s,xP_um,peak_channel_N\n"<<setprecision(10);
    auto w=pulse(r,&p,.001),z=pulse(r,nullptr,.0005);cout<<"pulse peak_um settle_s max_N stroke_um";for(int i=0;i<4;i++){cout<<" "<<w[i];assert(abs(w[i]-z[i])<.002);}cout<<"\n";
    auto c=band(r,2800);assert(abs(b.t-c.t)<2e-6&&abs(b.h-c.h)<2e-4);
    assert(abs(response(r,0).t-1)<1e-10);
    for(double f:{.2,1.,2.,5.}){Z a(0,tau*f);double w=tau*1.8;double tz=abs((w*w+.1*w*a)/(a*a+(r.gain+.1*w)*a+w*w));assert(abs(tz-response(r,f).tz)<1e-10);}
   }
 }
 cout<<"crossover mN per 100 nm "<<cross(d,s)*100<<"\n";
 mix<<"force_mN,xD_nm,xS_nm\n";for(int i=0;i<=200;i++){double p=i*.1;mix<<p<<","<<hypot(100*d.t,p*d.h)<<","<<hypot(100*s.t,p*s.h)<<"\n";}
 sweep<<"case,value,TxD,TxS,HxD_um_N,HxS_um_N,cross_mN_for_100nm\n";
 auto scan=[&](string tag,double v,Rig a,Rig b){auto x=band(a),y=band(b);double r=cross(x,y);sweep<<tag<<","<<v<<","<<x.t<<","<<y.t<<","<<x.h<<","<<y.h<<",";if(isfinite(r))sweep<<r*100;else sweep<<"NA";sweep<<"\n";};
 for(double v:{.4,.6,.8,1.,1.2,1.6,2.,3.})scan("L_m",v,D,Rig(sqrt(g/v)/tau,.18));
 for(double v:{.5,.7,.9,1.2,1.5,1.8})scan("D_fh_Hz",v,Rig(v,-.18),S);
 for(double v:{0.,.5,1.,1.4,2.,3.,4.})scan("gain_over_tau",v,Rig(1.2,-.18,v),Rig(fs,.18,v));
 for(double v:{.5,1.,1.2})scan("same_fh_Hz",v,Rig(v,-.18),Rig(v,.18));
 for(double v:{0.,5000.,20000.,50000.,60000.})scan("S_extra_N_m",v,D,Rig(sqrt(g/1.2+v/m)/tau,.18));
 scan("same_zero_h",0,Rig(1.2,0),Rig(fs,0));
 scan("equal_fh_zero_h",1.2,Rig(1.2,0),Rig(1.2,0));
 unc<<"trial,fD_Hz,L_m,zD_Hz,zS_Hz,hD_m,hS_m,skewD,skewS,dampD,dampS,TxD,TxS,HxD,HxS,cross_mN\n";mt19937 gen(614);auto u=[&](double a,double b){return a+(b-a)*gen()/gen.max();};vector<double> cs;
 for(int k=0;k<500;k++){
 double a=u(.9,1.5),l=u(.8,1.6),z=u(1.5,2.1),w=u(1.5,2.1),h=-u(.1,.25),i=u(.1,.25),e=u(-.1,.1),f=u(-.1,.1),c=u(.03,.08),b=u(.03,.08);
 Rig rd(a,h,1.4,z,c,e),rs(sqrt(g/l)/tau,i,1.4,w,b,f);rd.modes();rs.modes();
 auto x=band(rd,240),y=band(rs,240);double r=100*cross(x,y);
 unc<<k<<","<<a<<","<<l<<","<<z<<","<<w<<","<<h<<","<<i<<","<<e<<","<<f<<","<<c<<","<<b<<","<<x.t<<","<<y.t<<","<<x.h<<","<<y.h<<","<<r<<"\n";
 if(x.t>y.t&&x.h<y.h)cs.push_back(r);
 }
 sort(cs.begin(),cs.end());cout<<"ordered pairs "<<cs.size()<<" empirical p05 p50 p95 /mN ";for(double p:{.05,.5,.95})cout<<cs.at(size_t(p*(cs.size()-1)))<<" ";cout<<"\nchecks OK\n";
 return 0;
}
