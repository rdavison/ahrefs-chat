# ahrefs-chat

A simple **one-on-one chat** over the terminal. One side runs as a *server* and waits for a
single *client* to connect; after that, either side can send messages to the other. The
receiver automatically acknowledges each message, and the sender shows the **roundtrip
time** for that acknowledgment. When either side disconnects, the other is told.

Written in OCaml on Jane Street's stack: the wire protocol is **Async RPC carried over a
WebSocket**, and the UI is a **`bonsai_term`** terminal app.

## Behavior

A session looks like this. The sender sees the roundtrip time of the acknowledgment; the
receiver sees the message prefixed with `(<-)`:

```
-- connected to 127.0.0.1:54012 --
(->): anyone there? (284.917us)
(<-): yes, hello!
```

- **One client at a time.** A second client is rejected at connect with `server busy`; the
  running session is unaffected.
- **All-or-nothing.** A message is either acknowledged (and shows its roundtrip) or fails
  (and shows `not delivered`) — never partially sent.
- **Any bytes.** Message content is opaque, so binary / non-UTF-8 data is delivered exactly.
  (In the terminal it renders as replacement characters, but the bytes are intact.)
- **Disconnects.** If the client leaves — quit, `Ctrl-C`, crash, or a dropped network — the
  server reports it and returns to waiting for a new client; the transcript stays on screen.
  If the server leaves, the client shows `server disconnected` and exits. It does not
  auto-reconnect; re-run it to connect again.
- **Input.** A scrollable transcript above a multi-line input that grows as you type:
  `Enter` sends, `Alt+Enter` adds a newline, and long messages wrap.

## Requirements

This project requires **OxCaml** (`5.2.0+ox`, Jane Street's OCaml fork) — `bonsai_term`
depends on it and there is no stock-OCaml build path. The dependencies live in the
[OxCaml opam repository](https://github.com/oxcaml/opam-repository). The easiest way to
get a known-good toolchain is the provided Dockerfile.

## Quick start (Docker)

The image compiles OxCaml and the Jane Street dependency tree from source, so the **first
build takes a while**; subsequent runs are instant.

```sh
docker build -t ahrefs-chat .

# Put the two parties on a shared network so the client can reach the server by name:
docker network create chat

# Terminal 1 — server (listens on 8080):
docker run --rm -it --network chat --name server ahrefs-chat

# Terminal 2 — client (connects to the "server" container):
docker run --rm -it --network chat ahrefs-chat client server -port 8080
```

Type a message and press Enter on either side; the sender sees the roundtrip time. Press
`Ctrl-C` to quit.

## Build & run locally

Create the OxCaml switch, install dependencies, and build:

```sh
# The OxCaml opam repo is pinned to a commit for reproducibility (the same pin the
# Dockerfile uses); drop the `#...` to track its tip instead.
opam switch create . 5.2.0+ox \
  --repos ox=git+https://github.com/oxcaml/opam-repository.git#dde24fbc07390ada8c41508871d4741e06069241,default

# Dependencies are declared in dune-project (-> ahrefs-chat.opam); ahrefs-chat.opam.locked
# pins exact transitive versions. --locked installs precisely those; --with-test also
# pulls the test-only deps so `dune test` works.
opam install . --deps-only --locked --with-test

dune build
```

Then run the two sides in separate terminals:

```sh
# server (defaults: port 8080)
dune exec exe/main.exe -- server -port 8080

# client (HOST defaults to localhost)
dune exec exe/main.exe -- client localhost -port 8080
```

## Usage

```
ahrefs-chat server [-port PORT] [-log-file FILE]
ahrefs-chat client [HOST]  [-port PORT] [-log-file FILE]
```

- `HOST` — server IP/hostname (defaults to `localhost`).
- `-port` — port (defaults to `8080`).
- `-log-file FILE` — write structured logs to `FILE`. By default logs go to `stderr`, but
  they are kept **off the screen while the interactive TUI is running** so they don't draw
  over the UI; pass `-log-file` to capture them while chatting.

### Keys

| Key | Action |
| --- | --- |
| `Enter` | send the message |
| `Alt`+`Enter` | insert a newline (compose a multi-line message) |
| `PageUp` / `PageDown` | scroll the transcript |
| `Ctrl`+`C` | quit |

(`Shift`+`Enter` is intentionally *not* used for newline — terminals send the same byte as
`Enter` for it, so it can't be detected; `Alt`+`Enter` arrives as a distinct modified key.)

## Tests

```sh
dune test
```

The suite is async integration tests (connection lifecycle, exact-byte and binary delivery,
acknowledgment in both directions, the single-client limit, clean/unclean disconnects),
plus CLI, signal-handling, TUI-rendering, and App-controller expect tests.

## How it's organized

A single binary with `server` / `client` subcommands sits on top of three libraries:

- **`lib-chat`** (`Chat`) — the shared core: the RPC wire protocol, the send/roundtrip
  mechanics, the pure `Screen` view model, the `bonsai_term` TUI driver (`App`), and shared
  CLI/logging/shutdown infrastructure (`Cli`).
- **`lib-client`** (`Chat_client`) — dialing a server and the client end of the connection.
- **`lib-server`** (`Chat_server`) — serving over a WebSocket, one client at a time.

The connection is **bidirectional** — both peers implement the RPCs — so the acknowledgment
and roundtrip fall straight out of RPC (the `send_message` response *is* the ack; its
dispatch duration *is* the roundtrip), with no manual ack matching or framing.
