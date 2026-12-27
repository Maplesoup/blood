# actors

Typed actors for Blood that run on a few workers, survive their crashes, and spread over a cluster.
A prototype: Linux x86-64 with glibc, library builds only, not reviewed for production.

    @derive(bind.Pack) struct Account { paid: u64 }
    @derive(bind.Pack) enum Order { Pay { amount: u64 } }

    impl actors.Letter for Order { fn buffer(m: Order) -> Option<[u8]> { .Some([]) } }
    impl actors.Actor<Order> for Account {
        fn fresh(_key: u64) -> Account { Account { paid: 0u64 } }
        fn handle(mut s: Account, key: u64, move m: Order, mut out: actors.Outbox<Order>) { .. }
    }

    let p = actors.pool_new<Account, Order>(50_000u64, 2u64, actors.Limits {})
    actors.tell(p, 42u64, .Pay { amount: 1u64 })     // starts account 42 where it belongs

By itself a pool opens every shard (`pool_open_all`) and runs (`pool_run`). As a node it is run by `serve`,
which joins a cluster and opens the shards that are its share. `apps/actordemo` does both.

## Files, networks and timers

A handler asks for a job, and carries on. Workers of their own do it, and exactly one message comes back:
the job's answer, or `otherwise` if the job trapped or its time ran out. An ask leaves only if the handler
succeeds, like any message.

    out.ask(.Write { path, text }, 300u64, .NoAnswer)          // in a handler: at most 300ms
    out.after(1000u64, .Tick)                                  // or just a message to itself, later

    fork { actors.io_run(p, 16u64) { key, job => write_out(job) } }   // beside pool_run or serve

`write_out` may use any service, block, fail or trap.

## Families

An actor may say who looks after it and whom it looks after:

    fn family(key: u64) -> actors.Family {
        if key == TEAM { actors.Family { parent: .Some(BOSS), kids: [TEAM + 1u64, TEAM + 2u64], how: .All } } else { .. }
    }

One that crashes more than `Limits.max` times in a row (at once, where its fall concerns the others) has
fallen: it is held, and its mailbox kept, until its parent restarts it (`.One`), all its kids (`.All`), or it and those
after it (`.Rest`), each with its own kids. More than `max` falls within `window`, and the parent falls too. At the
top everything below is halted, until `pool_revive`. `told(child)` can give the parent a message about it.
It works the same with parent and kids on different nodes, and while they move or a node dies.

- A restarted actor starts at its next message. Nothing runs before that, and kids come back in no set order among themselves.
- An order given again after a node's death can restart an actor twice.
- A family restarts whole or not at all though one node dies meanwhile: a fall is told and a restart called done only
  when another node has the copy, and whoever fell comes back last. If the crash itself was lost with the node,
  the family goes on as it last was. Two nodes dying at once can still leave one half restarted.
- Kids come back before their parent.
- A handler that is running finishes before its actor is restarted or halted.

## Parts


- `pool.blood`: mailboxes, workers, crashes, and opening, closing and emptying shards.
- `cluster.blood`: membership and ordered links. `grid.blood`: which node holds which shard. Neither has
  a socket, thread or clock, so their tests run whole clusters on a simulated network.
- `tree.blood`: families: falls, restarts and halts.
- `node.blood`: the pool, the grid and real sockets together.
- `hosts/region.c`: memory regions, linked into the host program. Needs `BLOOD_RT_NOCACHE=1`.

    blood test pkg/actors/cluster_tests.blood --seeds 0:500
    blood test pkg/actors/grid_tests.blood --seeds 0:250
    BLOOD_THREADS=64 blood test pkg/actors/pool_tests.blood --seeds 0:200
    BLOOD_THREADS=64 blood test pkg/actors/ask_tests.blood --seeds 0:100
    sh apps/actordemo/hosts/build.sh && sh apps/actordemo/hosts/try_cluster.sh
    BLOOD_THREADS=64 blood test pkg/actors/tree_tests.blood --seeds 0:50
    KILL=1 sh apps/actordemo/hosts/try_tree.sh       # families restart while a node dies
    sh apps/actordemo/hosts/try_asks.sh              # answers follow actors to a node that joins
    KILL=1 sh apps/actordemo/hosts/bench_cluster.sh   # what a death under load costs; without KILL, speed

What to know:

- A message is handled at most once, unless `retry` is set and the actor crashed on it. Messages from one
  sender can change places while their actor moves.
- Changed actors are copied to a second node every 5ms, one copy each however often they changed. A node that
  dies takes with it the changes since, and the messages on their way to it. Those not yet sent go to its heir.
- Messages between nodes that are ready at the same moment share a frame, and none waits for company. A worker with
  nothing else to do writes its own to the connection. While a worker sleeps, the thread that reads a message
  runs the actor it is for, and another goes on reading if that takes more than 10ms or so.
- `Limits.spin` keeps such a thread awake for so long after a message. 20us halved a lone hop with a core for every
  node (13us to 6.5us), and made it slower with fewer cores than nodes.
  `NodeSpec.window` (1,024) is how many may be on their way to one node: more for a longer way, fewer to lose less.
- A crashed actor starts afresh, and stays so when it moves.
- `Letter.buffer` must name every heap buffer of a message or answer `.None`, which copies it.
- Handlers do no I/O themselves: they ask for it, as above.
- `otherwise` means no answer came in time, not that nothing was done: a job already begun is not stopped.
  Make a job safe to do twice before asking for it again.
- Asks and timers live on the node where they were made, and are lost if it dies.

## Against Elixir 1.20.5 on OTP 29 and Pony 0.78.2

Two cores, all nodes on one machine, medians, December 2026. `apps/actordemo/beam` and `apps/actorlab` have the programs.

| | Blood | Elixir | Pony |
|---|---|---|---|
| a message to a random actor, 100 in flight | 0.17us | 1.15us | 0.53us |
| the same, 1,000 in flight | 0.19us | 0.68us | 0.20us |
| 10,000 families of four restarted | 0.14s | 0.57s | |
| 2M payments over three nodes, no backups | 2.4s | 2.8s | |
| the same, every state kept on a second node | 2.6s | 6.3s | |
| one message at a time over three nodes, a hop | 17us | 15us | |

Elixir has no backups of its own: here each process sends its state to a twin once it has emptied its mailbox. Its
restarts run each child's `init`; Blood's wait for the next message. Pony has neither nodes nor restarts.
