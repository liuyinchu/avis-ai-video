/*
 Independent audit for the symmetric nominal models. No shared matrix solver,
 quadrature rule or rigid-body assembly with compare.cpp.
 clang++ -std=c++17 -O2 model/verify.cpp -o .build/verify && .build/verify
*/
#include <algorithm>
#include <array>
#include <cmath>
#include <complex>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <stdexcept>
#include <string>
using R=long double;
using C=std::complex<R>;
constexpr R m=1200,g=9.80665L,a=.98L,b=.62L,pz=.38L,py=-.40L;
constexpr R roll=310,pitch=650,yaw=880,tau=6.28318530717958647692528676656L;
constexpr R wz=1.8L*tau,r2=a*a+b*b;
struct Pair {R t,h;}; // displacement/base and displacement/force (um/N)
struct Test {
 R w,h,alpha;
 Test(bool suspended,bool active):w(suspended?sqrtl(g/1.2L):1.2L*tau),
   h(suspended?.18L:-.18L),alpha(active?tau*1.4L:0){}
 // The x/pitch block has diagonal A,B and off-diagonal E. Yaw is independent.
 Pair transfer(R hz)const{
  C s(0,tau*hz),d=s*(s+alpha);
  C u=m*w*(w+.1L*s),v=m*wz*(wz+.1L*s);
  C A=m*d+u,B=pitch*d+v*a*a+m*g*h+u*h*h,E=h*u,det=A*B-E*E;
  C tx=u*(B-E*h+pz*(A*h-E))/det;
  C hx=(B-2*pz*E+pz*pz*A)/det+py*py/(yaw*d+r2*u);
  return {abs(tx),abs(hx)*1e6L};
 }
 R staticH()const{
  R k=m*w*w;
  return 1e6L*((1+py*py/r2)/k+(pz-h)*(pz-h)/(m*(wz*wz*a*a+g*h)));
 }
 std::array<R,6> modes()const{
  // Quadratic for the mass-normalized eigenvalues of each 2 x 2 block.
  std::array<R,6> f={wz/tau,w*sqrtl(m*r2/yaw)/tau};
  int i=2;
  for(auto r:{std::pair<R,R>{pitch,a},std::pair<R,R>{roll,b}}){
   R u=w*w,v=m*(wz*wz*r.second*r.second+g*h+u*h*h)/r.first;
   R z=hypotl(u-v,2*h*u*sqrtl(m/r.first));
   for(int sign:{-1,1})f[i++]=sqrtl((u+v+sign*z)/2)/tau;
  }
  std::sort(f.begin(),f.end());return f;
 }
 Pair weighted()const{
  // Simpson on linear frequency with PSD proportional to 1/f.
  constexpr int n=131072;R dt=7.8L/n,t=0,y=0;
  for(int i=0;i<=n;i++){
   R f=.2L+dt*i,wt=((i==0||i==n)?1:(i%2?4:2))/f;
   auto q=transfer(f);t+=wt*q.t*q.t;y+=wt*q.h*q.h;
  }
  R scale=dt/(3*logl(40));return {sqrtl(t*scale),sqrtl(y*scale)};
 }
};
int main(){
 using namespace std;
 cout<<setprecision(11);
 Pair active[2];
 for(bool suspended:{false,true})for(bool on:{true,false}){
  Test c(suspended,on);auto q=c.weighted();if(on)active[suspended]=q;
  if(abs(c.staticH()-c.transfer(0).h)>1e-11L||abs(c.transfer(0).t-1)>1e-14L)throw runtime_error("DC check");
  cout<<(suspended?"S":"D")<<" "<<on<<" modes_Hz";
  for(auto f:c.modes())cout<<" "<<f;
  cout<<"  T_rms "<<q.t<<" H_rms_um/N "<<q.h<<" H_DC_um/N "<<c.staticH()<<"\n";
  if(on)for(R f:{.2L,.5L,1.L,2.L,5.L,8.L}){
    auto p=c.transfer(f);cout<<f<<" Hz Tx "<<p.t<<" Hx "<<p.h<<"\n";
  }
 }
 const auto &d=active[0],&s=active[1];
 R cross=100*sqrtl((d.t*d.t-s.t*s.t)/(s.h*s.h-d.h*d.h));
 cout<<"crossover_mN "<<cross<<" equal_output_nm "<<hypotl(100*d.t,cross*d.h)<<"\n";
 ifstream file("results/frf.csv");
 string line;getline(file,line);int n=0;R worst=0;
 while(getline(file,line)){
  replace(line.begin(),line.end(),',',' ');istringstream row(line);
  char rig;int control;R f,t,y;
  if(!(row>>rig>>control>>f>>t>>y))throw runtime_error("FRF format");
  Pair q=Test(rig=='S',control).transfer(f);
  worst=max({worst,abs(q.t/t-1),abs(q.h/y-1)});n++;
 }
 cout<<"FRF_rows "<<n<<" max_relative_error "<<worst<<endl;
 if(n!=3604||worst>5e-9L)return 1;
}
