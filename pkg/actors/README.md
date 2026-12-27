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

- `pool.blood`: mailboxes, workers, crashes, and opening, closing and emptying shards.
- `cluster.blood`: membership and ordered links. `grid.blood`: which node holds which shard. Neither has
  a socket, thread or clock, so their tests run whole clusters on a simulated network.
- `node.blood`: the pool, the grid and real sockets together.
- `hosts/region.c`: memory regions, linked into the host program. Needs `BLOOD_RT_NOCACHE=1`.

    blood test pkg/actors/cluster_tests.blood --seeds 0:500
    blood test pkg/actors/grid_tests.blood --seeds 0:250
    BLOOD_THREADS=64 blood test pkg/actors/pool_tests.blood --seeds 0:200
    sh apps/actordemo/hosts/build.sh && sh apps/actordemo/hosts/try_cluster.sh

What to know:

- A message is handled at most once, unless `retry` is set and the actor crashed on it. Messages from one
  sender can change places while their actor moves.
- A node that dies takes with it what it had not yet copied: the last few changes, and messages on their way.
- A crashed actor starts afresh, though its last copy may come back if the shard then moves.
- `Letter.buffer` must name every heap buffer of a message or answer `.None`, which copies it.
- Handlers are pure: they cannot do I/O yet.
