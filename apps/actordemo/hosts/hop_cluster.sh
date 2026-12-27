#!/bin/sh
# One message at a time hopping between random accounts on three nodes.   sh hop_cluster.sh [HOPS]
export BLOOD_RT_NOCACHE=1; N="${DEMO:-/tmp/actordemo} node"; rm -f /tmp/actordemo_hop
$N 2 7602 1 7601 >/dev/null 2>&1 & A=$!; $N 3 7603 1 7601 >/dev/null 2>&1 & B=$!
$N 1 7601 0 0 3 10000 10000 0 0 ${1:-50000} > /tmp/actordemo_hop 2>&1 & C=$!
k=0; while [ $(grep -c hopping /tmp/actordemo_hop) -lt 3 ] && [ $k -lt 90 ]; do sleep 1; k=$((k+1)); done; grep hopping /tmp/actordemo_hop; kill -9 $A $B $C
