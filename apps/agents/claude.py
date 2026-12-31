#!/usr/bin/env python3
"""Stands in for the `claude` command, so that agents can be tried without a subscription. Each token is another subscription, with sessions of its own
in FAKE/<token>. `FAKE/<token>/spent`: it has used up its share. A step takes three seconds, and two at once in the same folder is a mistake."""
import json, os, sys, time, uuid
F, token = os.environ["FAKE"], os.environ.get("CLAUDE_CODE_OAUTH_TOKEN", "")
home = f"{F}/{token}"
a = sys.argv[1:]
if a[:2] == ["auth", "status"]:
    ok = os.path.isdir(home) and token != ""
    print(json.dumps({"loggedIn": ok, "authMethod": "api_key" if "ANTHROPIC_API_KEY" in os.environ else "oauth_token" if ok else "none"})); sys.exit(0 if ok else 1)
def log(x): open(f"{F}/log", "a").write(x + "\n")
def end(**x): print(json.dumps({"type": "result", "subtype": "success", "session_id": sid, "usage": {"input_tokens": 3, "output_tokens": 2}, **x})); sys.exit(1 if x["is_error"] else 0)
assert "-p" in a and a[a.index("--output-format") + 1] == "json" and "ANTHROPIC_API_KEY" not in os.environ
said, sid, was = sys.stdin.read(), str(uuid.uuid4()), ""
if "--resume" in a:
    sid = a[a.index("--resume") + 1]
    if not os.path.exists(f"{home}/{sid}"): print(f"No conversation found with session ID: {sid}", file=sys.stderr); sys.exit(1)
    was = open(f"{home}/{sid}").read()
if os.path.exists(f"{home}/spent"): log(f"{token} spent"); end(is_error=True, terminal_reason="api_error", result="You've hit your session limit")
try:
    os.kill(int(open("at-work").read()), 0); log("two at once")
except (OSError, ValueError): pass
open("at-work", "w").write(str(os.getpid()))
log(f"{token} begins {'again' if was else 'new'}")
time.sleep(3)
os.remove("at-work")
open(f"{home}/{sid}", "w").write(was + said)
log(f"{token} ends")
know = was + said
end(is_error=False, result=" ".join(w for w in ("apple", "pear", "plum") if w in know) + (" after a loss" if "is lost" in know else "") + " done")
