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

## Clusters

`cluster.blood` is one node's logic with no socket, thread or clock: SWIM-style gossip and failure
detection, plus numbered links. `cluster_tests.blood` runs five of them on a simulated network that loses,
repeats, reorders and splits, while nodes crash and return. `node.blood` runs the same code over UDP
(membership) and TCP (messages, dialled on first use, closed after 30 idle seconds).

    blood test apps/actorlab/cluster_tests.blood --seeds 0:2000
    sh apps/actorlab/hosts/build.sh && sh apps/actorlab/hosts/try_cluster.sh
    elixir --sname a --cookie x apps/actorlab/beam/dist.exs      # needs epmd running

An address is `node << 32 | actor`. A message is delivered at most once and in order per pair of nodes; what
a dead node had not confirmed is counted in `stats.dead`. `hosts/node.c` only uses 127.0.0.1 so far, and a
node talks to at most 12 others at once.

### Placement

`grid.blood` gives keyed actors a home: key to shard by hash, shard to the live node that ranks highest. A
new owner asks everyone before it starts, the old holder hands over the actors with their state, and each
state is copied to the node next in line. `grid_tests.blood` checks it on the simulated network.

    blood test apps/actorlab/grid_tests.blood --seeds 0:250
    sh apps/actorlab/hosts/try_grid.sh

With `quorum` 0 both sides of a split carry on, and the later state wins when they meet. With a quorum only
a majority acts; that rests on timing (`GRACE`), not on a vote. Keyed actors run under the node's one lock,
not on the worker pool, and their state is a counter. Real nodes run with `quorum` 0.
