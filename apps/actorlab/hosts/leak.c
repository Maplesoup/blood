#include <stdio.h>
#include <stdint.h>
#include <time.h>
uint64_t actorlab_hoard(uint64_t,uint64_t);
static long rss(void){long a,b;FILE*f=fopen("/proc/self/statm","r");if(fscanf(f,"%ld %ld",&a,&b)!=2)b=0;fclose(f);return b*4/1024;}
int main(void){ for(int d=1;d>=0;d--) for(int i=0;i<3;i++){struct timespec a,b;clock_gettime(CLOCK_MONOTONIC,&a);uint64_t t=actorlab_hoard(200,d);clock_gettime(CLOCK_MONOTONIC,&b);
 printf("%s 200 tasks: traps=%lu rss=%ldMB %.0fms\n",d?"healthy ":"trapping",t,rss(),(b.tv_sec-a.tv_sec)*1e3+(b.tv_nsec-a.tv_nsec)/1e6);} }
