#!/bin/sh
# FAMILIES families of four on three nodes each lose one, so all four must start afresh. With KILL=1 a node dies right
# then. After that every account is paid 1: nobody may be left down. A death can undo restarts not yet copied.
export BLOOD_RT_NOCACHE=1; N="/tmp/actordemo node"; L=/tmp/actordemo_tree; mkdir -p $L; rm -f $L/*; F=${1:-1000}; PIDS=""
$N 1 7501 0 0 > $L/n1 2>&1 & PIDS="$PIDS $!"; sleep 1
$N 2 7502 1 7501 > $L/n2 2>&1 & P2=$!
$N 3 7503 1 7501 3 1 1 0 $F > $L/n3 2>&1 & PIDS="$PIDS $!"
k=0; while ! grep -q crashed $L/n3 && [ $k -lt 200 ]; do sleep 0.02; k=$((k+1)); done
A="$L/n1 $L/n2 $L/n3"; if [ -n "$KILL" ]; then kill -9 $P2; A="$L/n1 $L/n3"; fi
total() { T=0; for f in $A; do S=$(sed -n 's/.*paid \([0-9]*\).*/\1/p' $f | tail -1); T=$((T+${S:-0})); done; echo $T; }
sleep 12
for f in $A; do D=$(grep fallen $f | tail -1 | cut -d' ' -f2-); echo "  ${D:-nobody was ever seen down}"; done
echo "  the accounts of the families have $(($(total)-1)) payments between them, for $((F*4)) expected; any more were not restarted, or came back from an older copy, when the node died"
kill -9 $PIDS $P2 2>/dev/null
true
