#include <stdio.h>
#include <stdint.h>
uint64_t actorlab_rounds(uint64_t);
int main(void){ uint64_t r=actorlab_rounds(3); printf("traps=%lu sibling_hits=%lu\n",r/1000,r%1000); r=actorlab_rounds(2); printf("again: traps=%lu sibling_hits=%lu\n",r/1000,r%1000); puts("host alive"); return 0; }
