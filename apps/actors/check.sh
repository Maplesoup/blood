#!/bin/sh
# Everything `actors` does, on a bank that is busy all the time: 200 tills pay 5,000 accounts and ask them, 400,000 times.
# A good release takes over and is rolled back; one that crashes, in an actor or beside them, one whose `up` crashes and one whose `down` does are
# taken back; and the command is killed during a trial. The money must add up each time.   sh apps/actors/check.sh
# Takes about ten minutes.
set -eu; cd "$(dirname "$0")/../.."; R=$PWD; D=$(mktemp -d); P=""
trap 'kill -9 $P 2>/dev/null; rm -r "$D"' EXIT
blood build actorctl.main --release --export-rt -o "$D/actors" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
mkdir -p "$D/std" "$D/pkg" "$D/bank"; cp -r std/. "$D/std/"; cp -r pkg/actors "$D/pkg/"; find "$D/std" "$D/pkg" -name '*_tests.blood' -delete
cd "$D"; A="$D/actors"
echo 'Workspace { members: ["std", "pkg/actors", "bank"] }' > workspace.blood
echo 'Package { name: "bank", deps: [Dep { name: "actors", allow_ffi: true }], ffi: Ffi { symbols: ["blood_library", "actors_*"] } }' > bank/package.blood
bad() { echo "FAILED: $1"; [ -f said ] && cat said; [ -f run.log ] && head -20 run.log; exit 1; }
expect() { grep -q "$1" said || bad "expected: $1"; }
refuse() { if timeout 100 "$@" > said 2>&1; then bad "$* should not work"; fi; }

# Release 1 is the bank before it had currencies and postcodes.
sed -e 's/, post: str }/ }/' -e 's/currency: str, //' -e 's/payments: u64 = 0, //' -e 's/currency: "GBP", //' -e 's/, post: "LS1"//' -e 's/, post: "YO1"//' -e 's/; s.payments += 1//' \
  -e '/fn rename/d' -e 's/ ${s.homes\[0\].post}; ${s.ref}; ${s.currency}/; ${s.ref}/' -e 's/Leeds unknown; account number $i; GBP/Leeds; account number $i/' -e 's/ME: u64 = 2u64/ME: u64 = 1u64/' "$R/apps/actors/live/bank.txt" > bank/main.blood
$A migration bank > said; $A release bank > said || bad "release 1"; cp -r bank/history h1

# Without a migration, or with holes in it, there is no release 2.
cp "$R/apps/actors/live/bank.txt" bank/main.blood
refuse $A release bank; expect "the state of .bank.Bank. has changed since release 1"
$A migration bank > said || bad migration; expect "fill in"
refuse $A release bank; expect fill_in
# Nor when a message is no longer what release 1 sends.
sed -i 's/fn pay(mut s: Acc, n: u64) { s.paid += n;/fn pay(mut s: Acc, m: str) { let n = m.len(); s.paid += n;/; s/msg_pay(1u64)/msg_pay("1")/' bank/main.blood
rm -r bank/history; cp -r h1 bank/history; refuse $A migration bank; expect "give the new one a name of its own"

make() { # NAME, an edit of the program, an edit of the steps
  rm -r bank/history; cp -r h1 bank/history; sed -e "$2" "$R/apps/actors/live/bank.txt" > bank/main.blood; $A migration bank > said 2>&1 || bad "$1"
  sed -i -e 's/currency: fill_in()/currency: "GBP"/' -e 's/payments: fill_in()/payments: 0/' -e 's/post: fill_in()/post: "unknown"/' -e "$3" bank/history/change.blood
  $A release bank > said 2>&1 || bad "$1"; mv releases/bank-2.so "releases/$1.so"; }
make good '' ''; expect 'new code: Bank$'; expect 'left out: Till$'
# One with a kind that is new, whose actors get 500 orders at once and more all the time.
make bar 's/^@derive(actors.Kinds)/@derive(bind.Pack) pub struct Tab { n: u64 = 0 }\n@derive(actors.Actor)\npub service Bar {\n    fn start(_me: actors.Id<Tab>) -> Tab { Tab {} }\n    fn order(mut s: Tab, n: u64) { s.n += n }\n    fn total(s: Tab) -> u64 { s.n }\n}\n&/; s/Till(Till.Msg) }/Till(Till.Msg), Bar(Bar.Msg) }/; s/^fn begin(.*{$/&\n    if !first { for i in 0u64..500u64 { actors.pool_send(p, Bar.id(i), Bar.msg_order(1u64)) }; let sum = 0u64; for i in 0u64..500u64 { if actors.pool_ask(p, Bar.id(i), Bar.msg_total(), std.time.seconds(20)) is .Got(n) { sum += n } }; let _ = try std.sys.Fs.write("bar", std.bytes.of_str("$sum")) }/; s/^    while !actors.pool_over(p) {/&\n        actors.pool_send(p, Bar.id(actors.pool_handled(p) % 500u64 + 1_000u64), Bar.msg_order(1u64))/' ''
expect "new code: Bank, Bar$"
make crash 's/fn balance(s: Acc) -> u64 { s.paid }/fn balance(s: Acc) -> u64 { let none: Vec<u64> = []; if s.paid % 50 == 49 { none[s.paid] } else { s.paid } }/' ''
# Release 3 has new code for the tills alone, and takes that of the bank, which crashes, from release 2.
cp releases/crash.so releases/bank-2.so
sed -i -e 's/ME: u64 = 2u64/ME: u64 = 3u64/' -e 's/fn tally(s: Desk) -> (u64, u64) { (/fn tally(s: Desk) -> (u64, u64) { let _ = s.x; (/' bank/main.blood
$A migration bank > said || bad "release 3"; $A changes bank > said || bad changes; expect "Bank is as in .bank-2.so"; expect "Till has new code"
$A release bank > said || bad "release 3"; expect "new code: Till$"; expect "left out: Bank$"
make whole 's/^    while !actors.pool_over(p) {/&\n        if ME == 2u64 \&\& !first { std.sys.Clock.sleep(std.time.millis(200)); let none: Vec<u64> = []; let _ = none[ME] }/' ''
make up '' 's/^pub fn acc_up(.*{$/&\n    let none: Vec<u64> = []\n    let _ = if s.ref == "account number 77" { none[0] } else { 0 }/'
make down '' 's/^pub fn acc_down(.*{$/&\n    let none: Vec<u64> = []\n    let _ = if s.ref == "account number 78" { none[0] } else { 0 }/'

begin() { echo "$1"; rm -rf .actors count counted; $A run releases/bank-1.so --port 7950 > run.log 2>&1 & P=$!; sleep 1.3; }
total() { n=0; t=0; while [ $n -lt 4 ] && [ $t -lt 300 ]; do t=$((t+1)); if $A status | grep "in charge" | grep -q " 0 questions"; then n=$((n+1)); else n=0; fi; sleep 0.2; done
  printf %s "$1" > count; t=0; while [ ! -f counted ] && [ $t -lt 100 ]; do sleep 0.2; t=$((t+1)); done; cp counted said; expect "$2"; $A status > last; kill -9 $P; wait $P 2>/dev/null || true; P=""; }
WHOLE="paid 400000 answered 400000 silent 0 homes 5000"
begin "a good release takes over"; $A upgrade releases/good.so --trial 1 > said || bad upgrade; expect "work for 5200 of 5200"; total 2 "$WHOLE"
begin "there and back, twice"; for i in 1 2; do $A upgrade releases/good.so --trial 0 > said || bad upgrade; $A rollback > said || bad rollback; done; total 1 "$WHOLE"
begin "one that crashes is taken back"; refuse $A upgrade releases/crash.so --trial 5; expect "taken back: .* actors crashed"; total 1 "homes 5000"
begin "one that crashes beside its actors is taken back"; refuse $A upgrade releases/whole.so --trial 3; expect "taken back: what runs beside"; total 1 "$WHOLE"
begin "one whose up crashes is taken back"; refuse $A upgrade releases/up.so --trial 1; expect "taken back: its steps"; total 1 "$WHOLE"
begin "one whose down crashes is taken back"; refuse $A upgrade releases/down.so --trial 1; expect "taken back: its steps"; total 1 "$WHOLE"
begin "a kind that is new, there and back"; rm -f bar; $A upgrade releases/bar.so --trial 1 > said || bad upgrade; for i in 1 2 3 4 5 6 7 8 9; do [ -f bar ] || sleep 1; done; [ "$(cat bar)" = 500 ] || bad "500 orders"
$A rollback > said || bad rollback; total 1 "$WHOLE"
echo "code from two libraries at once, and a crash in what was left out"; rm -f releases/bank-2.so
refuse $A run releases/bank-3.so --port 7950; expect "is not there: keep the two together"
cp releases/good.so releases/bank-2.so; refuse $A run releases/bank-3.so --port 7950; expect "that is another file now"
cp releases/crash.so releases/bank-2.so; rm -rf .actors count counted; $A run releases/bank-3.so --port 7950 > run.log 2>&1 & P=$!; sleep 1.3
total 3 "silent [1-9]"; [ "$(awk '{print $4 + $6}' said)" = 400000 ] || bad "every question ends"
begin "nobody watches the trial any more"; $A upgrade releases/good.so --trial 60 > /dev/null 2>&1 & K=$!; sleep 1.5; kill -9 $K; sleep 1; $A status > said; expect "on trial"; $A rollback > said || bad rollback
P=$(pgrep -f "$A run" | head -1); total 1 "$WHOLE"
echo "actors: ok"
