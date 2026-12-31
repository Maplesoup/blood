# agents

Agents that think with a language model, as [actors](../actors). An agent reads and changes files, runs commands, spreads work over all
machines, and starts helpers. It goes on where it was when its node dies, as everything is saved before it is acted on.

A prototype, and a library of its own: `actors` knows nothing of it, and it uses no more of `actors` than any program can. Try it without a key: `sh apps/agents/check.sh` runs three nodes with a pretended model and kills them one by one.

## Run it

Each machine has a folder with `agents.json`:

    {"name": "north", "talks": "/shared/talks", "folders": ["/shared/app"], "key": "/private/key"}

| | |
|---|---|
| `name` | another one for each machine, or the name of the host if you leave it out |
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

## With Claude Code and its subscription

An agent whose model is `claude-code`, or for example `claude-code/opus`, has each step done by the `claude` command on some machine. Claude Code runs as
it is, with its own tools, and goes by the subscription that it is signed in with. In `agents.json`:

    {"talks": "/shared/talks", "folders": ["/shared/app"], "model": "claude-code", "claude": {"token": "/private/token"}}

`token` is a file with what `claude setup-token` says: call that once, where there is a browser, and give the file to every machine. It lasts a year, is
read each time, so that another may take its place at any time, and gets into no actor, no talk and no release. Without it, `CLAUDE_CODE_OAUTH_TOKEN`
counts, or else `claude auth login` on the machine. Keys for the API in the environment are kept from it: they would be used instead, and paid for apart.

- A machine that is not signed in gets no such work. One whose subscription is used up rests for five minutes, and what it was at goes to another.
- If a machine goes away, Claude Code there is stopped and another goes on, which is told that its answer was lost and to look at how things are. After
  three times in a row the agent gives up.
- A step may take two hours. What is said meanwhile is heard at the next step.
- Sessions are on the machine where they were. Another gets all that was said as text, but not what was read and tried.
- Nobody is there to permit anything. Files may be changed, and commands run only as far as its settings permit. `"args"` replaces this:
  `["--dangerously-skip-permissions"]` permits all, and belongs only where nothing can come to harm.
- `"at_once"`: 1 unless you say more. Two in the same folder may get in each other's way.

`sh apps/agents/check_claude.sh` tries all this with a pretended command. [k8s](../../apps/agents/k8s) has what it takes on Kubernetes: the token is a
secret that every new pod gets, and nodes find each other and name themselves.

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
