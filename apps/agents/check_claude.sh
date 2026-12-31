#!/bin/sh
# Agents whose steps are done by Claude Code, on three nodes that are each signed in with a subscription of their own. `claude.py` stands in for the
# command. With a folder as its argument it uses what has been built there.   sh apps/agents/check_claude.sh [FOLDER]
set -eu; OLD=${1:-}; cd "$(dirname "$0")/../.."; R=$PWD; D=$(mktemp -d /tmp/claudes.XXXXXX); echo "in $D"; P1=""; P2=""; P3=""
trap 'kill -9 $P1 $P2 $P3 2>/dev/null || true' EXIT
if [ -n "$OLD" ]; then cp -r "$OLD/release" "$OLD/agents" "$OLD/releases" "$OLD/release.pub" "$OLD/.release" "$D/"; cd "$D"; else
  blood build releasectl.main --release --export-rt -o "$D/release" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  blood build agentsapp.main --release -o "$D/agents" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
  cd "$D"; mkdir -p src/pkg src/apps; cp -r "$R/std" src/; for p in agents actors release web http tls html diff schedule verify; do cp -r "$R/pkg/$p" src/pkg/; done; cp -r "$R/apps/agents" src/apps/
  cd src; echo 'Workspace { members: ["std", "pkg/*", "pkg/tls/io", "apps/*"] }' > workspace.blood
  "$D/release" key > ../said; "$D/release" group > ../said; "$D/release" build apps/agents > ../said 2>&1 || { cat ../said; exit 1; }
  cp -r releases release.pub .release ../; cd ..; fi
A="$D/release"; L="$D/releases/agentsapp-1.so"
bad() { echo "FAILED: $1"; for i in 1 2 3; do echo "node $i:"; tail -5 "$D/n$i/run.log"; done; cat "$W/fake/log" || true; show 7 || true; exit 1; }
for i in 1 2 3; do mkdir -p n$i/.release; cp release.pub n$i/; cp .release/group n$i/.release/; done
# A key in the environment has to be kept from the command.
node() { i=$1; shift; cd "$D/n$i"; FAKE="$W/fake" ANTHROPIC_API_KEY=not-this-one "$A" run "$@" --at 127.0.0.1 > run.log 2>&1 & P=$!; cd "$D"; sleep 1.5; }
begin() { echo "$1"; W="$D/w$2"; mkdir -p "$W/app" "$W/talks" "$W/fake"; for t in $3; do mkdir "$W/fake/$t"; done; kill -9 $P1 $P2 $P3 2>/dev/null || true; sleep 1.5
  for i in 1 2 3; do rm -f n$i/.release/nodes n$i/.release/last; printf t$i > n$i/token
    echo "{\"name\":\"m$i\",\"talks\":\"$W/talks\",\"folders\":[\"$W/app\"],\"model\":\"claude-code\",\"claude\":{\"program\":\"$R/apps/agents/claude.py\",\"token\":\"$D/n$i/token\"}}" > n$i/agents.json; done
  node 1 "$L" --port 8100; P1=$P; node 2 --port 8200 --join 127.0.0.1:8100; P2=$P; node 3 --port 8300 --join 127.0.0.1:8200; P3=$P; sleep 3; }
say() { (cd n1; "$D/agents" say "$1" "$2") || bad say; }
show() { (cd "$D/n1"; "$D/agents" show "$1"); }
rested() { (cd n1; timeout 60 "$D/agents" wait "$1") || bad "agent $1 should be at rest"; show "$1" > "$W/shown$1"; }
has() { grep -qx "$2" "$W/shown$1" || bad "agent $1 should have said: $2"; }
until_log() { t=0; while ! grep -q "$1" "$W/fake/log" 2>/dev/null; do sleep 0.1; t=$((t+1)); [ $t -lt 400 ] || bad "should log: $1"; done; }
alone() { ! grep "two at once" "$W/fake/log" || bad "two at once in the same folder"; }
begin "a talk goes on, whichever machine has the next step" 0 "t1 t2 t3"
say 7 apple; rested 7; has 7 "apple done"; say 7 pear; rested 7; has 7 "apple pear done"; say 7 plum; rested 7; has 7 "apple pear plum done"; alone; sed 's/^/   /' "$W/fake/log"
begin "a node dies while its Claude Code is at work" 1 "t1 t2 t3"; say 7 apple; until_log begins; K=$(sed -n 's/^t\(.\) begins.*/\1/p' "$W/fake/log" | head -1); eval kill -9 \$P$K; rested 7; has 7 "apple after a loss done"; alone
! grep -q "^t$K ends" "$W/fake/log" || bad "what the dead node had begun should have been stopped"; sed 's/^/   /' "$W/fake/log"
begin "two subscriptions are used up" 2 "t1 t2 t3"; touch "$W/fake/t1/spent" "$W/fake/t3/spent"; for w in apple pear plum; do say 7 $w; rested 7; done; has 7 "apple pear plum.* done"; ! grep "t[13] begins" "$W/fake/log" || bad "spent"
[ "$(grep -c spent "$W/fake/log")" -le 2 ] || bad "a machine that is spent should rest"; sed 's/^/   /' "$W/fake/log"
begin "one machine is signed in, and the others are not" 3 "t2"; say 7 apple; rested 7; has 7 "apple done"; ! grep "t[13] " "$W/fake/log" || bad "not signed in"
begin "no machine is signed in" 4 ""; say 7 apple; t=0; until show 7 | grep -q "did not finish: no machine"; do sleep 1; t=$((t+1)); [ $t -lt 60 ] || bad "it should give up"; done; echo "   ok: it gives up after about $t seconds"
echo "as on Kubernetes: nodes find each other, name themselves, and get their token as a file that changes"
kill -9 $P1 $P2 $P3 2>/dev/null || true; sleep 1.5; W="$D/w5"; mkdir -p "$W/app" "$W/talks" "$W/fake/old" "$W/fake/new" "$W/bin" "$W/secrets" "$W/claude"; ln -s "$A" "$W/bin/release"
printf '#!/bin/sh\nfor i in 1 2 3; do echo "127.0.0.$i STREAM"; done\n' > "$W/bin/getent"; chmod +x "$W/bin/getent"; cp release.pub .release/group "$W/secrets/"; printf old > "$W/claude/token"
pod() { mkdir -p "$W/pod$1"; cd "$W/pod$1"; echo "{\"talks\":\"$W/talks\",\"folders\":[\"$W/app\"],\"model\":\"claude-code\",\"claude\":{\"program\":\"$R/apps/agents/claude.py\",\"token\":\"$W/claude/token\"}}" > agents.json
  PATH="$W/bin:$PATH" FAKE="$W/fake" SECRETS="$W/secrets" NODES=agents-nodes POD_IP=127.0.0.$1 POD_NAME=agents-$(($1 - 1)) RELEASE="$L" setsid sh "$R/apps/agents/k8s/start.sh" > run.log 2>&1 & P=$!; cd "$D"; }
pod 3; P3=-$P; pod 2; P2=-$P; pod 1; P1=-$P; for i in 1 2 3; do mv n$i old$i; ln -s "$W/pod$i" n$i; done
t=0; until (cd n1; "$A" status 2>/dev/null) | grep -q "^node 3\|at 3\|3 nodes"; do sleep 1; t=$((t+1)); [ $t -lt 60 ] || { (cd n1; "$A" status) || true; bad "three should be there"; }; done
say 7 apple; rested 7; has 7 "apple done"; printf new > "$W/claude/token"; say 7 pear; rested 7; has 7 "apple pear done"; alone
[ "$(cut -d' ' -f1 "$W/fake/log" | uniq | tr '\n' ' ')" = "old new " ] || bad "the new token should be used without a restart"; sed 's/^/   /' "$W/fake/log"
echo "agents with Claude Code, on nodes: ok"
