# actors

Runs a system of actors and changes it for another release while it runs. How to write one is in
[`pkg/actors/README.md`](../../pkg/actors/README.md), under "A new release while it runs".

- `core.blood` is the part that stays: it loads libraries with `std.hot.load`, has one system take over from another, and
  takes a bad one back. It alone knows how far a change has got, so the command that asked for it may go away at any time.
- `main.blood` has the commands. They talk to the core on a port of this machine, with a password from `.actors/orders`.
- `words.blood` compares what two releases say they are made of, and `history.blood` writes the migration.
- `code.blood` finds out which kinds of actor have changed, by the hashes that Blood keeps, and builds a release without the
  others in `releases/.build`. `pkg/actors/kept.blood` is how their code is called.
- `region.c` is the memory of actors, for every release alike.
- Build it with `blood build actorctl.main --release --export-rt -o actors`: `--export-rt` lets libraries run on its runtime.
  A release has to be made by the same build of Blood as `actors`, and says so when it is not.
- `sh apps/actors/check.sh` tries all of it on a busy bank, `live/bank.txt`.
