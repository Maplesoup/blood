#include <stdio.h>
#include <stdint.h>
#include <time.h>
uint64_t actorlab_sibling(uint64_t),actorlab_lock(uint64_t),actorlab_echo(uint64_t,uint64_t);int32_t blood_last_trap_code(void);
static double now(void){struct timespec a;clock_gettime(CLOCK_MONOTONIC,&a);return a.tv_sec*1e3+a.tv_nsec/1e6;}
int main(void){setvbuf(stdout,0,_IONBF,0);
 for(int d=1;d>=0;d--){double t=now();uint64_t r=actorlab_sibling(d);printf("sibling, neighbour %s: r=%lu (1=ran,100=cancelled) %.1fms\n",d?"ok":"traps",r,now()-t);}
 for(int r=0;r<3;r++)for(uint64_t s=16;s<=16u<<20;s<<=10){double t=now();uint64_t n=50000,x=actorlab_echo(s,n);printf("echo %lu bytes: %.2f us/roundtrip ok=%d\n",s,(now()-t)*1e3/n,x==s*n);}
 for(int d=1;d>=0;d--){double t=now();uint64_t r=actorlab_lock(d);printf("lock, holder %s: r=%lu trapcode=%d %.1fms\n",d?"ok":"traps",r,blood_last_trap_code(),now()-t);}
}
