# Six libraries for Blood programs that stay up

**This branch is a prototype of six libraries for [Blood](https://github.com/anomalyco/blood), a young programming language.** With them a program can run on several machines, survive losing one, and be
updated while it runs. They take up ideas that have long proved themselves in Elixir and Erlang, and are made so that a language model can get them right: one way to do each thing, and mistakes that show when
the program is compiled.

They are named after parts of the body, as they work together like one.

| | What it does | If you know |
|---|---|---|
| [**cells**](pkg/cells) | Small units that each do one job and talk by messages. If one crashes it starts again, and the others carry on | Erlang processes, GenServer |
| [**marrow**](pkg/marrow) | Finds one of them by name on any machine, and starts it elsewhere when its machine dies | Horde |
| [**helix**](pkg/helix) | Saves data on several machines at once, so that losing one loses nothing | etcd, rqlite |
| [**graft**](pkg/graft) | Puts a new version into a program while it runs, and takes it back if it does badly | hot code upgrades |
| [**capsule**](pkg/capsule) | Lets a command loose on a folder while the real files stay as they are | containers, for one folder |
| [**cortex**](pkg/cortex) | AI agents that carry on when their machine dies. Built from the other five | |

**Which ones do you need?** Each stands on its own or on those before it. Most programs begin with `cells`. Take `marrow` once there are several machines, `helix` for what must not be lost, and `graft` when you no longer want
to stop it to update it. `capsule` is of use by itself, also as a command.

## Where it stands

It works, and is tried hard: machines are killed, cut off and filled with bad data on every change, and nothing that was said to be saved may be missing. **But it is a prototype.** It has not been reviewed by anybody else,
things will change without notice, what machines say to each other is not encrypted, and Blood itself is at an early stage. Do not trust it with anything that you can not afford to lose. Linux on x86-64 only.

## Getting started

`capsule` works with the ordinary Blood:

```sh
blood build capsuleapp.main --release -o capsule
./capsule open . try-1                       # needs bubblewrap 0.11 or later
./capsule run try-1 'rm -r src; echo oops'   # your real `src` is still there
./capsule changes try-1                      # what it did
./capsule discard try-1
```

The others need the Blood of this branch. For Linux on x86-64 it is [ready to download](https://github.com/Maplesoup/blood/releases), and needs Clang, LLVM and LLD 23. How it is made is in
[the workflow that does it](.github/workflows/proto-compiler.yml). With that `blood` in your path:

```sh
blood build graftctl.main --release --export-rt -o graft    # the command that builds, starts and updates programs
sh apps/helix/check.sh                                      # five machines, here as processes, that lose their leader again and again
sh apps/cortex/check.sh                                     # AI agents whose machines are killed, with a pretended model
```

Then read about [cells](pkg/cells), which the others build on, and its [guide](pkg/cells/GUIDE.md) before you write code with it. Small programs to start from are in [`apps/marrow`](apps/marrow), [`apps/helix`](apps/helix) and [`apps/cortex`](apps/cortex).

MIT licence, as Blood. Parts of `cortex` follow [opencode](pkg/cortex/NOTICE.md).

---

*From here on this is the README of Blood itself, by [Anomaly](https://github.com/anomalyco/blood).*

<div align="center">

<img src="docs/assets/blood.svg" alt="Blood" width="320">

**A stupidly fast language for building anything.**

[Website](https://blood-lang.org) · [Get started](#get-started) · [Guide](docs/guide/README.md) · [Examples](examples/README.md)

</div>

<p align="center">
  <a href="README.md">English</a> |
  <a href="README.zh.md">简体中文</a> |
  <a href="README.zht.md">繁體中文</a>
</p>

https://github.com/user-attachments/assets/57507bdd-90f0-4909-9957-9301376fa681

> [!WARNING]
> **Blood is early pre-alpha and will change a lot, with no backward compatibility before 1.0.**
> The ownership checker has [known gaps](.github/SECURITY.md#what-blood-does-and-doesnt-protect). For cryptography and TLS, see [Cryptography and TLS](#cryptography-and-tls).

Blood is a general-purpose programming language. It compiles to native code and WebAssembly.

- **Incremental checks.** `blood check` reuses earlier results, and `blood test` skips tests whose results can't have changed. In Blood's own 3.6 million lines, checking a one-line change to a compiler function took about 0.2 seconds.
- **Easy to test.** Functions list the services they use, such as the file system or the clock, so tests can replace them. The compiler resolves service calls at compile time.
  - **Property-based testing** runs a test with generated input and shrinks failures to small examples.
  - **Model checking** tests a condition in every reachable state of a finite model, using the [`verify`](pkg/verify/) library.
- **Memory safety.** Blood checks ownership at compile time, with no garbage collector and no lifetime parameters.
- **Structured concurrency.** Tasks can race, run in parallel or have a time limit. A scope waits for all of its tasks before it returns.
- **Compile-time code generation.** `@derive` generates JSON, command-line and HTTP code.
- **Batteries included.** The repository includes libraries for [native UI, SQL, HTTP and more](#batteries-included).
- **Small WebAssembly.** Our benchmark module is [25% to 27% smaller than the Rust version](bench/wasm/README.md#size) after gzip compression.

## Get started

Run these commands in a terminal:

```sh
curl -fsSL https://blood-lang.org/install.sh | sh
export PATH="$HOME/.blood/bin:$PATH"

blood new hello && cd hello
blood test
blood run
```

Or paste this prompt into your coding agent:

```text
Set up Blood from https://github.com/anomalyco/blood and read its skill.
```

| Platform | Needs |
|---|---|
| macOS 15+ on Apple Silicon | Xcode Command Line Tools (Apple Clang 17+ or Clang 18+) |
| Linux x86-64 | glibc 2.27+, Clang 16+, an Intel Haswell or AMD Zen CPU or newer |
| Linux arm64 | glibc 2.27+, Clang 18+, an AWS Graviton2 or Raspberry Pi 5 CPU or newer |
| Windows 10/11 x86-64 | Experimental, see the [Windows guide](docs/windows-bootstrap.md) |

To build for older CPUs, set `BLOOD_CPU=generic`. WebAssembly builds need `wasm-ld`. See [`docs/targets.md`](docs/targets.md) for all `--target` values.

On macOS and Linux, `blood update` installs the latest release, and Blood downloads the compiler version a project pins if you don't have it. On Windows, run the installer again. To migrate a project across releases on macOS or Linux, run `blood rewrite --to X.Y.Z` (preview; add `--apply` to write); see `blood guide upgrading`. Blood sends no usage data and never checks for updates by itself.

Starting in v0.0.23, Blood keeps its cache outside your projects, in `~/.cache/blood` (`%LOCALAPPDATA%\blood\cache` on Windows). See [how to move, limit or clear it](docs/compiler-workflow.md#the-cache).

## Examples

Paste an example at the end of `main.blood` in the `hello` project and run `blood test`.

### Replace a service in a test

`provide` gives `page_size` an in-memory file system for this test.

```rust
fn page_size() -> u64 needs { std.sys.Fs } {
    let text = std.sys.Fs.read_text("page_size.txt") ?? ""
    std.num.parse_u64(text.trim()) ?? 25
}

test "read the page size from a file" {
    provide { std.sys.MemFs } {
        std.sys.write_text("page_size.txt", "50\n")?
        assert page_size() == 50
    }
}
```

### Find a pagination error

This property test fails because `page_count` rounds down when the last page is partly full.

```rust
fn page_count(rows: u64) -> u64 { rows / 25 }

test "all rows fit on the pages" (seed: u64, mut random: std.Tape) {
    let rows = random.pick(1000)
    assert page_count(rows) * 25 >= rows
}
```

With seed 0, `blood test` shrinks the input from 535 rows to 1 row. Running the printed `--replay` command shows `assertion_failed: 0 < 1`.

### Race two requests

`race` takes the first result, cancels the other simulated request and waits for it to stop.

```rust
test "the faster replica responds first" {
    provide { std.tasks.Tasks.Deterministic } {
        let source = race {
            { std.tasks.sleep(std.time.millis(40))?; "primary" },
            { std.tasks.sleep(std.time.millis(10))?; "replica" },
        }
        assert source == "replica"
    }
}
```

## Batteries included

Blood has its own libraries for native UI, databases, networking, data formats, compression and more. They live in the same repository as the compiler.

### Native apps

The `ui` library draws native windows on the GPU and includes controls, layout, text and animation.

<img src="docs/assets/ui.png" alt="A release checklist app with four switches, a progress bar and a Publish button" width="400">

This code draws the switches and the button, and handles their clicks. The [whole app](pkg/ui/examples/checklist.blood) is 59 lines.

```rust
v.col("card", ui.Box { style: card }) { mut v =>
    for i in 0..4u64 {
        if i > 0 { ui.kit.divider_h(mut v, "d${i}", .Dark) }
        ui.kit.switch(mut v, ITEMS[i], ITEMS[i], s.done[i], .Toggle(i), .Dark)
    }
}
ui.kit.button(mut v, "publish", label, btn, .Dark, .Publish)
```

```rust
fn on(mut s: State, move msg: Msg, move cmds: ui.Cmds<Msg>) -> ui.Cmds<Msg> {
    match msg {
        .Toggle(i) => { s.done[i] = !s.done[i]; s.published = false }
        .Publish => s.published = true
    }
    move cmds
}
```

To run the app:

```sh
git clone https://github.com/anomalyco/blood && cd blood
blood run ui.checklist.main
```

On macOS, `ui` needs Xcode Command Line Tools 16.3 or newer. On Linux, it needs Clang 19 or newer, a Vulkan driver, `wgpu-native` v29 in `/usr/local`, and the development packages for Wayland, XCB, xkbcommon, FreeType, HarfBuzz and Fontconfig. Browser apps use the separate [`ui.web`](pkg/ui/web/) package.

### SQL

`sql` maps query results to structs. This example uses `bsqlite`, a SQLite implementation written in Blood. There is also a PostgreSQL client. To use it in a project, [add the packages](docs/guide/packages.md) `sql` and `sql.sqlite`.

```rust
@derive(sql.Row)
struct Order { customer: str, total: i64 }

test "find orders over 100" {
    provide { std.sys.Clock.Live, std.sys.Random.Live, sql.sqlite.Memory } {
        sql.exec_script("CREATE TABLE orders(customer TEXT, total INTEGER)")?
        let _ = sql.exec(
            "INSERT INTO orders(customer, total) VALUES(?, ?), (?, ?)",
            [sql.text("Acme"), sql.int(45), sql.text("Beacon"), sql.int(180)],
        )?
        let query = "SELECT customer, total FROM orders WHERE total > ?"
        let rows = sql.query_as<Order>(query, [sql.int(100)])?
        assert rows.len() == 1 && rows[0].customer == "Beacon"
    }
}
```

### HTTP and JSON

`@derive(http.Api)` generates a router and a client from one definition. The test calls the API without opening a socket. This example needs the `http` package.

```rust
@derive(std.Json, Eq, Show)
struct User { id: i64, name: str }

@derive(http.Api)
service Users {
    @http.get(path: "/users/{id}")
    fn get(id: i64) -> User
}

layer Users.Live: Users {
    fn get(id: i64) -> User { User { id, name: "Ada" } }
}

test "get a user" {
    provide { Users.Live, Users.Http.App, http.Call.Loopback } {
        assert Users.Http.Client { base: "http://local" }.get(42)?.name == "Ada"
    }
}
```

### More libraries

| Area | Packages |
|---|---|
| Apps and terminals | [`ui`](pkg/ui/), [`tui`](pkg/tui/), [`terminal`](pkg/terminal/), [`vt`](pkg/vt/), [`motion`](pkg/motion/) |
| Databases | [`sql`](pkg/sql/), [`bsqlite`](pkg/bsqlite/), [`pg`](pkg/pg/), [`redis`](pkg/redis/), [`kv`](pkg/kv/) |
| Networking and monitoring | [`http`](pkg/http/), [`grpc`](pkg/grpc/), [`jsonrpc`](pkg/jsonrpc/), [`otel`](pkg/otel/), [`metrics`](pkg/metrics/) |
| Cryptography and TLS | [`crypto`](pkg/crypto/), [`crypto.awslc`](pkg/crypto/awslc/), [`tls`](pkg/tls/), [`tls.awslc`](pkg/tls/awslc/), [`jwt`](pkg/jwt/) |
| Data formats | [`toml`](pkg/toml/), [`yaml`](pkg/yaml/), [`csv`](pkg/csv/), [`cbor`](pkg/cbor/), [`msgpack`](pkg/msgpack/), [`proto`](pkg/proto/), [`md`](pkg/md/) |
| Compression and archives | [`std.compress`](std/compress/) (deflate, gzip, zstd), [`lz4`](pkg/lz4/), [`xz`](pkg/xz/), [`snappy`](pkg/snappy/), [`zip`](pkg/zip/), [`tar`](pkg/tar/) |
| Text | [`regex`](pkg/regex/), [`diff`](pkg/diff/), [`fuzzy`](pkg/fuzzy/), [`syntax`](pkg/syntax/) |
| Images, audio and math | [`image`](pkg/image/), [`audio`](pkg/audio/), [`color`](pkg/color/), [`math`](pkg/math/) |

### Tools

The `blood` command builds, checks, lints, tests, benchmarks and profiles code. It also manages packages and includes a language server. [Editor support](editors/README.md) covers VS Code, Zed, Neovim and Sublime Text.

## Cryptography and TLS

Blood doesn't pick a crypto or TLS library for you. Packages like `http`, `grpc`, `pg`, `redis` and `jwt` ask for `crypto.Crypto` or `tls.Tls`, and you provide one in `main`:

- **AWS-LC (use this for real apps):** [`crypto.awslc`](pkg/crypto/awslc/) and [`tls.awslc`](pkg/tls/awslc/) wrap [AWS-LC](https://github.com/aws/aws-lc), an audited, production-proven fork of BoringSSL, plus the reference Argon2 library. Blood downloads it automatically and links it into your single binary, with nothing extra to install. Add them with `allow_ffi: true` in `package.blood`. (Our thin wrapper around them is new and hasn't been audited separately.)
- **Native Blood (in progress, unaudited):** `crypto.Unaudited` and `tls.Unaudited` are our own pure-Blood versions, with no C code. They're still in progress and haven't been audited yet, so use them for tests and experiments only (same for `std.crypto`, BLAKE3, `bls`, `kzg`, `merkle` and `secp256k1`).
- **No TLS:** `tls.Disabled` turns TLS off and rejects any TLS connection, for apps that only talk plain local `http://` or to an unencrypted database.

```rust
provide { crypto.awslc.Sys, crypto.awslc.Live, tls.awslc.Sys, tls.awslc.Live } {
    // http, grpc, pg, redis and jwt all use AWS-LC here
}
```

## Repository

| Directory | Contents |
|---|---|
| [`examples/`](examples/README.md) | Small programs |
| [`apps/`](apps/) | Applications including [`bgrep`](apps/bgrep/), [`bfd`](apps/bfd/) and [`bjq`](apps/bjq/) |
| [`std/`](std/) | Standard library |
| [`pkg/`](pkg/) | First-party packages |
| [`editors/`](editors/README.md) | Editor setup for VS Code, Zed, Neovim and Sublime Text |
| [`compiler/`](compiler/) | Self-hosting compiler |
| [`bench/wasm/`](bench/wasm/README.md) | WebAssembly benchmarks |
| [`skills/blood/`](skills/blood/SKILL.md) | Instructions for coding agents |

## Issues and license

Bug reports and ideas are welcome in [issues](https://github.com/anomalyco/blood/issues). We're not taking outside pull requests. Report security problems [privately](.github/SECURITY.md).

Blood is [MIT licensed](LICENSE).
