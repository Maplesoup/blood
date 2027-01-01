"""Makes a repository of its own of each library: `python3 tools/split_libraries.py FOLDER`.

The libraries are written here, and FOLDER/blood-cells and so on are made from that: change nothing there. Each keeps the same folders as
here, so that the checks run as they are. What a library needs of the others, and of Blood, its `setup.sh` fetches, each at one commit.
With `--push` what has changed is sent to GitHub. Run it on a commit that is on GitHub already, as Blood is fetched from there.
"""
import os, re, shutil, subprocess, sys

OWNER = "https://github.com/Maplesoup"
LIBS = {  # in the order in which they build on each other
    "capsule": (["pkg/capsule", "apps/capsule"], "Lets a command loose on a folder while the real files stay as they are. For coding agents, tests and trying things. Linux, written in Blood."),
    "graft": (["pkg/graft", "pkg/cells_graft", "pkg/graft_signed", "apps/graft"], "Puts a new version into a program while it runs, and takes it back if it does badly. Live upgrades for Blood programs."),
    "cells": (["pkg/cells", "apps/bank", "apps/poke", "apps/actordemo", "apps/actorlab"], "Actors for Blood: small units that each do one job and talk by messages, survive crashes and work across machines."),
    "marrow": (["pkg/marrow", "apps/marrow"], "Finds an actor by its name on any machine, and starts it elsewhere when its machine dies. Like Horde for Elixir, for Blood."),
    "helix": (["pkg/helix", "apps/helix"], "Saves data on several machines at once, so that losing one loses nothing. Raft and SQLite inside your Blood program."),
    "cortex": (["pkg/cortex", "apps/cortex"], "AI agents that carry on when their machine dies. They spread work over machines and run it in sandboxes. Written in Blood."),
}
run = lambda *a, **k: subprocess.check_output(a, text=True, **k).strip()
root = run("git", "rev-parse", "--show-toplevel")
os.chdir(root)
out, push = os.path.abspath(sys.argv[1]), "--push" in sys.argv
head = run("git", "rev-parse", "HEAD")
if run("git", "status", "--porcelain", "--untracked-files=no"): sys.exit("commit first")
files = run("git", "ls-files").splitlines()

pack = {}  # name: (folder, what it depends on)
for f in files:
    if re.match(r"(pkg|apps)/.*package\.blood$", f):
        t = open(f).read()
        n = re.search(r'name:\s*"([^"]+)"', t)
        if n: pack[n[1]] = (os.path.dirname(f), re.findall(r'Dep\s*{\s*name:\s*"([^"]+)"', t))
owner = {d: lib for lib, (dirs, _) in LIBS.items() for d in dirs}
inside = lambda f, d: f == d or f.startswith(d + "/")


def needed(dirs):
    """The folders, `pkg/x` or `apps/x`, that these need and do not have, and those of all packages."""
    todo, seen = [n for n, (d, _) in pack.items() if any(inside(d, x) for x in dirs)], set()
    # Whatever is checked as a whole program is built with graft, with what its check copies.
    for d in dirs:
        for f in files:
            if inside(f, d) and f.endswith(".sh"):
                t = open(f).read()
                if "graftctl" in t: todo.append("graftctl")
                for m in re.findall(r"for p in ([a-z_ ]+);", t): todo += [n for n in m.split() if n in pack]
                todo += [n for n in re.findall(r"\bpkg/(\w+)", t) if n in pack]
    while todo:
        n = todo.pop()
        if n in seen or n not in pack: continue
        seen.add(n); todo += pack[n][1]
    tops = {"/".join(pack[n][0].split("/")[:2]) for n in seen}
    return sorted(t for t in tops if t not in dirs), sorted({pack[n][0] for n in seen} - {"std"})


GET = '''#!/bin/sh
# Fetches what this library is built with into this folder: run it once, and again after `git pull`. Nothing of it is part of this repository.
set -eu; cd "$(dirname "$0")"
get() { # ADDRESS COMMIT FOLDER...: these folders as they were at that commit
  url=$1; at=$2; shift 2; t=$(mktemp -d); git -C "$t" init -q
  git -C "$t" config core.sparseCheckout true; for d in "$@"; do echo "/$d/"; done > "$t/.git/info/sparse-checkout"
  git -C "$t" fetch -q --depth 1 --filter=blob:none "$url" "$at"; git -C "$t" -c advice.detachedHead=false checkout -q FETCH_HEAD
  for d in "$@"; do rm -rf "./$d"; mkdir -p "$(dirname "$d")"; cp -r "$t/$d" "$d"; done; rm -rf "$t"; echo "  $* from $url"; }
'''
START = '''## Getting started

{blood}

```sh
git clone {owner}/blood-{lib} && cd blood-{lib}
sh setup.sh                    # fetches what it is built with into this folder
blood test pkg/{lib}
```

{checks}Your own program goes into a folder under `apps`. It is listed in `workspace.blood`, and has {dep} in its `package.blood`.

'''
STOCK = "Install [Blood](https://blood-lang.org) 0.0.30, and [bubblewrap](https://github.com/containers/bubblewrap) 0.11 or later."
OURS = f'''It needs a Blood with a few additions, which is in [Maplesoup/blood]({OWNER}/blood/tree/actors-proto), on the branch `actors-proto`. To build that takes about ten minutes, and 16 GB of memory with some swap, on Linux with
Clang 23: the steps are in [the workflow that does it]({OWNER}/blood/blob/actors-proto/.github/workflows/proto-compiler.yml). Put the `blood` that comes out of it in your path.'''


def readme(lib):
    t = open(f"pkg/{lib}/README.md").read()
    t = t.replace("It needs the Blood of this branch, which has a few additions to the standard library and the compiler: see [getting started](../../README.md#getting-started).", "It needs a Blood with a few additions: see [getting started](#getting-started).")
    checks = [f for f in files if any(inside(f, d) for d in LIBS[lib][0]) and re.search(r"/check\w*\.sh$", f)]
    what = "".join(f"sh {c}\n" for c in checks)
    s = START.format(blood=STOCK if lib == "capsule" else OURS, owner=OWNER, lib=lib, dep=f'`Dep {{ name: "{lib}", .. }}`', checks=f"These try it for real, as whole programs:\n\n```sh\n{what}```\n\n" if checks else "")
    i = t.index("\n## ") + 1  # after what it is for comes how to get it
    i = t.index("\n## ", i) + 1
    return links(t[:i] + s + t[i:], lib, "")


def links(t, lib, here):
    for x in LIBS: t = t.replace(f"](../{x})", f"]({OWNER}/blood-{x})" if x != lib else "](.)").replace(f"](../{x}/README.md)", f"]({OWNER}/blood-{x})")
    t = t.replace("](../../apps/", "](apps/").replace("](NOTICE.md)", f"](pkg/{lib}/NOTICE.md)")
    t = re.sub(r"\]\(\.\./(\w+)\)", r"](https://github.com/anomalyco/blood/tree/v0.0.30/pkg/\1)", t)
    return re.sub(r"`pkg/(cells|marrow|helix|graft|capsule|cortex)`", lambda m: f"[{m[1]}]({OWNER}/blood-{m[1]})" if m[1] != lib else m[0], t)


at = {}
for lib, (dirs, about) in LIBS.items():
    repo = f"{out}/blood-{lib}"
    if not os.path.exists(repo):
        if subprocess.run(["git", "clone", "-q", f"{OWNER}/blood-{lib}", repo], stderr=subprocess.DEVNULL).returncode: run("git", "init", "-q", "-b", "main", repo)
    for e in os.listdir(repo):
        if e != ".git": shutil.rmtree(f"{repo}/{e}") if os.path.isdir(f"{repo}/{e}") else os.remove(f"{repo}/{e}")
    for f in files:
        if any(inside(f, d) for d in dirs) and f not in (f"pkg/{lib}/README.md", f"pkg/{lib}/GUIDE.md"):
            os.makedirs(os.path.dirname(f"{repo}/{f}"), exist_ok=True); shutil.copy2(f, f"{repo}/{f}")
    put = lambda name, text: open(f"{repo}/{name}", "w").write(text)
    put("README.md", readme(lib))
    if os.path.exists(f"pkg/{lib}/GUIDE.md"): put("GUIDE.md", links(open(f"pkg/{lib}/GUIDE.md").read(), lib, ""))
    put("LICENSE", open("LICENSE").read().replace("Copyright (c) 2026 Anomaly", "Copyright (c) 2026 Maplesoup\nCopyright (c) 2026 Anomaly, for what comes from Blood and opencode"))
    (others, members), mine = needed(dirs), {}
    for d in others: mine.setdefault(owner.get(d, "blood"), []).append(d)
    mine.setdefault("blood", []).insert(0, "std")
    s = GET
    for o, ds in mine.items():
        stock = lib == "capsule" and o == "blood"
        s += f"get {'https://github.com/anomalyco/blood' if stock else OWNER + '/blood' + ('' if o == 'blood' else '-' + o)} {run('git', 'rev-parse', 'v0.0.30^{commit}') if stock else head if o == 'blood' else at[o]} {' '.join(ds)}\n"
    put("setup.sh", s + 'echo "ready"\n'); os.chmod(f"{repo}/setup.sh", 0o755)
    put(".gitignore", "# What setup.sh fetches, and what is built.\n" + "".join(f"/{d}/\n" for d in ["std"] + others) + "/releases/\n/.graft/\n")
    put("workspace.blood", "/// A program of your own is one more of these.\nWorkspace {\n    members: [\n" + "".join(f'        "{m}",\n' for m in ["std"] + members) + "    ]\n}\n")
    git = lambda *a: run("git", "-C", repo, *a)
    git("add", "-A")
    if git("status", "--porcelain"): git("-c", "user.name=Maplesoup", "-c", "user.email=Maplesoup@users.noreply.github.com", "commit", "-q", "-m", f"From Maplesoup/blood at {head[:9]}")
    at[lib] = git("rev-parse", "HEAD")
    if push: git("push", "-q", f"{OWNER}/blood-{lib}", "HEAD:main")
    print(f"{lib:8} {at[lib][:9]}  {about}\n         needs {' '.join(others) or 'nothing but std'}")
