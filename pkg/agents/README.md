# agents

Agents that think with a language model, as [actors](../actors). An agent reads and changes files, runs commands, spreads work over all
machines, and starts helpers. It goes on where it was when its node dies, as everything is saved before it is acted on.

A prototype, and a library of its own: `actors` knows nothing of it, and it uses no more of `actors` than any program can. Try it without a key: `sh apps/agents/check.sh` runs three nodes with a pretended model and kills them one by one.

## Run it

Each machine has a folder with `agents.json`:

    {"name": "north", "talks": "/shared/talks", "folders": ["/shared/app"], "key": "/private/key"}

| | |
|---|---|
| `name` | another one for each machine |
| `talks` | where agents keep what they have been through. All machines have to see the same folder |
| `folders` | what they may work on here. Whoever offers a folder has to have the same files in it, so share these, too |
| `key` | a file with nothing but the Anthropic key. It is read when the node starts, and is in no actor and nothing that is saved |
| `also` | what else there is, such as `["browser"]`. Work that needs it goes only where it is |
| `model`, `system`, `url` | another model, what it is told first, and another place for requests |

    release build apps/agents                                   # see pkg/release
    release run releases/agentsapp-1.so --at 10.0.0.1 --port 8100
    release run --at 10.0.0.2 --port 8100 --join 10.0.0.1:8100  # on another machine
    agents say 7 "Run all tests and fix what fails"             # agent 7, from anywhere that sees `talks`
    agents show 7

What is said to an agent while it works it hears at its next step.

## In a program of your own

`beside.blood` begins with a whole program. An actor says something with
`ctx.ask(agents.Agents.id(7), agents.Agents.msg_say(agents.Input { key, text, .. }), ..)`. The same `key` counts once, so ask again if no answer comes.

## Work

A piece of work is a command, or a tool that works on files. `spread` makes one of each item. Machines take pieces when they have a hand free.

- What is done is saved, and not done again.
- If a machine goes away, what it was at goes to another **only if the model said that this does no harm** (`repeat`). Otherwise the model
  hears that it was interrupted and may have been carried out, and looks for itself.
- A command on a machine whose node has died may still run to its end there.

## What it does not do

- **Commands are not in a sandbox.** They may do whatever the node may. Files are only read and written inside the agent's folder, but a command is
  not bound by that. Whoever may write to `talks` may have commands run.
- Long talks are not summed up: one ends when the model can take no more.
- Answers come whole and not word by word. No pictures. One provider.
- A new release changes agents while they work, and back. The commands that are under way then count as interrupted, as if their machine had gone away.
- `talks` is never tidied.
- The output of a command is held in memory until it ends.

What comes from opencode is in [NOTICE.md](NOTICE.md).
