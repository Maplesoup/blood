# release

Changes a program for its next release while it runs. It works for any program; what is particular to some of them is an *extra*.

A program needs one function, and nothing else for its releases. This is a whole one, `shop/main.blood`, with
`Package { name: "shop", deps: [Dep { name: "release" }] }` in `shop/package.blood` and `"shop"` among the members of `workspace.blood`:

```blood
namespace shop

@derive(release.Part) pub shareable service Prices { fn of(item: u64) -> u64 { item * 3u64 } }

pub fn run(seat: release.Seat) needs { release.Host, Prices } {
    // Answers whoever calls on port 8088, until another release takes over.
    release.serve(seat, 8088u16) { c => answer(c) }
}

/// One line of HTTP. `serve` closes `c` afterwards.
fn answer(c: std.os.Fd) needs { std.sys.Net, Prices } {
    let got = std.bytes.Bytes.new()
    let _ = try std.sys.Net.recv(c, mut got)
    let asked = got.to_str() ?? ""                          // "GET /7 HTTP/1.1 .."
    let body = if asked.starts_with("GET /7 ") { "${Prices.of(7u64)}\n" } else { "no such item\n" }
    let _ = try std.sys.Net.send(c, std.bytes.of_str("HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: ${body.len()}\r\n\r\n$body").view_of())
}
```

```sh
release build shop                 # makes releases/shop-1.so, then shop-2.so and so on, or says why it cannot
release run                        # stays, and runs what was in charge here last, else the newest; ctrl-C or `kill` ends it
release upgrade releases/shop-2.so # a trial of 10 seconds beside the old one, then all of it
release rollback                   # back to the one before; during an upgrade, call it off
release status
release check releases/shop-3.so   # whether it could take over, without changing anything
release changes shop               # which parts have new code
release clean                      # removes files in `releases` that no release needs any more
```

Call them all from the folder that has `workspace.blood`. `release build` writes the rest of the library for each release: who provides what
`run` needs, and what it says of itself. A crash costs one caller, who hears nothing.

## What `run` does

- `release.serve(seat, port) { c => .. }` answers callers, several at a time. The port stays open from one release to the next, and
  everyone who came to the old one is still answered by it.
- `release.keep_on(seat) { => .. }` does something over and over.
- Anything else looks at `release.leaving(seat)` and returns soon after that is true.
- `needs { release.Host }` is the machine: `Fs`, `Clock`, `Process`, `Net`, `Dns`, `Poll`, `Stdio` and `Random` of `std.sys`, and
  `std.tasks.Tasks`. What else `run` needs is either a `Part`, or is provided inside `run`.
- The port that a program answers on is the one that it gives to `serve`. `release run --port`, 7900 if you say nothing, is another matter: only nodes
  of actors use it.

## Parts

A release is several files. Each service with `@derive(release.Part)` is a library of its own, `Prices-1f3a5b7c90.so`, named after all that its
code can reach, and `shop-2.so` is the rest of the program and knows by their hash which others belong to it. So a part that has not changed is
the same file in the next release, only what has changed is built, and a program that is started again has no older code in it.
`releases/shop-2.txt` lists the files of release 2: to run it elsewhere, copy those, and `shop-2.so.sig` if there is one. Such a service is `shareable`, has its bodies where it is declared, and its functions neither need nor fail. A service without
the mark is simply in every release.

A change to Blood itself, `std` or this package makes every part count as changed, and so does one to a library that knows nothing of what the parts are,
such as a web client when they are actors.

## What is checked

- Before any code runs: the same build of Blood, a whole file, the same types, the extras that it uses.
- A release follows the one that runs, or goes back to the one before it. `release build` makes one that follows what is in charge in this
  folder, so after a release was taken back, the next that you build goes on from the one that runs. Where nothing runs it
  follows the last that was built; `--after 1` says otherwise. Numbers are never used twice.
- On trial one caller in four, picked at random, goes to the new release, so a trial sees what is called meanwhile and nothing else: what is
  called rarely needs a longer one, `--trial 60`. It is taken back by itself, watched or not, when it crashes as a whole, comes to its
  end, cannot have its port, or crashes more than five times and more than twice as often as the old one meanwhile.

`.release/last` says which release is in charge, and stays where the program runs. `shop/history` knows all releases that were
built, and belongs with the code. `release clean` keeps the files of the release in charge, of the one before it and of those built since. `release run` alone starts that one again, and another only with `--instead`.

A fix can always go forward: neither how badly the release in charge does, nor whether it has ended, nor messages that nobody understands
any more, keep the next from taking over.

An upgrade goes on when whoever gave the order has gone. Before it begins, `release` also looks whether there is memory for both releases.

## Signed releases

`release key` makes `.release/key`, for whoever makes releases, and `release.pub`, which goes with the program. Do this before
the first release. From then on `release build` signs, and `release run` and `upgrade` refuse whatever is not signed with that key. It uses `std.crypto`, which has not been
audited.

## Extras

An extra is a type with `impl release.Extra`, and says only what it has to say: see `extra.blood` for the stages. It touches no file and
no network; it gets a `Plan` or a `Sight` and hands it on. All checks of all extras are heard, so their order does not matter. The ones that
`release` has are in `apps/release/main.blood`: actors (`pkg/actors_release`) and signatures (`pkg/release_signed`). A release says which it
uses, and a program without one of them refuses it.

This package knows one system. Who carries out a change is a service, `release.Reach`, whose layer here is `release.Alone`; with actors it is
`actors_release.Nodes`, and the same orders are for every node.

## Limits

- Blood itself changes only with a restart. Linux only.
- What a service of your own holds in memory does not move to the next release: keep it in an actor, a file or a database.
- The code of each release stays in memory until the program ends, and is gone when it is started again.

`sh apps/release/check.sh` tries all this on a web server that is called all the time, and `check_actors.sh` on a bank of actors.
