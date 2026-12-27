#!/bin/sh
# FAMILIES families (below 2,048) of four on three nodes each lose one, so all four must start afresh. With KILL=1 a node dies right
# then, or KILL_AFTER seconds later. After that every account is paid: nobody may be left down. Each family restarts whole or, if its crash was lost with the node, not at all.
export BLOOD_RT_NOCACHE=1; N="${DEMO:-/tmp/actordemo} node"; L=/tmp/actordemo_tree; mkdir -p $L; rm -f $L/*; F=${1:-1000}; PIDS=""
$N 1 7501 0 0 > $L/n1 2>&1 & PIDS="$PIDS $!"; sleep 1
$N 2 7502 1 7501 > $L/n2 2>&1 & P2=$!
$N 3 7503 1 7501 3 1 1 0 $F > $L/n3 2>&1 & PIDS="$PIDS $!"
k=0; while ! grep -q crashed $L/n3 && [ $k -lt 4000 ]; do sleep 0.002; k=$((k+1)); done
A="$L/n1 $L/n2 $L/n3"; if [ -n "$KILL" ]; then sleep ${KILL_AFTER:-0}; kill -9 $P2; A="$L/n1 $L/n3"; fi
total() { T=0; for f in $A; do S=$(sed -n 's/.*paid \([0-9]*\).*/\1/p' $f | tail -1); T=$((T+${S:-0})); done; echo $T; }
sleep 12
for f in $A; do D=$(grep fallen $f | tail -1 | cut -d' ' -f2-); echo "  ${D:-nobody was ever seen down}"; done
T=$(($(total))); B=2048
echo "  new payments: $((T/B/B/B/B)) of $((F*4)); old state kept by first $((T%B-1)), second $((T/B%B)), third $((T/B/B%B)), fourth $((T/B/B/B%B)): alike unless a restart was left half done"
kill -9 $PIDS $P2 2>/dev/null
true
