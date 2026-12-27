/* Usage: BLOOD_RT_NOCACHE=1 bench KIND N M SIZE WORKERS RETRY MAXCRASH BATCH [REPEAT] */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdatomic.h>
#include <time.h>
extern atomic_ulong region_killed_blocks, region_killed_bytes;
void actorlab_run(uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t);
uint64_t actorlab_now(void){struct timespec a;clock_gettime(CLOCK_MONOTONIC,&a);return a.tv_sec*1000000000ull+a.tv_nsec;}
static double rss(void){long a,b=0;FILE*f=fopen("/proc/self/statm","r");if(fscanf(f,"%ld %ld",&a,&b)!=2)b=0;fclose(f);return b*4/1024.0;}
static uint64_t t0,t[4];static double r0,r[4];
#define MAXD 100000
static uint64_t d[MAXD];static atomic_ulong nd;
void actorlab_mark(uint64_t w){t[w]=actorlab_now();r[w]=rss();}
void actorlab_delay(uint64_t ns){uint64_t i=nd++;if(i<MAXD)d[i]=ns;}
void actorlab_report(uint64_t h,uint64_t de,uint64_t c,uint64_t s,uint64_t e,uint64_t rf){printf("  handled=%lu dead=%lu crashes=%lu stops=%lu escalations=%lu refused=%lu\n",h,de,c,s,e,rf);}
static int cmp(const void*a,const void*b){uint64_t x=*(uint64_t*)a,y=*(uint64_t*)b;return x<y?-1:x>y;}
int main(int c,char**v){setenv("BLOOD_THREADS","64",0);setvbuf(stdout,0,_IONBF,0);uint64_t a[9]={0,0,0,0,0,0,0,0,1};for(int i=1;i<c&&i<10;i++)a[i-1]=strtoull(v[i],0,10);
 for(uint64_t k=0;k<a[8];k++){t0=actorlab_now();r0=rss();actorlab_run(a[0],a[1],a[2],a[3],a[4],a[5],a[6],a[7]);
 printf("  spawn=%.1fms (%.0f B/actor) queue=%.1fms run=%.1fms rss_after=%.0fMB freed_on_crash=%lu blocks %.0fMB\n",(t[1]-t0)/1e6,(r[1]-r0)*1048576/a[1],(t[2]-t[1])/1e6,(t[3]-t[2])/1e6,rss(),region_killed_blocks,region_killed_bytes/1048576.0);}
 uint64_t n=nd;if(n){if(n>MAXD)n=MAXD;qsort(d,n,8,cmp);printf("  probe delay: median=%.0fus p99=%.0fus max=%.0fus (%lu)\n",d[n/2]/1e3,d[n*99/100]/1e3,d[n-1]/1e3,n);}
}
