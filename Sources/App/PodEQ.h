#pragma once
#include <stdint.h>
typedef struct PodEQ PodEQ;
PodEQ *pod_create(int profile);
void pod_select(PodEQ *eq, int profile);
void pod_process(PodEQ *eq, float *planar, int frames);
void pod_destroy(PodEQ *eq);
