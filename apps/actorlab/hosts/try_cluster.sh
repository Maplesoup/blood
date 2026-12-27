#!/bin/sh
# Starts three nodes on this machine, bounces and floods messages between them, then kills one.
export BLOOD_RT_NOCACHE=1; N=/tmp/actornode; L=/tmp/actornodes; mkdir -p $L; rm -f $L/*
$N 1 7101 0 0 > $L/n1 2>&1 & sleep 1
$N 2 7102 1 7101 > $L/n2 2>&1 & P2=$!; sleep 1
$N 3 7103 1 7101 > $L/n3 2>&1 & sleep 2
echo "--- small message, back and forth"; timeout 20 $N 4 7104 1 7101 1 2 20000 0 2>&1 | tail -8
echo "--- 1 MB message, back and forth"; timeout 40 $N 5 7105 1 7101 1 3 400 1048576 2>&1 | tail -1
echo "--- flood of small messages"; timeout 60 $N 6 7106 1 7101 2 3 300000 0 2>&1 | tail -1
sleep 2; echo "--- killing n2 at $(date +%s.%N | cut -c6-14)"; kill -9 $P2; sleep 3
for i in 1 3; do echo "n$i saw:"; grep -E "n2$|n3$|n1$" $L/n$i | tail -5; done
pkill -9 -x actornode
