#!/bin/sh
# Five machines, each a process with a folder of its own, that keep three copies: they find each other, lose their leader again and again while eight write, lose a
# disk, have one that rots, and are made anew from a backup.   sh apps/quorum/check.sh [FOLDER WITH quorum]
set -eu; cd "$(dirname "$0")/../.."; D=$(mktemp -d /tmp/quorum.XXXXXX); echo "in $D"; mkdir "$D/bin"
if [ -n "${1:-}" ]; then cp "$1/quorum" "$D/bin/"; else blood build quorumapp.main --release -o "$D/bin/quorum" > "$D/build.log" 2>&1 || { tail -5 "$D/build.log"; exit 1; }; fi
cd "$D"; Q="$D/bin/quorum"; echo "something only we know" > key; echo other > nokey; P0=""; P1=""; P2=""; P3=""; P4=""
trap 'kill -9 $P0 $P1 $P2 $P3 $P4 2>/dev/null || true' EXIT
B=${BASE:-7710}; NEAR="127.0.0.1:$B,127.0.0.1:$((B+1)),127.0.0.1:$((B+2)),127.0.0.1:$((B+3)),127.0.0.1:$((B+4))"
bad() { echo "FAILED: $1"; q state || true; tail -n 3 n*.log; exit 1; }
q() { "$Q" "$@" --near "$NEAR" --key key; }
up() { "$Q" serve --file "n$1.db" --addr "127.0.0.1:$((B+$1))" --near "$NEAR" --key key --place "rack$(($1 % 4))" --gone 4 --compare 60 --backup backup --backup-every 5 >> "n$1.log" 2>&1 & eval "P$1=$!"; }
leader() { q state | sed -n 's/^127.0.0.1:\([0-9]*\).*leads.*/\1/p'; }
# So many of all are there, and so many of them are spare.
until_state() { t=0; until S=$(q state 2>/dev/null) && [ "$(echo "$S" | grep -c '^127')" = "$1" ] && [ "$(echo "$S" | grep -c spare)" = "$2" ] && ! echo "$S" | grep -q 'SILENT'; do sleep 0.3; t=$((t+1)); [ $t -lt ${3:-150} ] || bad "there should be $1, $2 of them spare"; done; }
echo "one or two alone begin nothing"; up 0; up 1; sleep 3; [ ! -e n0.db ] || [ "$(python3 -c "import sqlite3;print(sqlite3.connect('n0.db').execute('select count(*) from facts').fetchone()[0])")" = 0 ] || bad "it should wait for the third"
echo "three do, and more are spare"; up 2; until_state 3 0; up 3; up 4; until_state 5 2
q put a 1; [ "$(q get a)" = 1 ]; q once a 2 2>/dev/null && bad "there was one"; q once b "two words"; [ "$(q list)" = "a
b" ] || bad list; q drop b; q get b 2>/dev/null && bad "it was dropped"
if "$Q" get a --near "$NEAR" --key nokey 2> /dev/null; then bad "with another key nobody gets in"; fi
q bench; q hammer --writers 1 --seconds 3; q hammer --writers 32 --seconds 3 || bad "all should be there"
echo "whoever leads is killed, or stopped for a while, six times while eight write"
q hammer --writers 8 --seconds 45 > hammer.out 2>&1 & H=$!; sleep 1
for i in 1 2 3 4 5 6; do L=$(leader); N=$((L-B)); eval "X=\$P$N"; if [ $((i % 3)) = 0 ]; then kill -STOP $X; sleep 3; kill -CONT $X; else kill -9 $X; sleep 2; up $N; fi; sleep 4; done
wait $H || { cat hammer.out; bad "something is missing"; }; echo "   $(cat hammer.out)"; until_state 5 2
echo "a disk is lost, and later that of whoever leads"
for w in other leads; do L=$(leader); N=$((L-B)); [ $w = leads ] || N=$(( (N+1) % 5 )); eval "kill -9 \$P$N"; rm -f n$N.db n$N.db-wal n$N.db-shm; sleep 1; up $N; sleep 3; until_state 5 2; [ "$(q get a)" = 1 ] || bad "a should be there"; done
echo "one has a record that is not what was written"; L=$(leader); N=$(( (L-B+1) % 5 )); eval "kill -9 \$P$N"; sleep 0.5
python3 - "n$N.db" <<'X'
import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute("update records set value=x'39' where key='a'"); assert c.total_changes>0; c.commit(); c.execute('pragma wal_checkpoint(truncate)'); c.close()
X
up $N; t=0; until ls n$N.db.bad-* > /dev/null 2>&1; do sleep 0.5; t=$((t+1)); [ $t -lt 80 ] || bad "it should have been found"; done; until_state 5 2; [ "$(q get a)" = 1 ] || bad "a should be 1"
sleep 3; python3 - "$B" <<'X' || bad "all should have the same"
import sqlite3,glob
r={f:sqlite3.connect(f).execute("select key,value from records where gen=(select value from facts where name='gen') order by key").fetchall() for f in sorted(glob.glob('n?.db'))}
v=list(r.values()); assert len(v)==5 and all(x==v[0] for x in v), [(f,len(x)) for f,x in r.items()]
print('   the same',len(v[0]),'records in five files, which SQLite itself can read')
X
echo "all are gone, and it begins again from a backup"; sleep 6; for i in 0 1 2 3 4; do eval "kill -9 \$P$i"; done; sleep 0.5; mkdir old; mv n*.db* old/
Z=$(ls backup/*.db | tail -1); q restore "$Z" --file n0.db --addr "127.0.0.1:$B" --place rack0 || bad restore; for i in 0 1 2 3 4; do up $i; done; until_state 5 2; [ "$(q get a)" = 1 ] || bad "a should be there again"
echo "all stop at once and start again"; for i in 0 1 2 3 4; do eval "kill -9 \$P$i"; done; sleep 1; for i in 0 1 2 3 4; do up $i; done; until_state 5 2; [ "$(q get a)" = 1 ] || bad "a should still be there"
q state; echo "quorum: ok"
