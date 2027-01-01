"""What a check depends on, as one number: `python3 .github/proto-inputs.py sh apps/quorum/check.sh`.

The packages that it names and all that those depend on, `std`, the compiler, and the workflow. Guides do not count.
"""
import hashlib, re, subprocess, sys

ls = [l.split("\t") for l in subprocess.check_output(["git", "ls-files", "-s"], text=True).splitlines()]
known = {}
for _, f in ls:
    if re.match(r"(pkg|apps)/.*package\.blood$", f):
        t = open(f).read()
        name = re.search(r'name:\s*"([^"]+)"', t)
        if name: known[name[1]] = (f[: -len("package.blood")], re.findall(r'Dep\s*{\s*name:\s*"([^"]+)"', t))
dirs = [a.rstrip("/") + "/" for a in sys.argv[1:] if re.match(r"(pkg|apps)/", a) and not a.endswith(".sh")]
# A whole program is checked with the release tool.
for a in sys.argv[1:]:
    if a.endswith(".sh"): dirs += [a.rsplit("/", 1)[0] + "/", "apps/release/"] + [f"pkg/{n}/" for n in re.findall(r"\bpkg/(\w+)", open(a).read())]
todo, seen = [n for n, (d, _) in known.items() if d in dirs], set()
if not todo: sys.exit("no package in: " + " ".join(sys.argv[1:]))
while todo:
    n = todo.pop()
    if n in seen: continue
    seen.add(n)
    if n in known: todo += known[n][1]
roots = ["std/", "compiler/", ".github/workflows/proto-compiler.yml", ".github/proto-inputs.py"] + dirs + [known[n][0] for n in seen if n in known]
h = hashlib.sha256(" ".join(sys.argv[1:]).encode())
for what, f in sorted(ls, key=lambda x: x[1]):
    if f.startswith(tuple(roots)) and not f.endswith(".md"): h.update(f"{what} {f}\n".encode())
print(h.hexdigest()[:24])
print("depends on: " + " ".join(sorted(seen)), file=sys.stderr)
