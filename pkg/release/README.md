# release

Changes a program for its next release while it runs. It works for any program; what is particular to some of them is an *extra*.

A program needs one function, and nothing else for its releases:

```blood
namespace shop

@derive(release.Part) pub shareable service Prices { fn of(item: u64) -> u64 { item * 3u64 } }

pub fn run(seat: release.Seat) needs { release.Host, Prices } {
    // Answers whoever calls on port 8088, until another release takes over.
    release.serve(seat, 8088u16) { c => answer(c, Prices.of(7u64)) }
}
```

```sh
release build shop                 # releases/shop-1.so, then shop-2.so and so on, or why it could not follow the last one
release run releases/shop-1.so     # stays
release upgrade releases/shop-2.so # a trial of 10 seconds beside the old one, then all of it
release rollback                   # back to the one before; during an upgrade, call it off
release status
release check releases/shop-3.so   # whether it could take over, without changing anything
release changes shop               # which parts have new code since the last release
```

`release build` writes the rest of the library for each release: who provides what `run` needs, and what it says of itself.

## What `run` does

- `release.serve(seat, port) { c => .. }` answers callers, several at a time. The port stays open from one release to the next, and
  everyone who came to the old one is still answered by it.
- `release.keep_on(seat) { => .. }` does something over and over.
- Anything else looks at `release.leaving(seat)` and returns soon after that is true.
- `needs { release.Host }` is the machine: files, network, clock, processes, tasks. What else `run` needs is either a `Part`, or is
  provided inside `run`.

## Parts

A service with `@derive(release.Part)` is left out of a release when nothing that its code can reach has changed. The new release calls
the code in the library that has it, so keep earlier libraries beside the new one: what is missing or altered is asked for by
name. Such a service is `shareable`, has its bodies where it is declared, and its functions neither need nor fail. A service without
the mark is simply in every release.

A change to Blood itself, `std` or this package makes every part count as changed.

## What is checked

- Before any code runs: the same build of Blood, a whole file, the same types, the extras that it uses.
- A release follows the one that runs, or goes back to the one before it.
- On trial one caller in four goes to the new release. It is taken back by itself, watched or not, when it crashes as a whole, comes to its
  end, cannot have its port, or crashes more than five times and more than twice as often as the old one meanwhile.

An upgrade goes on when whoever gave the order has gone. Before it begins, `release` also looks whether there is memory for both releases, and
whether the one that runs is well.

## Signed releases

`release key` makes `.release/key`, for whoever makes releases, and `release.pub`, which goes with the program. From then on `release
build` signs, and `release run` and `upgrade` refuse whatever is not signed with that key. It uses `std.crypto`, which has not been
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
- Each release stays in memory until the program ends.

`sh apps/release/check.sh` tries all this on a web server that is called all the time, and `check_actors.sh` on a bank of actors.
