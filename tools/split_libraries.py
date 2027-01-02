"""Makes a repository of its own of each library: `python3 tools/split_libraries.py FOLDER`.

The libraries are written here, and FOLDER/blood-cells and so on are made from that: change nothing there. Each keeps the same folders as
here, so that the checks run as they are. What a library needs of the others, and of Blood, its `setup.sh` fetches, each at one commit.
With `--push` what has changed is sent to GitHub. Run it on a commit that is on GitHub already, as Blood is fetched from there.
"""
import os, re, shutil, subprocess, sys

OWNER = "https://github.com/Maplesoup"
# What the repositories are called: this and the name of the library.
BEFORE = "blood-"
# The compilers: what fetches each, with its SHA-256. Ours is published by `.github/workflows/proto-compiler.yml` for a commit whose message says [release].
STOCK_BLOOD = ("https://github.com/anomalyco/blood/releases/download/v0.0.30/blood-0.0.30-linux-x86_64.tar.gz", "634709a5df3dcea0b6922ad6d48c426cfe92987f1457c4a13e678ab4915cf1ab")
OUR_BLOOD = (f"{OWNER}/blood/releases/download/compiler-9a256544b5/blood-linux-x86_64.tar.gz", "a92df261d135424bb41311aae8cb45b0d992886d3b6b13ab57cd9c7efd1a9ca4")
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
                todo += [n for n in re.findall(r"\bblood build (\w+)\.main", t) if n in pack]
                for m in re.findall(r"for p in ([a-z_ ]+);", t): todo += [n for n in m.split() if n in pack]
                todo += [n for n in re.findall(r"\bpkg/(\w+)", t) if n in pack]
    while todo:
        n = todo.pop()
        if n in seen or n not in pack: continue
        seen.add(n); todo += pack[n][1]
    tops = {"/".join(pack[n][0].split("/")[:2]) for n in seen}
    return sorted(t for t in tops if t not in dirs), sorted({pack[n][0] for n in seen} - {"std"})


GET = '''#!/bin/sh
# Fetches what this library is built with into this folder, and the compiler into `bin`: run it once, and again after `git pull`. Nothing of it is part of this repository.
set -eu; cd "$(dirname "$0")"
get() { # ADDRESS COMMIT FOLDER...: these folders as they were at that commit
  url=$1; at=$2; shift 2; t=$(mktemp -d); git -C "$t" init -q
  git -C "$t" config core.sparseCheckout true; for d in "$@"; do echo "/$d/"; done > "$t/.git/info/sparse-checkout"
  git -C "$t" fetch -q --depth 1 --filter=blob:none "$url" "$at"; git -C "$t" -c advice.detachedHead=false checkout -q FETCH_HEAD
  for d in "$@"; do rm -rf "./$d"; mkdir -p "$(dirname "$d")"; cp -r "$t/$d" "$d"; done; rm -rf "$t"; echo "  $* from $url"; }
compiler() { # ADDRESS SHA-256
  [ "$(cat bin/.is 2>/dev/null)" != "$2" ] || return 0
  [ "$(uname -sm)" = "Linux x86_64" ] || { echo "there is a compiler to fetch for Linux on x86-64 only: this is $(uname -sm)" >&2; exit 1; }
  mkdir -p bin; curl -fsSL --retry 3 -o bin/.tar "$1"; echo "$2  bin/.tar" | sha256sum -c --quiet; tar -xzf bin/.tar -C bin blood; rm -f bin/.tar; echo "$2" > bin/.is; echo "  bin/blood from $1"; }
'''
START = '''## Getting started

{blood}

```sh
git clone {owner}/{repo} && cd {repo}
sh setup.sh                    # fetches the compiler and what else it is built with into this folder
export PATH="$PWD/bin:$PATH"
blood test pkg/{lib}
```

{checks}Your own program goes into a folder under `apps`. It is listed in `workspace.blood`, and has {dep} in its `package.blood`.

'''
STOCK = "For Linux on x86-64, with Clang, and [bubblewrap](https://github.com/containers/bubblewrap) 0.11 or later. It works with the ordinary [Blood](https://blood-lang.org) 0.0.30."
OURS = f'''For Linux on x86-64 with glibc 2.38 or later, such as Ubuntu 24.04, and [Clang, LLVM and LLD 23](https://apt.llvm.org). It needs a Blood with a few additions, from [Maplesoup/blood]({OWNER}/blood/tree/actors-proto),
which `setup.sh` fetches.'''
CHECK = '''name: check
# Tries this library as it is in this repository. Made by tools/split_libraries.py in Maplesoup/blood.
on:
  push:
    branches: [main]
    paths-ignore: ['**.md', LICENSE]
  pull_request:
  workflow_dispatch:
permissions:
  contents: read
concurrency:
  group: check-${{ github.ref }}
  cancel-in-progress: true
jobs:
  check:
    runs-on: ubuntu-24.04
    timeout-minutes: 45
    strategy:
      fail-fast: false
      matrix:
        run:
RUNS
    steps:
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4.4.0
        with:
          persist-credentials: false
      - uses: Maplesoup/blood/.github/actions/install-clang-23@HEAD_IS
        with:
          packages: clang-23 lld-23 llvm-23
      - name: Get ready
        run: |
          set -eu
          sh setup.sh
          echo "$PWD/bin" >> "$GITHUB_PATH"; echo /usr/lib/llvm-23/bin >> "$GITHUB_PATH"
BWRAP          sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
      - name: Run
        env:
          BLOOD_JOBS: 4
        run: ${{ matrix.run }}
'''
BWRAP = '''          # The sandbox that Ubuntu has is too old.
          sudo apt-get install -y meson ninja-build libcap-dev > /dev/null
          git clone -q --depth 1 --branch v0.11.0 https://github.com/containers/bubblewrap "$RUNNER_TEMP/bw"
          (cd "$RUNNER_TEMP/bw"; meson setup _b -Dtests=false -Dman=disabled > /dev/null; ninja -C _b > /dev/null; cp _b/bwrap "$GITHUB_WORKSPACE/bin/")
'''


def checks_of(lib):
    """The scripts that try it as whole programs."""
    return [f for f in files if any(inside(f, d) for d in LIBS[lib][0]) and re.search(r"/check\w*\.sh$", f)]


def readme(lib):
    t = open(f"pkg/{lib}/README.md").read()
    t = t.replace("It needs the Blood of this branch, which has a few additions to the standard library and the compiler: see [getting started](../../README.md#getting-started).", "It needs a Blood with a few additions: see [getting started](#getting-started).")
    checks = checks_of(lib)
    what = "".join(f"sh {c}\n" for c in checks)
    s = START.format(blood=STOCK if lib == "capsule" else OURS, owner=OWNER, repo=BEFORE + lib, lib=lib, dep=f'`Dep {{ name: "{lib}", .. }}`', checks=f"These try it for real, as whole programs:\n\n```sh\n{what}```\n\n" if checks else "")
    i = t.index("\n## ") + 1  # after what it is for comes how to get it
    i = t.index("\n## ", i) + 1
    return links(t[:i] + s + t[i:], lib, "")


def links(t, lib, here):
    for x in LIBS: t = t.replace(f"](../{x})", f"]({OWNER}/{BEFORE}{x})" if x != lib else "](.)").replace(f"](../{x}/README.md)", f"]({OWNER}/{BEFORE}{x})")
    t = t.replace("](../../apps/", "](apps/").replace("](NOTICE.md)", f"](pkg/{lib}/NOTICE.md)")
    t = re.sub(r"\]\(\.\./(\w+)\)", r"](https://github.com/anomalyco/blood/tree/v0.0.30/pkg/\1)", t)
    return re.sub(r"`pkg/(cells|marrow|helix|graft|capsule|cortex)`", lambda m: f"[{m[1]}]({OWNER}/{BEFORE}{m[1]})" if m[1] != lib else m[0], t)


at = {}
for lib, (dirs, about) in LIBS.items():
    repo = f"{out}/{BEFORE}{lib}"
    if not os.path.exists(repo):
        if subprocess.run(["git", "clone", "-q", f"{OWNER}/{BEFORE}{lib}", repo], stderr=subprocess.DEVNULL).returncode: run("git", "init", "-q", "-b", "main", repo)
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
        s += f"get {'https://github.com/anomalyco/blood' if stock else OWNER + '/' + ('' if o == 'blood' else BEFORE) + o} {run('git', 'rev-parse', 'v0.0.30^{commit}') if stock else head if o == 'blood' else at[o]} {' '.join(ds)}\n"
    s += "compiler {} {}\n".format(*(STOCK_BLOOD if lib == "capsule" else OUR_BLOOD))
    put("setup.sh", s + 'echo "ready"\n'); os.chmod(f"{repo}/setup.sh", 0o755)
    put(".gitignore", "# What setup.sh fetches, and what is built.\n" + "".join(f"/{d}/\n" for d in ["std"] + others) + "/bin/\n/releases/\n/.graft/\n")
    os.makedirs(f"{repo}/.github/workflows", exist_ok=True)
    runs = ([f"blood test pkg/{lib}"] if any(f.startswith(f"pkg/{lib}/") and f.endswith("_tests.blood") for f in files) else []) + [f"sh {c}" for c in checks_of(lib)]
    sandbox = "pkg/capsule" in dirs + others
    put(".github/workflows/check.yml", CHECK.replace("RUNS", "\n".join(f"          - {r}" for r in runs)).replace("HEAD_IS", head).replace("BWRAP", BWRAP if sandbox else ""))
    put("workspace.blood", "/// A program of your own is one more of these.\nWorkspace {\n    members: [\n" + "".join(f'        "{m}",\n' for m in ["std"] + members) + "    ]\n}\n")
    git = lambda *a: run("git", "-C", repo, *a)
    git("add", "-A")
    if git("status", "--porcelain"): git("-c", "user.name=Maplesoup", "-c", "user.email=Maplesoup@users.noreply.github.com", "commit", "-q", "-m", f"From Maplesoup/blood at {head[:9]}")
    at[lib] = git("rev-parse", "HEAD")
    if push: git("push", "-q", f"{OWNER}/{BEFORE}{lib}", "HEAD:main")
    print(f"{lib:8} {at[lib][:9]}  {about}\n         needs {' '.join(others) or 'nothing but std'}")
