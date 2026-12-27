/* One cluster node. Usage: BLOOD_RT_NOCACHE=1 node ME PORT SEED_NODE SEED_PORT [MODE PEER AMOUNT SIZE]
 * Prints what it learns, stamped with the machine's clock so that separate processes can be compared. */
#include <arpa/inet.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>
int32_t blood_last_trap_code(void);const char*blood_last_trap_msg(void);
void actorlab_node(uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t);
static uint64_t me, amount, start;
static double wall(void){struct timespec t;clock_gettime(CLOCK_REALTIME,&t);return (t.tv_sec%100000)+t.tv_nsec/1e9;}
uint64_t actorlab_now(void){struct timespec a;clock_gettime(CLOCK_MONOTONIC,&a);return a.tv_sec*1000000000ull+a.tv_nsec;}
void actorlab_mark(uint64_t w){(void)w;}
void actorlab_report(uint64_t a,uint64_t b,uint64_t c,uint64_t d,uint64_t e,uint64_t f){(void)a;(void)b;(void)c;(void)d;(void)e;(void)f;}
void actorlab_delay(uint64_t n){(void)n;double s=(actorlab_now()-start)/1e9;printf("%.3f n%lu bounced %lu times in %.3fs: %.1f us one way\n",wall(),me,amount,s,s*1e6/amount);exit(0);}
void actorlab_event(uint64_t k,uint64_t n,uint64_t v){
  const char*w[]={"","up","down","connected to","connection ended to"};
  if(k==5){amount=n;start=v;}
  else if(k==6){printf("%.3f n%lu sent %lu, all confirmed in %.3fs: %.0f a second\n",wall(),me,n,v/1e9,n/(v/1e9));exit(0);}
  else if(k==7) printf("%.3f n%lu holds %lu shards, %lu actors\n",wall(),me,n,v);
  else if(k==8) printf("%.3f n%lu its actors have handled %lu\n",wall(),me,n);
  else if(k==10) printf("%.3f n%lu cast %lu in %.3fs\n",wall(),me,n,v/1e9);
  else if(k==9){printf("n%lu could not open its port\n",me);exit(1);}
  else printf("%.3f n%lu %s n%lu\n",wall(),me,w[k],n);}
int main(int c,char**v){setvbuf(stdout,0,_IOLBF,0);setenv("BLOOD_THREADS","64",0);signal(SIGPIPE,SIG_IGN);
  uint64_t a[8]={0};for(int i=1;i<c&&i<9;i++)a[i-1]=strtoull(v[i],0,10);me=a[0];
  uint64_t ip=(uint64_t)ntohl(inet_addr("127.0.0.1"))<<16;struct timespec t;clock_gettime(CLOCK_REALTIME,&t);
  actorlab_node(me,t.tv_sec*1000ull+t.tv_nsec/1000000,ip|a[1],a[2],a[2]?ip|a[3]:0,a[4],a[5],a[6],a[7]);
  /* A node only comes back from there if something in it trapped. */
  printf("n%lu stopped: %s\n",me,blood_last_trap_code()?blood_last_trap_msg():"no trap");return 1;}
