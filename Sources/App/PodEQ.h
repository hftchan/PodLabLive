#pragma once
typedef struct PodEQ PodEQ;
PodEQ *pod_create(void);
void pod_destroy(PodEQ *eq);
// Ten groups of Hz, gain, Q, type (0 peak, 1 low shelf, 2 high shelf).
// Returns required preamp in dB. Optional graph is evenly log spaced 20 Hz to 20 kHz.
double pod_curve(const double *values, double *graph, int n);
void pod_set(PodEQ *eq,const double *values,double preamp,double balance,int bypass);
void pod_process(PodEQ *eq,float *planar,int frames);
float pod_peak(PodEQ *eq,int channel);
