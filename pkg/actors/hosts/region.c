/* Per-actor memory regions, as a malloc replacement linked into the host program.
 * Every block carries a header; blocks made while a region is entered are chained to it, so
 * region_kill frees whatever a crashed actor left behind. Blood's own free lists would hand one actor's block
 * to another without telling us, so they are turned off here before Blood starts. A program that has threads by
 * then cannot turn them off, and Room.table ends it. */
#define _GNU_SOURCE
#ifdef ACTORS_LIBRARY
/* Inside a library: a `malloc` of its own, which nobody else sees as only `@export`s leave it. */
#include <dlfcn.h>
#endif
#include <errno.h>
#include <setjmp.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
extern void *__libc_malloc(size_t); extern void __libc_free(void *);
#define MAGIC 0x52E610B10CULL
#define HDR 64
typedef struct Hdr { void *base; size_t size; struct Region *r; struct Hdr *prev, *next; uint64_t magic; } Hdr;
typedef struct Region { atomic_flag lock; Hdr *head; } Region;
static Region *table; static uint64_t table_n;
static __thread Region *cur;
static __thread uint64_t frees;
__attribute__((constructor)) static void no_free_lists(void){ setenv("BLOOD_RT_NOCACHE","1",1); }
uint64_t actors_region_frees(void){ return frees; }
void actors_region_sure(uint64_t n){ if(frees>=n) return;
  fputs("actors: Blood keeps freed memory, so crashes cannot be cleaned up safely. Call it before this program starts threads.\n",stderr); abort(); }
atomic_ulong region_killed_blocks, region_killed_bytes;
static void lock(Region *r){ while(atomic_flag_test_and_set_explicit(&r->lock,memory_order_acquire)) __builtin_ia32_pause(); }
static void unlock(Region *r){ atomic_flag_clear_explicit(&r->lock,memory_order_release); }
static void link_(Hdr *h, Region *r){ lock(r); h->r=r; h->prev=0; h->next=r->head; if(r->head) r->head->prev=h; r->head=h; unlock(r); }
static void unlink_(Hdr *h){ Region *r=h->r; lock(r); if(h->prev) h->prev->next=h->next; else r->head=h->next; if(h->next) h->next->prev=h->prev; h->r=0; unlock(r); }
static void *mk(size_t n, size_t align){
  if(n > (size_t)1<<46){ errno=ENOMEM; return 0; }
  size_t extra = HDR + (align>16?align:0);
  char *b=__libc_malloc(n+extra); if(!b) return 0;
  char *u=b+HDR; if(align>16) u=(char*)(((uintptr_t)u+align-1)&~(uintptr_t)(align-1));
  Hdr *h=(Hdr*)(u-HDR); h->base=b; h->size=n; h->r=0; h->magic=MAGIC;
  if(cur) link_(h,cur); return u; }
void *malloc(size_t n){ return mk(n,16); }
void free(void *p){ if(!p) return; frees++; Hdr *h=(Hdr*)((char*)p-HDR); if(h->magic!=MAGIC){
#ifdef ACTORS_LIBRARY
  __libc_free(p); return; /* made by the C library itself, which does not know this malloc */
#else
  __builtin_trap();
#endif
  } if(h->r) unlink_(h); h->magic=0; __libc_free(h->base); }
void *calloc(size_t a,size_t b){ size_t n; if(__builtin_mul_overflow(a,b,&n)){errno=ENOMEM;return 0;} void *p=mk(n,16); if(p) memset(p,0,n); return p; }
void *realloc(void *p,size_t n){ if(!p) return malloc(n); if(!n){free(p);return 0;} Hdr *h=(Hdr*)((char*)p-HDR);
  Region *save=cur; cur=h->r; void *q=mk(n,16); cur=save; if(!q) return 0; memcpy(q,p,h->size<n?h->size:n); free(p); return q; }
void *memalign(size_t a,size_t n){ return mk(n,a); }
void *aligned_alloc(size_t a,size_t n){ return mk(n,a); }
int posix_memalign(void **o,size_t a,size_t n){ void *p=mk(n,a); if(!p) return ENOMEM; *o=p; return 0; }
size_t malloc_usable_size(void *p){ return p?((Hdr*)((char*)p-HDR))->size:0; }
void actors_region_table(uint64_t n){ cur=0; if(table) __libc_free(table); table=__libc_malloc(n*sizeof(Region)); memset(table,0,n*sizeof(Region)); table_n=n; }
void actors_region_enter(uint64_t id){ cur=&table[id]; }
void actors_region_leave(void){ cur=0; }
static Hdr *owned(const uint8_t *p,uint64_t n){ if(!n) return 0; Hdr *h=(Hdr*)(p-HDR); return h->magic==MAGIC?h:0; }
void actors_region_detach(const uint8_t *p,uint64_t n){ Hdr *h=owned(p,n); if(h&&h->r) unlink_(h); }
void actors_region_adopt(uint64_t id,const uint8_t *p,uint64_t n){ Hdr *h=owned(p,n); if(h&&!h->r) link_(h,&table[id]); }
void actors_region_kill(uint64_t id){ Region *r=&table[id]; lock(r); Hdr *h=r->head; r->head=0; unlock(r);
  while(h){ Hdr *n=h->next; region_killed_blocks++; region_killed_bytes+=h->size; h->magic=0; __libc_free(h->base); h=n; } }
/* A trap leaves by longjmp: stop charging the dead actor before the runtime cleans up. */
#ifdef ACTORS_LIBRARY
void _longjmp(jmp_buf j,int v){ static void (*real)(jmp_buf,int) __attribute__((noreturn)); if(!real) *(void**)&real=dlsym(RTLD_NEXT,"_longjmp"); cur=0; real(j,v); }
#include <time.h>
uint64_t actors_now(void){ struct timespec a; clock_gettime(CLOCK_MONOTONIC,&a); return a.tv_sec*1000000000ull+a.tv_nsec; }
uint64_t actors_wall(void){ struct timespec a; clock_gettime(CLOCK_REALTIME,&a); return a.tv_sec*1000000000ull+a.tv_nsec; }
#else
void __real__longjmp(jmp_buf,int) __attribute__((noreturn));
void __wrap__longjmp(jmp_buf j,int v){ cur=0; __real__longjmp(j,v); }
#endif
