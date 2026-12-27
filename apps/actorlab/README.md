# actorlab: an actor system prototype for Blood

Prototype, not a library: one closed `Msg` type, Linux x86-64 and glibc only, library builds only.

- `engine.blood`: workers, mailboxes, outbox, restart limits, crash recovery.
- `behaviour.blood`: the actors under test. `bench.blood`: the timed scenarios.
- `engine_tests.blood`: seeded crash schedules. `main.blood`, `review.blood`: the first trap experiments.
- `hosts/region.c`: per-actor memory regions, as a `malloc` replacement in the host.
- `beam/bench.exs`: the same workloads in Elixir.

From the repository root:

    blood test apps/actorlab/engine_tests.blood --seeds 0:2000
    sh apps/actorlab/hosts/build.sh
    BLOOD_RT_NOCACHE=1 /tmp/actorbench KIND N M SIZE WORKERS RETRY MAXCRASH BATCH REPEAT
    elixir apps/actorlab/beam/bench.exs

`BLOOD_RT_NOCACHE=1` is required: Blood's free lists would pass one actor's block to another unseen.
`BLOOD_THREADS` bounds how many workers and spares can run at once.
Run the tests without `BLOOD_RT_NOCACHE`: the VM tests refuse to start with it set.

A worker runs an actor it just woke itself (up to 64 in a row) instead of queueing it for any worker.
Every other ready actor goes on its worker's own lane; idle workers steal up to half of another's, and
sends from outside use a lane of their own. `enqueue` and `next_actor` hold the wake-up rule: raise
`idle`, look once more, then sleep. Bench kind 7 sends to random actors, a fairer test than the ring,
where messages bunch up on neighbours.

Number crunching and C calls (`crunch.blood`, `hosts/crunch.c`, `beam/crunch.exs`): link `crunch.c` and
`natives.c` with the static library and a stub for each `actorlab_region_*` function. For BEAM, build
`crunch_nif.c` with `natives.c` as a shared library and pass its path, without `.so`, as `NIF`.

Pony (`pony/`): compile `hosts/natives.c` and `pony/rss.c` into `/tmp/ponylib/libactorlab_natives.a`, then
`ponyc -o /tmp -b ponybench pony` and `/tmp/ponybench WORKLOAD ARGS`: `idle N`, `token|hop|hop8 ACTORS HOPS
IN_FLIGHT`, `data ACTORS HOPS BYTES`, `hog COUNT`, `crunch`. Probes are stamped with when they were due.

Mailboxes are `std.sync.Mailbox` (`std/sync/mailbox.blood`): four messages inline, the rest in a locked
spill queue. When workers sit in one turn for 2 ms while others wait, `run_all` starts spare workers in
their place, up to 32, and the operating system shares out the cores. That needs a wide pool: the host
sets `BLOOD_THREADS=64` unless told otherwise. `hosts/build.sh` deletes old output first, so a refused
build can never be measured by mistake.


The clustering that grew here now lives in `pkg/actors`, a library for any state and message type, with
`apps/actordemo` as an example. This folder keeps the first engine, its benchmarks and the comparisons.
