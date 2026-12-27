#!/bin/sh
# Actors ask for slow jobs and timers, and a node joins before the answers come. Each answer is worth 1, so the
# totals must come to PAY + ASKS. All that the new node handles are answers that followed an actor to it.
export BLOOD_RT_NOCACHE=1; N="/tmp/actordemo node"; L=/tmp/actordemo_asks; mkdir -p $L; rm -f $L/*
PAY=${1:-10000}; ASKS=${2:-10000}; PIDS=""
total() { T=0; for f in $L/n*; do S=$(grep holds $f | tail -1 | cut -d' ' -f2-); echo "  $S"; T=$((T + $(echo "$S" | sed 's/.*paid \([0-9]*\).*/\1/'))); done; echo "  in all: $T of $((PAY + ASKS))"; }
$N 1 7401 0 0 > $L/n1 2>&1 & PIDS="$PIDS $!"; sleep 1
$N 2 7402 1 7401 > $L/n2 2>&1 & PIDS="$PIDS $!"
$N 3 7403 1 7401 3 $PAY 10000 $ASKS > $L/n3 2>&1 & PIDS="$PIDS $!"
k=0; while ! grep -q asked $L/n3 && [ $k -lt 200 ]; do sleep 0.1; k=$((k+1)); done
$N 4 7404 1 7401 > $L/n4 2>&1 & PIDS="$PIDS $!"; sleep 12
total; kill -9 $PIDS
