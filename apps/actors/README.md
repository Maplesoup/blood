# actors

Runs a system of actors and changes it for another release while it runs. How to write one is in
[`pkg/actors/README.md`](../../pkg/actors/README.md), under "A new release while it runs".

- `core.blood` is the part that stays: it loads libraries with `std.hot.Library`, has one system take over from another, and
  takes a bad one back. It alone knows how far a change has got, so the command that asked for it may go away at any time.
- `main.blood` has the commands. They talk to the core on a port of this machine, with a password from `.actors/orders`.
- `words.blood` compares what two releases say they are made of, and `history.blood` writes the migration.
- `sh apps/actors/check.sh` tries all of it on a busy bank, `live/bank.txt`.
