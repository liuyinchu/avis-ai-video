// Input coordinates for distributed base motion prescribe an affine displacement
// pattern at the twelve attachment ports. They are not platform tilt sensor errors.
#define main baseline_main
#include "compare.cpp"
#undef main
int main(){
  ofstream out("results/axes.csv"),complexOut("results/matrices.csv"), variants("results/variants.csv");
  out<<"rig,output,input,T_band,H_band_micro,T_1Hz,H_1Hz_micro\n"<<setprecision(10);
  complexOut<<"rig,f_Hz,output,input,T_re,T_im,H_re_SI,H_im_SI\n"<<setprecision(12);
  const string name[6]={"x","y","z","roll","pitch","yaw"};
  const V dirs[6]={point,lateral,vertical,V{0,0,0,1},V{0,0,0,0,1},V{0,0,0,0,0,1}};
  for(int k:{0,1}){
    Rig r(k?fs:1.2,k?.18:-.18);string tag=k?"S":"D";
    A t{},h{},tu{},hu{};constexpr int N=2800;
    for(int l=0;l<=N+1;l++){
      double f=l==N+1?1.:.2*pow(40.,double(l)/N),w=(l==0||l==N?.5:1.)/N;
      Z s(0,tau*f);A dyn=r.dyn(s),recip{};
      for(int j=0;j<6;j++){
        V base{};base[j]=1;
        auto u=solve(dyn,r.ground(s,base)),v=solve(dyn,dirs[j]);
        for(int i=0;i<6;i++){
          Z x=dot(dirs[i],u),y=dot(dirs[i],v);recip[i][j]=y;
          if(l==N+1){tu[i][j]=abs(x);hu[i][j]=abs(y)*1e6;}
          else {t[i][j]+=w*norm(x);h[i][j]+=w*norm(y);}
          if(l%20==0)complexOut<<tag<<","<<f<<","<<name[i]<<","<<name[j]<<","<<x.real()<<","<<x.imag()<<","<<y.real()<<","<<y.imag()<<"\n";
        }
      }
      for(int i=0;i<6;i++)for(int j=0;j<6;j++)assert(abs(recip[i][j]-recip[j][i])<1e-14);
    }
    for(int i=0;i<6;i++)for(int j=0;j<6;j++){
      double tb=sqrt(t[i][j].real()),hb=1e6*sqrt(h[i][j].real());
      out<<tag<<","<<name[i]<<","<<name[j]<<","<<tb<<","<<hb<<","<<tu[i][j].real()<<","<<hu[i][j].real()<<"\n";
      if(i==j)cout<<tag<<" "<<name[i]<<" "<<tb<<" "<<hb<<"\n";
      if(i==0&&j==0)assert(abs(tb-band(r,2800).t)<1e-10 && abs(hb-band(r,2800).h)<1e-9);
    }
  }
  variants<<"scenario,f_D_Hz,f_S_Hz,fmin,fmax,T_D,T_S,H_D_um_N,H_S_um_N,out_D_nm_100nm_1mN,out_S_nm_100nm_1mN\n"<<setprecision(9);
  auto run=[&](string name,double a,double b,double l,double u){
    Rig rd(a,-.18),rs(b,.18);auto d=band(rd,2800,l,u),s=band(rs,2800,l,u);
    variants<<name<<","<<a<<","<<b<<","<<l<<","<<u<<","<<d.t<<","<<s.t<<","<<d.h<<","<<s.h<<","<<hypot(d.t*100,d.h)<<","<<hypot(s.t*100,s.h)<<"\n";};
  run("baseline",1.2,fs,.2,8);
  run("soft_D",.5,fs,.2,8);
  run("reverse_tuning",.5,1.3,.2,8);
  run("swap",fs,1.2,.2,8);
  run("low_band",1.2,fs,.2,.6);
  run("mid_band",1.2,fs,1.,3.);
  run("high_band",1.2,fs,3.,8.);
  return !(out&&complexOut&&variants);
}
