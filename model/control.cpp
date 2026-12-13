// clang++ -std=c++17 -O3 model/control.cpp -o .build/control && .build/control
// Reuse geometry, SI units, generalized velocity gain and least-norm force map.
// The renamed driver is never called: only results/control.csv is written.
#define main comparison_driver
#include "compare.cpp"
#undef main

namespace sensitivity {
constexpr double hpHz=.05, lpHz=15., nv=10.; // nm/s/sqrt(Hz); rotations in nrad/s/sqrt(Hz)
struct Trial {
    Rig rig;
    double fh;
    bool filtered;
    Trial(bool sus,bool tuned,bool filter):
        rig(sus?fs:1.2,sus?.18:-.18,tuned?1.3*(sus?fs:1.2):1.4),
        fh(sus?fs:1.2),filtered(filter) {}
    Z shape(Z s)const{
        if(!filtered)return 1.;
        return s/(s+tau*hpHz)*(tau*lpHz)/(s+tau*lpHz);
    }
};
struct Metrics {Band b; double noise;};
Metrics spectral(const Trial& p,int n){
    const Rig&r=p.rig;
    double tsum=0,hsum=0,nsum=0;
    for(int i=0;i<=n;i++){
        double f=.2*pow(40.,double(i)/n),w=(i==0||i==n?.5:1.);
        Z s(0,tau*f),b=p.shape(s);
        A z=r.dyn(s);
        for(int j=0;j<6;j++)z[j][j]+=M[j]*r.gain*s*(b-1.);
        // Symmetry (complex transpose, no conjugation): z^-1 point is also the output row.
        V y=solve(z,point);
        tsum+=w*norm(dot(y,r.ground(s)));
        hsum+=w*norm(dot(y,point));
        // Independent flat, one-sided velocity noise upstream of the shaping filter.
        // Integral in df = f d(ln f), with rotations using a 1 m scale.
        for(int j=0;j<6;j++)nsum+=w*f*norm(nv*r.gain*b*M[j]*y[j]);
    }
    return {{sqrt(tsum/n),1e6*sqrt(hsum/n)},sqrt(nsum*log(40.)/n)};
}
using X=array<double,24>; // q, v, LP_hp(v), LP_lp(v-LP_hp(v))
X rhs(const Trial& p,const X&x,double t){
    const Rig&r=p.rig;X dx{};
    for(int i=0;i<6;++i){
        double vel=x[i+6],vfb=p.filtered?x[i+18]:vel;
        dx[i]=vel;
        double load=(t<.25?sin(tau*2*t):0)*point[i].real();
        for(int j=0;j<6;++j)load-=r.k[i][j].real()*x[j]+r.c[i][j].real()*x[j+6];
        dx[i+6]=load/M[i]-r.gain*vfb;
        if(p.filtered){
            dx[i+12]=tau*hpHz*(vel-x[i+12]);
            dx[i+18]=tau*lpHz*(vel-x[i+12]-x[i+18]);
        }
    }
    return dx;
}
X plusStep(X q,const X&d,double t){for(int i=0;i<24;i++)q[i]+=d[i]*t;return q;}
array<double,4> impulse(const Trial&p,double dt){
    X x{};double peak=0,last=0,channel=0,stroke=0;
    for(int n=0;n<=int(30./dt);n++){
        double t=n*dt;V q{},v{};
        for(int i=0;i<6;i++){q[i]=x[i];v[i]=x[i+(p.filtered?18:6)];}
        double obs=1e6*abs(dot(point,q));
        peak=max(peak,obs);if(obs>.1)last=t;
        channel=max(channel,p.rig.demand(v,1.));
        for(auto& row:p.rig.rows)stroke=max(stroke,1e6*abs(dot(row,q)));
        auto a=rhs(p,x,t),b=rhs(p,plusStep(x,a,dt*.5),t+.5*dt);
        auto c=rhs(p,plusStep(x,b,dt*.5),t+.5*dt),d=rhs(p,plusStep(x,c,dt),t+dt);
        for(int i=0;i<24;i++)x[i]+=dt*(a[i]+2*b[i]+2*c[i]+d[i])/6.;
    }
    assert(last<29.9);
    return {peak,last+dt,channel,stroke};
}
double square(double x){return x*x;}
int run(){
    ofstream file("results/control.csv");if(!file)return 1;
    file<<setprecision(10)<<"law,rig,alpha_per_s,nominal_zeta_x,Tx,Hx_um_N,noise_nm_at_10,pulse_peak_um,settle_s,peak_channel_N,stroke_um,drive_limit_N,stroke_limit_N,cross_mN_no_noise,cross_mN_with_noise,noise_equal_ASD\n";
    for(bool filter:{false,true})for(bool tuned:{false,true}){
        Trial p[2]={{false,tuned,filter},{true,tuned,filter}};
        Metrics q[2]={spectral(p[0],5600),spectral(p[1],5600)};
        double dt2=square(q[0].b.t)-square(q[1].b.t),dh2=square(q[1].b.h)-square(q[0].b.h);
        double dn2=square(q[1].noise)-square(q[0].noise);
        assert(dt2>0&&dh2>0&&dn2>0);
        double critical=100*nv*sqrt(dt2/dn2);
        for(int j=0;j<2;j++){
            auto freq=spectral(p[j],2800);
            assert(abs(freq.b.t-q[j].b.t)<1e-6&&abs(freq.b.h-q[j].b.h)<1e-4&&abs(freq.noise-q[j].noise)<1e-4);
            auto w=impulse(p[j],.001),z=impulse(p[j],.0005);
            for(int k=0;k<4;k++)assert(abs(w[k]-z[k])<.002);
            if(!filter){
                auto v=pulse(p[j].rig,nullptr,.001);
                for(int k=0;k<4;k++)assert(abs(v[k]-w[k])<1e-7);
                auto r=band(p[j].rig,5600);
                assert(abs(r.t-q[j].b.t)<1e-10&&abs(r.h-q[j].b.h)<1e-9);
            }
            double gain=p[j].rig.gain;
            file<<(tuned?"matched":"fixed")<<(filter?"_bp":"")<<","<<(j?"S":"D")
                <<","<<gain<<","<<.05+gain/(2*tau*p[j].fh)<<","<<q[j].b.t<<","<<q[j].b.h<<","<<q[j].noise;
            for(auto v:w)file<<","<<v;
            file<<","<<.2/w[2]<<","<<20/w[3]<<","<<100*sqrt(dt2/dh2)<<",";
            if(critical>nv)file<<sqrt((10000*dt2-dn2)/dh2);else file<<"NA";
            file<<","<<critical<<"\n";
        }
    }
    cout<<"control: spectral and time-step convergence, unfiltered regression passed\n";
    return file?0:2;
}
}
int main(){return sensitivity::run();}
