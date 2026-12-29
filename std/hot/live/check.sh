#!/bin/sh
# Loads real libraries into a running program with threads: good ones, and one of each kind to be refused.
#   sh std/hot/live/check.sh [OTHER_BLOOD]     from anywhere in the repository; OTHER_BLOOD is another build of the compiler
set -eu; cd "$(dirname "$0")/../../.."; D=$(mktemp -d); trap 'rm -r "$D"' EXIT; OTHER=${1:-}
mkdir "$D/std"; cp -r std/. "$D/std/"; find "$D/std" -name '*_tests.blood' -delete
echo 'Workspace { members: ["std", "shop", "one", "two", "keeps", "odd", "none", "plain", "host"] }' > "$D/workspace.blood"
pack() { mkdir "$D/$1"; echo "Package { name: \"$1\", entry: \"$1.$2\"$3 }" > "$D/$1/package.blood"; }
FFI=', deps: [Dep { name: "shop" }], ffi: Ffi { symbols: ["blood_library"] }'
pack shop main ''
cat > "$D/shop/main.blood" <<'B'
namespace shop
pub struct shop.Day { year: u64, name: str, seen: Vec<u64> }
/// What each version of the shop has.
@derive(Copy) pub struct shop.Shop { version: u64, pay: fn(u64, u64) -> u64, total: fn(shop.Day) -> str, open: fn(mut shop.Day), age: fn() -> u64, bad: fn(u64) -> u64 }
@derive(Copy) pub struct shop.Other { version: u64 }
B
lib() { # NAME VERSION FACTOR
  pack "$1" blood_library "$FFI"
  cat > "$D/$1/main.blood" <<B
namespace $1
fn pay(who: u64, n: u64) -> u64 { who + n * $3u64 }
fn total(d: shop.Day) -> str { "\${d.name} \${d.year} after \${d.seen.len()} by version $2" }
fn open(mut d: shop.Day) { d.year += $2u64; d.seen.push(d.year); d.name = "\${d.name}!" }
fn age() -> u64 needs { std.sys.Clock } { let a = std.sys.Clock.now(); std.sys.Clock.sleep(std.time.millis(2)); (std.sys.Clock.now() - a) / 1_000_000u64 }
fn bad(n: u64) -> u64 { let none: Vec<u64> = []; none[n] }
@export("blood_library") pub fn blood_library(at: std.ffi.MutPtr<u64>) {
    provide { std.sys.Clock.Live } { std.hot.offer(at, shop.Shop { version: $2u64, pay, total, open, age, bad }) }
}
B
}
lib one 1 10; lib two 2 100
pack odd blood_library "$FFI"
printf 'namespace odd\n@export("blood_library") pub fn blood_library(at: std.ffi.MutPtr<u64>) { std.hot.offer(at, shop.Other { version: 3u64 }) }\n' > "$D/odd/main.blood"
pack none blood_library "$FFI"
printf 'namespace none\n@export("blood_library") pub fn blood_library(_at: std.ffi.MutPtr<u64>) { }\n' > "$D/none/main.blood"
# One that hands over a layer with state must not build.
pack keeps blood_library "$FFI"
cat > "$D/keeps/main.blood" <<'B'
namespace keeps
service Count { fn next() -> u64 }
layer Counter: Count { let n: std.sync.Atomic<u64> = std.sync.Atomic.new(0u64); fn next() -> u64 { n.fetch_add(1u64, .Relaxed) } }
@derive(Copy) struct Offer { f: fn() -> u64 }
fn next() -> u64 needs { Count } { Count.next() }
@export("blood_library") pub fn blood_library(at: std.ffi.MutPtr<u64>) { provide { Counter } { std.hot.offer(at, Offer { f: next }) } }
B
HOST='
fn crash(s: shop.Shop, heard: std.sync.Atomic<u64>) { let bad = s.bad; for i in 0u64..1000u64 { if std.tasks.catch_trap({ => let _ = bad(i) }) != 0u8 { let _ = heard.fetch_add(1u64, .Relaxed) } } }
fn open(name: str) -> str needs { std.sys.Fs } { try { let _ = std.hot.load<shop.Shop>("../$name.so")?; "loaded" } catch { e => match e { .Unreadable => "unreadable", .NoLibrary => "no library", .NoHost => "no host", .OtherBlood => "other blood", .NoOffer => "no offer", .OtherTypes => "other types", .Refused => "refused", .Unsupported => "unsupported" } } }
pub fn main() needs { std.sys.Host } {
    for name in ["missing", "text", "own", "odd", "none", "cut", "short", "other", "changed"] { std.sys.Stdio.eprintln("$name: ${open(name)}") }
    provide { std.tasks.Tasks = std.tasks.PoolTasks } {
        let ok = try {
            let shops: Vec<shop.Shop> = [std.hot.load<shop.Shop>("../one.so")?, std.hot.load<shop.Shop>("../two.so")?, std.hot.load<shop.Shop>("../one.so")?]
            let day = shop.Day { year: 2000u64, name: "Monday".clone(), seen: [] }
            for s in shops { let (pay, open, total) = (s.pay, s.open, s.total); open(mut day); std.sys.Stdio.eprintln("${pay(1u64, 2u64)} ${total(day)}") }
            let a = shops[0].age
            std.sys.Stdio.eprintln("services: ${a() >= 2u64}")
            // Crashes on many threads at once, each heard where it was called.
            let heard = std.sync.Atomic.new(0u64)
            scope {
                let a = fork { crash(shops[0], heard) }
                let b = fork { crash(shops[1], heard) }
                let c = fork { crash(shops[2], heard) }
                crash(shops[0], heard)
                std.tasks.Task.join_ok(move a); std.tasks.Task.join_ok(move b); std.tasks.Task.join_ok(move c)
            }
            std.sys.Stdio.eprintln("crashes heard: ${heard.load(.Relaxed)}")
            true
        } catch { _ => false }
        if !ok { std.sys.Stdio.eprintln("a good library was not loaded") }
    }
}'
pack host main ', deps: [Dep { name: "shop" }]'; echo "namespace host$HOST" > "$D/host/main.blood"
pack plain main ', deps: [Dep { name: "shop" }]'; echo "namespace plain$HOST" > "$D/plain/main.blood"
cd "$D"
build() { "$@" > log 2>&1 || { cat log; exit 1; }; }
for n in one two odd none; do build blood build $n.blood_library --release --emit dylib -o $n.so; done
if blood build keeps.blood_library --release --emit dylib -o keeps.so > log 2>&1; then echo "FAILED: a layer with state was handed over"; exit 1; fi
build blood build one.blood_library --release --emit cdylib -o own.so
build blood build host.main --release --export-rt -o hostx
build blood build plain.main --release -o plainx
echo text > text.so; head -c 60000 one.so > cut.so; head -c -100 one.so > short.so
if [ -n "$OTHER" ]; then build "$OTHER" build one.blood_library --release --emit dylib -o other.so
else sed 's/__blood_runtime_[0-9a-f]\{8\}/__blood_runtime_00000000/g' one.so > other.so; fi
sed -i 's/year: u64, name/year: u64, month: u64 = 1u64, name/' shop/main.blood; build blood build one.blood_library --release --emit dylib -o changed.so
cd host; ../hostx 2> ../got || { cat ../got; exit 1; }; (../plainx 2>&1 || true) | grep '^odd' >> ../got
cat > ../want <<'W'
missing: unreadable
text: no library
own: no library
odd: other types
none: no offer
cut: refused
short: refused
other: other blood
changed: other types
21 Monday! 2001 after 1 by version 1
201 Monday!! 2003 after 2 by version 2
21 Monday!!! 2004 after 3 by version 1
services: true
crashes heard: 4000
odd: no host
W
diff ../want ../got && echo "libraries: ok"
