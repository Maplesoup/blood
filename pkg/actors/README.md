# actors

Typed actors for Blood that run on a few workers, survive their crashes, and spread over a cluster.
A prototype: Linux x86-64 with glibc, not reviewed for production.

An actor is a service whose functions take its state first. There are no messages to declare:

    @derive(bind.Pack) pub struct Account { paid: u64, seen: u64 }

    @derive(actors.Actor)
    pub service Bank {
        fn start(_me: actors.Id) -> Account { Account { paid: 0, seen: 0 } }

        // Told: returns nothing.
        fn pay(mut s: Account, amount: u64) { s.paid += amount }

        // Asked: what it returns is the answer.
        fn balance(s: Account) -> u64 { s.paid }

        // Sends: takes `out`. Here it asks another account, and says who gets the answer.
        fn check(mut _s: Account, other: actors.Id, mut out: actors.Out<Account>) {
            Bank.ask_balance(mut out, other, std.time.millis(500), Bank.then_checked(other))
        }

        // Gets an answer: takes `actors.Reply`, and then whatever was given to `then_checked`.
        fn checked(mut s: Account, reply: actors.Reply<u64>, _other: actors.Id) {
            match reply { .Got(n) => s.seen = n, .TooLate => (), .Down => () }
        }
    }

| A function `x` that | is used in an actor by | and outside actors by |
|---|---|---|
| returns nothing | `Bank.send_x(mut out, to, ..)`, or to itself later `Bank.after_x(mut out, delay, ..)` | `Bank.pool_send_x(bank, to, ..)` |
| returns something | `Bank.ask_x(mut out, to, .., within, then)` | `Bank.pool_ask_x(bank, to, .., within)`, which waits and returns the `Reply` |
| takes a `Reply` | `Bank.then_x(..)`, as the `then` of an ask | |

- The state, and every type that is sent, derives `bind.Pack`. `Option`, `Vec` and `Map` of such types will do.
- A function may also take `me: actors.Id`, its own. `actors.id(7)` makes one, whose `number` is 7; an actor starts when first used.
  Ids compare by number: `a == b`, `a < b`. An actor may send to and ask itself.
- What a function sends leaves when it has finished, and not at all if it crashes. It cannot wait for an answer: the
  actor goes on with other things, and the answer comes to the function named with `then_`. What that needs to know,
  pass to `then_x(..)`; what others may change meanwhile, look up in the state again.
- Every question ends once: `Got` the answer, `TooLate`, or `Down` when the other crashed on it or is halted. After
  `TooLate` it may still be carried out. If the node of the other dies first, it ends `TooLate`.
- An actor that crashes starts afresh, and still gets the answers to what it asked before: `then_x(..)` brings along
  what it was given, but what the old state held is gone.
- The order is always: `out`, whom to ask, what the function takes, how long to wait, who gets the answer.
- For several things under way at once, keep a `Map` in the state and pass its key to `then_x(..)`.
- In Blood `let` can be changed (there is no `let mut`), and a call that changes an argument says so: `tidy(mut s)`.
- `child_fell(mut s, child: actors.Id)` and `family(me: actors.Id) -> actors.Family` are for families, below.

Running some on one node, as in a test:

    test "an account adds up" {
        provide { std.sys.Clock.Live, actors.Room.Plain, std.tasks.Tasks = std.tasks.PoolTasks } {
            let paid = actors.local(actors.Limits {}) { bank: actors.Pool<Bank.Msg> =>
                Bank.pool_send_pay(bank, actors.id(1), 5)
                actors.settle(bank)
                Bank.pool_ask_balance(bank, actors.id(1), std.time.seconds(5))
            }
            assert paid is .Got(5)
        }
    }

`settle` waits until everything sent has been handled and answered. The block runs among other tasks, so it returns what
it finds and the test asserts on that. As a node, a pool is run by `serve` (see `apps/actordemo`).

## Files, networks and timers

A function of an actor may not wait for anything. Slow work is a job: a service of its own, whose layer may use what
it likes.

    @derive(actors.Jobs)
    pub shareable service Disk { fn save(path: str, text: str) -> bool }

    layer Disk.Live: Disk needs { std.sys.Fs } {
        fn save(path: str, text: str) -> bool { try { std.sys.write_text(path, text)?; true } catch { _ => false } }
    }

    // In an actor, with `fn saved(mut s: Account, reply: actors.Reply<bool>)`:
    actors.run(mut out, Disk.job_save("a.txt", "text"), std.time.seconds(2), Bank.then_saved())

`actors.local_with(limits, { job => Disk.perform(job) }) { bank: .. => .. }` runs a pool that does them.

## Families

An actor may say who looks after it and whom it looks after:

    fn family(me: actors.Id) -> actors.Family {
        if me == TEAM { actors.Family { parent: .Some(BOSS), kids: [actors.id(11), actors.id(12)], how: .All } } else { .. }
    }

One that crashes more than `Limits.max` times in a row (at once, where its fall concerns the others) has
fallen: it is held, and its mailbox kept, until its parent restarts it (`.One`), all its kids (`.All`), or it and those
after it (`.Rest`), each with its own kids. More than `max` falls within `window`, and the parent falls too. At the
top everything below is halted, until `pool_revive`. A `child_fell` tells the parent about it.
It works the same with parent and kids on different nodes, and while they move or a node dies.

- A restarted actor starts at its next message. Nothing runs before that, and kids come back in no set order among themselves.
- An order given again after a node's death can restart an actor twice.
- A family restarts whole or not at all though one node dies meanwhile: a fall is told and a restart called done only
  when another node has the copy, and whoever fell comes back last. If the crash itself was lost with the node,
  the family goes on as it last was. Two nodes dying at once can still leave one half restarted.
- Kids come back before their parent.
- A handler that is running finishes before its actor is restarted or halted.

## Parts

- `api.blood`: what a writer of actors uses. `derive.blood`: how a service becomes an actor.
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
    bash apps/actordemo/hosts/ask_cluster.sh         # questions between nodes, and that every one is answered
    KILL=1 sh apps/actordemo/hosts/bench_cluster.sh   # what a death under load costs; without KILL, speed

What to know:

- A message is handled at most once, unless `retry` is set and the actor crashed on it. Messages from one
  sender can change places while their actor moves.
- Changed actors are copied to a second node every 5ms, one copy each however often they changed. A node that
  dies takes with it the changes since, and the messages on their way to it. Those not yet sent go to its heir.
- Messages between nodes that are ready at the same moment share a frame, and none waits for company. A worker with
  nothing else to do writes its own to the connection. While a worker sleeps, the thread that reads a message
  runs the actor it is for, and another goes on reading if that takes more than 10ms or so.
- `NodeSpec.window` (1,024) is how many may be on their way to one node: more for a longer way, fewer to lose less.
- `Limits.spin` keeps such a thread awake for so long after a message. 20us halved a lone hop with a core for every
  node (13us to 6.5us), and made it slower with fewer cores than nodes.
- A crashed actor starts afresh, and stays so when it moves.
- All actors of a pool are of one kind. Different kinds cannot send to each other yet.
- A job already begun is not stopped when its time is up. Make a job safe to do twice before asking for it again.
- Asks and timers live on the node where they were made, and are lost if it dies.

## Against Elixir 1.20.5 on OTP 29 and Pony 0.78.2

Two cores, all nodes on one machine, medians, December 2026. `apps/actordemo/beam` and `apps/actorlab` have the programs.

| | Blood | Elixir | Pony |
|---|---|---|---|
| a message to a random actor, 100 in flight | 0.23us | 1.15us | 0.53us |
| the same, 1,000 in flight | 0.24us | 0.68us | 0.20us |
| 10,000 families of four restarted | 0.14s | 0.57s | |
| 2M payments over three nodes, no backups | 2.4s | 2.8s | |
| the same, every state kept on a second node | 2.6s | 6.3s | |
| one message at a time over three nodes, a hop | 17us | 15us | |
| one question and answer at a time over three nodes | 33us | | |

Elixir has no backups of its own: here each process sends its state to a twin once it has emptied its mailbox. Its
restarts run each child's `init`; Blood's wait for the next message. Pony has neither nodes nor restarts.
