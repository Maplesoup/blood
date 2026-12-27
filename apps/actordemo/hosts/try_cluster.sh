#!/bin/sh
# Three nodes share 10,000 accounts, a fourth joins, one is killed. The payments must add up throughout.
export BLOOD_RT_NOCACHE=1; N="/tmp/actordemo node"; L=/tmp/actordemo_logs; mkdir -p $L; rm -f $L/*; PAY=${1:-200000}
total() { echo "$1:"; T=0; for i in $2; do S=$(grep "holds" $L/n$i | tail -1 | cut -d' ' -f2-); echo "  $S"; T=$((T + $(echo "$S" | sed 's/.*paid \([0-9]*\).*/\1/'))); done; echo "  paid in all: $T"; }
$N 1 7201 0 0 > $L/n1 2>&1 & sleep 1
$N 3 7203 1 7201 > $L/n3 2>&1 & P3=$!; sleep 1
$N 2 7202 1 7201 3 $PAY 10000 > $L/n2 2>&1 & sleep 7
grep sent $L/n2; total "three nodes" "1 2 3"
$N 4 7204 1 7201 > $L/n4 2>&1 & sleep 3
total "n4 has joined" "1 2 3 4"
kill -9 $P3; sleep 4
total "n3 was killed" "1 2 4"
pkill -9 -x actordemo
