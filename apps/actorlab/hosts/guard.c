#include <stdio.h>
#include <stdint.h>
#include <time.h>
uint64_t actorlab_guarded(uint64_t);
static double now(void){struct timespec a;clock_gettime(CLOCK_MONOTONIC,&a);return a.tv_sec*1e3+a.tv_nsec/1e6;}
int main(void){setvbuf(stdout,0,_IONBF,0);uint64_t m[]={0,3,3,3,1000};for(int i=0;i<5;i++){double t=now();uint64_t r=actorlab_guarded(m[i]);printf("restarts=%lu child_ok=%lu sibling=%lu %.1fms\n",r/1000000,r/1000%1000,r%1000,now()-t);}}
