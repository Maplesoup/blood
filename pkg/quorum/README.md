# quorum

Records that are still there when a machine is not. Three machines (or five) keep a copy each, on their own disks, and what has been saved is on most of them before
anybody is told so. For any program: it knows nothing of [actors](../actors) or [agents](../agents). A prototype.

    let a = quorum.around(["10.0.0.1:7000", "10.0.0.2:7000", "10.0.0.3:7000"])
    let c = quorum.calls()
    provide { quorum.Quorum.Remote(a, c, quorum.key_of_text(secret)) } {
        quorum.Quorum.put("orders/17", bytes)?
        let v = quorum.Quorum.get("orders/17")?
    }

| | |
|---|---|
| `put(name, value)` | this is the value now |
| `once(name, value)` | only if there is none yet. `Did.Other`: somebody else was first, with something else |
| `drop(name)` | |
| `get(name)`, `all(beginning)`, `names(beginning)` | as it is now, whoever wrote it. In the order of their names |
| `write([..])` | several `Op`s at once: all or nothing |
| `state()` | who leads, who is silent, and what is wrong |

**When a call comes back, it is saved.** If it fails with `Away`, nobody can tell: it may have been done, or be done a little later. So give what must happen once a name of its own
and use `once`: that may be done again without harm. Each call is tried for half a minute, and is done once however often that takes.

There is no limit for a value, but it goes to all copies: keep to some megabytes, and put files elsewhere.

## The machines

    quorum serve --file /data/quorum.db --addr 10.0.0.1:7000 --near 10.0.0.2:7000,10.0.0.3:7000 --key /private/key --place rack1 --backup /elsewhere

or `quorum.serve(spec, around)` in a program, beside whatever else it does.

- **To begin**, start as many as there are to be copies (`--copies`, 3 if not said, the same on all). Once they are all there, and none of them has anything, they found the group. One that is
  alone, or has lost its disk, never does.
- **More than that are spares.** They have a copy, too, and do not vote. If one that votes is silent for five minutes (`--gone SECONDS`), or comes back with an empty disk at the same
  address, a spare takes its place. So replace a machine by starting another one: there is nothing to tell anybody.
- **With three, one may be lost, and with five, two.** If most are gone nothing can be saved or read until they are back. That is on purpose: two halves that both go on could not be put together
  again.
- `--place`: what a machine goes down with, such as the computer that a pod is on, or a building. Copies are kept in as many places as there are, and `quorum state` warns if losing one would
  be too much.
- `--backup`: once an hour whoever leads puts all there is into a file there, and keeps a day of them. For the day on which too many disks are lost:
  `quorum restore BACKUP --file .. --addr ..` makes a new group of it on one machine. The others join that if their files are gone.
- `--key`: a file with what only these machines know. Who has another one gets no word. What is said is sealed but not encrypted: use a private network.

## What happens if

| | |
|---|---|
| the one that leads dies | the others choose another one after one or two seconds. Calls wait and are then answered |
| it is cut off, and does not know | it can not save or answer anything without most of the others |
| a machine was away | it gets what it has missed |
| a disk gives back something else than was written | found when it is read, and by comparing: each part of the records is looked at every ten minutes or so on all machines. That machine puts its file aside and gets all anew |
| a disk is full | that machine waits and tries again, the others go on |

## How it is made

[Raft](https://raft.github.io/raft.pdf): one leads, all have the same list, and what most have on their disks counts. `node.blood` has the rules, `govern.blood` who is a member and whether all have
the same. Both are only told what came and what time it is. `Disk` is what a member keeps, and may be something else than `Disk.Sqlite`. That is one SQLite file (written by
[bsqlite](../bsqlite), read by any), which waits for the disk each time. `house.blood` is a machine, `wire.blood` how they talk and `client.blood` how one asks.

- `quorum sim 1 200` runs 200 pretended groups in which machines crash, lose disks and are cut apart. `quorum sim 1 10 rot`: disks that rot, too.
- `sh apps/quorum/check.sh`: five real ones. The one that leads is killed over and over while eight write, disks are lost, one rots, all are lost and come back from a backup.

On one computer with two cores and five machines on it: 3.5 ms for a save, 0.3 ms for a read, 1,600 saves a second from 32 at once.

## What it does not do

- One group keeps everything, so all of it has to fit on each machine, and one leads for all.
- IPv4 only.
- A machine that lies is believed. It guards against crashes and bad disks, not against whoever has the key.
