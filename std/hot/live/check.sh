#!/bin/sh
# Loads real libraries into a running program with threads: a good one twice, and one of each kind to be refused.
#   sh std/hot/live/check.sh     from anywhere in the repository
set -eu; cd "$(dirname "$0")/../../.."; D=$(mktemp -d); trap 'rm -r "$D"' EXIT
mkdir "$D/std"; cp -r std/. "$D/std/"; find "$D/std" -name '*_tests.blood' -delete
echo 'Workspace { members: ["std", "good", "other", "crash", "none", "host"] }' > "$D/workspace.blood"
pack() { mkdir "$D/$1"; echo "Package { name: \"$1\", entry: \"$1.main\"$2 }" > "$D/$1/package.blood"; }
lib() { pack "$1" ', ffi: Ffi { symbols: ["blood_library"] }'
  printf 'namespace %s\n@export("blood_library") pub fn blood_library(at: std.ffi.MutPtr<u64>) {\n    provide { std.sys.Clock.Live } { std.hot.enter(at, "blood-library 1:%s;") { b => %s } }\n}\npub fn main() {}\n' "$1" "$2" "$3" > "$D/$1/main.blood"; }
lib good "shop 1" 'let _ = b.add(1u64, b.get(0u64) * 2u64); while b.get(2u64) == 0u64 { std.sys.Clock.sleep(std.time.millis(1)) }; b.set(3u64, 1u64)'
lib other "shop 2" 'b.set(1u64, 99u64)'
lib crash "shop 1" 'b.set(1u64, 5u64); let none: Vec<u64> = []; b.set(1u64, none[b.get(0u64)])'
pack none ', ffi: Ffi { symbols: ["something"] }'
printf 'namespace none\nconst MARK: str = "blood-library 1:shop 1;"\n@export("something") pub fn something(n: u64) -> u64 { MARK.byte(n).to_u64() }\npub fn main() {}\n' > "$D/none/main.blood"
pack host ''
cat > "$D/host/main.blood" <<'B'
namespace host
fn open(name: str) -> str needs { std.sys.Fs } { try { let _ = std.hot.Library.open("../$name.so", "shop 1")?; "opened" } catch { e => match e { .Unreadable => "unreadable", .OtherContract => "other contract", .Refused => "refused", .NoEntry => "no entry", .Unsupported => "unsupported" } } }
fn said(e: std.hot.Ended) -> str { match e { .Done => "done", .Crashed => "crashed", .Refused => "refused" } }
pub fn main() needs { std.sys.Host } {
    provide { std.tasks.Tasks = std.tasks.PoolTasks } {
        for name in ["missing", "other", "none"] { std.sys.Stdio.eprintln("$name: ${open(name)}") }
        let ok = try {
            // The same file twice: two of them, each with memory of its own, running at once.
            let one = std.hot.Library.open("../good.so", "shop 1")?
            let two = std.hot.Library.open("../good.so", "shop 1")?
            let three = one.again()?
            let bad = std.hot.Library.open("../crash.so", "shop 1")?
            let (a, b, c) = (std.hot.Board.new(), std.hot.Board.new(), std.hot.Board.new())
            a.set(0u64, 21u64); b.set(0u64, 50u64)
            scope {
                let x = fork { one.run(a) }
                let y = fork { two.run(b) }
                while a.get(1u64) == 0u64 || b.get(1u64) == 0u64 { std.sys.Clock.sleep(std.time.millis(1)) }
                std.sys.Stdio.eprintln("while both run: ${a.get(1u64)} ${b.get(1u64)}, crash: ${said(bad.run(c))} after ${c.get(1u64)}")
                a.set(2u64, 1u64); b.set(2u64, 1u64)
                std.sys.Stdio.eprintln("good: ${said(std.tasks.Task.join_ok(move x))} ${said(std.tasks.Task.join_ok(move y))} ${a.get(3u64) + b.get(3u64)}")
            }
            // Ended ones can be run again.
            a.set(2u64, 1u64)
            std.sys.Stdio.eprintln("again: ${said(one.run(a))} ${said(three.run(b))} ${b.get(1u64)}")
            true
        } catch { _ => false }
        if !ok { std.sys.Stdio.eprintln("a good library was not opened") }
    }
}
B
cd "$D"
for n in good other crash none; do blood build $n.main --release --emit cdylib -o "$D/$n.so" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }; done
blood build host.main --release -o "$D/hostx" > "$D/log" 2>&1 || { cat "$D/log"; exit 1; }
cd host; ../hostx 2> ../got || { cat ../got; exit 1; }
cat > ../want <<'W'
missing: unreadable
other: other contract
none: no entry
while both run: 42 100, crash: crashed after 5
good: done done 2
again: done done 200
W
diff ../want ../got && echo "libraries: ok"
