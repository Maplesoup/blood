#!/bin/sh
# Builds the actor benchmark. Run from the repository root; output goes to $1 (default /tmp/actorbench).
set -eu
O=${1:-/tmp/actorbench}; D=apps/actorlab/hosts
rm -f "$O" /tmp/actornode /tmp/libactorlab.a
blood build actorlab.main --emit staticlib -o /tmp/libactorlab.a
gcc -O2 "$D/bench.c" "$D/region.c" "$D/natives.c" /tmp/libactorlab.a -Wl,--wrap=_longjmp -lpthread -lm -ldl -o "$O"
gcc -O2 "$D/node.c" "$D/region.c" "$D/natives.c" /tmp/libactorlab.a -Wl,--wrap=_longjmp -lpthread -lm -ldl -o /tmp/actornode
