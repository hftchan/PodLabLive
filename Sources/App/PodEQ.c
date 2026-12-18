#include "PodEQ.h"
#include <math.h>
#include <stdlib.h>
#include <stdatomic.h>
#include <string.h>

typedef struct { double b0,b1,b2,a1,a2; } Filter;
typedef struct { Filter bands[10]; double gain[2]; } Config;
typedef struct { Config cfg; double state[2][10][2]; } Bank;
struct PodEQ {
    Bank bank[2];
    int active, fade;
    // Producer owns write, consumer owns read. Bit 2 marks a pending configuration.
    Config slots[3];
    int write,read;
    atomic_int middle;
    _Atomic float peak[2];
};
static double clip(double x,double lo,double hi) {
    return fmax(lo,fmin(hi,x));
}
static Filter design(const double *v) {
    const double w=6.283185307179586*clip(v[0],20,20000)/48000;
    const double a=pow(10,clip(v[1],-12,12)/40), c=cos(w);
    const double alpha=sin(w)/(2*clip(v[2],.2,10)), t=2*sqrt(a)*alpha;
    double b0=1+alpha*a,b1=-2*c,b2=1-alpha*a;
    double a0=1+alpha/a,a1=-2*c,a2=1-alpha/a;
    if(v[3]==1 || v[3]==2){
        double s=v[3]==1 ? 1 : -1, p=a+1, m=a-1;
        b0=a*(p-s*m*c+t); b1=2*a*(s*m-p*c); b2=a*(p-s*m*c-t);
        a0=p+s*m*c+t; a1=-2*(s*m+p*c); a2=p+s*m*c-t;
    }
    return (Filter){b0/a0,b1/a0,b2/a0,a1/a0,a2/a0};
}
static double response(Filter *b,double hz) {
    double w=6.283185307179586*hz/48000,c=cos(w),s=sin(w),power=1;
    for(int i=0;i<10;i++,b++){
        double x=(b->b0+b->b2)*c+b->b1,y=(b->b0-b->b2)*s;
        double u=(1+b->a2)*c+b->a1,v=(1-b->a2)*s;
        power*=(x*x+y*y)/(u*u+v*v);
    }
    return 10*log10(power);
}
double pod_curve(const double *v,double *graph,int n){
    Filter b[10];
    for(int i=0;i<10;i++) b[i]=design(v+4*i);
    double peak=0;
    for(int i=0;i<=1600;i++) peak=fmax(peak,response(b,24000*pow(i/1600.,3)));
    for(int i=0;i<10;i++) peak=fmax(peak,response(b,v[4*i]));
    for(int i=0;i<n;i++) graph[i]=response(b,20*pow(1000,i/fmax(n-1,1)));
    return -ceil((peak+1)*10)/10;
}
PodEQ *pod_create(void){
    PodEQ *eq=calloc(1,sizeof(*eq));
    if(eq){
        eq->write=0; eq->read=1; atomic_init(&eq->middle,2);
        for(int c=0;c<2;c++) atomic_init(&eq->peak[c],0);
    }
    return eq;
}
void pod_destroy(PodEQ *eq){free(eq);}
void pod_set(PodEQ *eq,const double *v,double preamp,double balance,int bypass){
    Config *cfg=&eq->slots[eq->write];
    for(int j=0;j<10;j++) cfg->bands[j]=bypass?(Filter){1,0,0,0,0}:design(v+4*j);
    double level=pow(10,clip(preamp,-180,0)/20);
    cfg->gain[0]=level*(1-clip(balance,0,1));
    cfg->gain[1]=level*(1-clip(-balance,0,1));
    eq->write=atomic_exchange(&eq->middle,eq->write|4)&3;
}
static double process(Bank *b,int ch,double x){
    x*=b->cfg.gain[ch];
    for(int j=0;j<10;j++){
        const Filter k=b->cfg.bands[j];
        double *z=b->state[ch][j];
        double y=k.b0*x+z[0];
        z[0]=k.b1*x-k.a1*y+z[1]; z[1]=k.b2*x-k.a2*y;
        x=y;
    }
    return x;
}
float pod_peak(PodEQ *eq,int ch){ return atomic_exchange(&eq->peak[ch==1],0); }
void pod_process(PodEQ *eq,float *planar,int frames){
    const int duration=960;
    if(!eq->fade && (atomic_load(&eq->middle)&4)){
        eq->read=atomic_exchange(&eq->middle,eq->read)&3;
        Bank *next=&eq->bank[1-eq->active];
        memset(next,0,sizeof(*next));
        next->cfg=eq->slots[eq->read];
        eq->fade=duration;
    }
    float peak[2]={0};
    for(int i=0;i<frames;i++){
        for(int ch=0;ch<2;ch++){
            float *sample=planar+ch*frames+i;
            double x=isfinite(*sample)?*sample:0;
            double y=process(&eq->bank[eq->active],ch,x);
            if(eq->fade){
                double next=process(&eq->bank[1-eq->active],ch,x);
                y=next+(y-next)*eq->fade/duration;
            }
            peak[ch]=fmaxf(peak[ch],fabsf((float)y));
            *sample=(float)clip(y,-1,1);
        }
        if(eq->fade && --eq->fade==0) eq->active=1-eq->active;
    }
    for(int c=0;c<2;c++){
        float last=atomic_load(&eq->peak[c]);
        if(peak[c]>last) atomic_store(&eq->peak[c],peak[c]);
    }
}
