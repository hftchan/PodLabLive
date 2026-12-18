#include "PodEQ.h"
#include <math.h>
#include <stdlib.h>
#include <stdatomic.h>

static const double bank[3][10][5] = {
#include "Coefficients.inc"
};
struct PodEQ {
    atomic_int target;
    double mix[4];
    double state[2][3][10][2];
};
static int valid(int n) { return n>=0 && n<=3 ? n : 0; }
PodEQ *pod_create(int profile) {
    PodEQ *eq = calloc(1,sizeof(*eq));
    if (eq) {
        atomic_init(&eq->target,valid(profile));
        eq->mix[valid(profile)] = 1;
    }
    return eq;
}
void pod_destroy(PodEQ *eq) { free(eq); }
void pod_select(PodEQ *eq,int profile) {
    atomic_store_explicit(&eq->target,valid(profile),memory_order_relaxed);
}
void pod_process(PodEQ *eq, float *planar, int frames) {
    const int target=atomic_load_explicit(&eq->target,memory_order_relaxed);
    for(int i=0;i<frames;i++) {
        // Keep all banks warm. Smooth over ~10 ms, including the flat reference.
        for(int p=0;p<4;p++) eq->mix[p]+=((p==target)-eq->mix[p])/480.0;
        for(int ch=0;ch<2;ch++) {
            float *sample=&planar[ch*frames+i];
            double in=isfinite(*sample) ? *sample : 0;
            double sum=in*eq->mix[0];
            for(int p=0;p<3;p++) {
                double x=in;
                for(int j=0;j<10;j++) {
                    const double *b=bank[p][j];
                    double *z=eq->state[ch][p][j];
                    double y=b[0]*x+z[0];
                    z[0]=b[1]*x-b[3]*y+z[1];
                    z[1]=b[2]*x-b[4]*y;
                    x=y;
                }
                sum+=eq->mix[p+1]*x;
            }
            *sample=(float)fmax(-1,fmin(1,0.5011872336272722*sum));
        }
    }
}
