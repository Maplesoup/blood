#!/bin/sh
# Three nodes share 10,000 actors, a fourth joins, one is killed. The totals must add up throughout.
export BLOOD_RT_NOCACHE=1; N=/tmp/actornode; L=/tmp/actornodes; mkdir -p $L; rm -f $L/*
total() { echo "$1:"; T=0; for i in $2; do S=$(grep "holds" $L/n$i | tail -1 | cut -d' ' -f2-); H=$(grep "handled" $L/n$i | tail -1 | grep -oE '[0-9]+$'); echo "  $S, handled ${H:-0}"; T=$((T + ${H:-0})); done; echo "  handled in all: $T"; }
$N 1 7101 0 0 > $L/n1 2>&1 & sleep 1
$N 3 7103 1 7101 > $L/n3 2>&1 & P3=$!; sleep 1
$N 2 7102 1 7101 3 1 200000 10000 > $L/n2 2>&1 & sleep 7
grep cast $L/n2; total "three nodes, 200,000 messages" "1 2 3"
$N 4 7104 1 7101 > $L/n4 2>&1 & sleep 3
total "n4 has joined" "1 2 3 4"
kill -9 $P3; sleep 4
total "n3 was killed" "1 2 4"; grep "n3$" $L/n1 | tail -1
pkill -9 -x actornode
