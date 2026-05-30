# Introduction

We are going to build a simple one-on-one chat.

Application should start in two modes:

    as a server, waiting for one client to connect or;
    as a client, taking an IP address (or hostname) of server to connect to.

After connection is established, user on either side (server and client) can send messages to the other side. After connection is terminated by the client, server continues waiting for another client. The receiving side should acknowledge every incoming message (automatically send back a "message received" indication), sending side should show the roundtrip time for acknowledgment. Wire protocol shouldn't make any assumptions on the message contents (e.g. allowed byte values, character encoding, etc).

UI is your choice - can be just a console.

Requirements:

    Application is to be compiled and run on Linux
    Implementation language: OCaml
    You may use any 3rd-party general-purpose libraries (extlib, containers, lwt, etc)
    Primary objectives: robustness, code simplicity and maintainability

# Project directory organization

lib-shared/
  import.ml
  model.ml
  components.ml
  dune
lib-client/
  import.ml
  tui.ml
  cmd.ml
  dune
lib-server/
  import.ml
  tui.ml
  cmd.ml
  dune
exe/
  main.ml
  dune

# Technical decisions common to both client and server

* OCaml version 5.2.x — specifically **OxCaml** `5.2.0+ox` (Jane Street's OCaml fork). `bonsai_term` requires OxCaml (it depends on `unboxed_datatypes` and `notty-community.0.2.4+ox`); there is no stock-OCaml build path.
* opam repository: the **OxCaml** opam repo (https://github.com/oxcaml/opam-repository) — this is where Jane Street publishes `bonsai`, `bonsai_term`, and the `+ox` dependencies for the OxCaml toolchain. (The plain https://github.com/janestreet/opam-repository does not carry `bonsai_term`.) Switch created with: `opam switch create . 5.2.0+ox --repos ox=git+https://github.com/oxcaml/opam-repository.git,default`
* Dependencies: dune, core, core_unix, async, ppx_jane, bonsai, bonsai_term, websocket-async, ppx_expect
* All modules should have a .mli file exposing and documenting the public interface
* Wire protocol uses binprot over WebSocket binary frames; no additional handshake beyond the WebSocket upgrade
* Dockerfile running a recent debian distribution
* Structured logs written to stderr (captured by Docker / systemd; no syslog dependency)
* Single binary that can be started in client or server mode
* CLI built with Core.Command
* TUI built with bonsai_term (https://github.com/janestreet/bonsai_term)
* Once a connection is established, keep the connection alive until either side exits
* Once a connection is established, create a chat interface using bonsai_term
* Do everything possible to exit cleanly (handle SIGINT/SIGTERM/SIGKILL etc...)
* When either the client or the server disconnect, the other side should receive a message about the disconnection
* The conversation window should have no borders
* Only supports one client connected to one server at a time
* Maximum message size is configurable via `--max-message-size` on the server CLI (bytes); messages exceeding this are rejected and the connection is closed

# Data model

Wire messages are serialized with binprot:

```ocaml
type message =
  | Chat of { id: int; timestamp: float; content: bytes }
  | Ack  of { id: int; roundtrip_ns: int64 }
  | Event of { kind: [ `Connected of string | `Disconnected ] }
```

* `Chat`: a user-typed message. `id` is a monotonically increasing counter per sender. `content` is raw bytes (no encoding assumptions).
* `Ack`: sent by the receiver in response to each `Chat`. `roundtrip_ns` is filled in by the original sender when the ack arrives.
* `Event`: lifecycle notification. `Connected` carries the remote IP/host string. `Disconnected` is sent as a best-effort close message before the connection drops.

# Failure modes

* **Connection refused** (client tries to connect, server not running): client prints an error and exits.
* **Second client connects while server is occupied**: server rejects the new WebSocket connection immediately with a "server busy" close frame; existing session is unaffected.
* **Unclean disconnect** (process crash, network drop, SIGKILL): Async surfaces a read/write error on the pipe; both sides treat this identically to a clean disconnect — show a disconnection message.
* **Corrupted binprot frame**: treat as fatal for the connection — log the error, close the connection, show a disconnection message.
* **Message exceeds size limit**: server rejects the message, closes the connection.
* **Messages in flight at disconnect**: all-or-nothing — no partial delivery, no retry. A message with no ack received is silently dropped.

# Behavior decisions

* **Chat history**: the conversation log remains on screen after a client disconnects. A future `/clear` command can be added to wipe it. History does not persist across server restarts.
* **Client reconnect**: the client does not auto-reconnect. A dropped connection (from either side) causes the client to exit; the user must re-run the client to reconnect.
* **Server disconnect seen by client**: client shows "server disconnected" message and exits cleanly.

# High level overview - Server

* On start, creates the TUI and awaits a connection request from a client.
* The TUI should be frozen (input disabled) until a connection is made.
* When a client connects, print a message to tell the user that a connection has been established and include details about the connection (ip/host, etc.)
* The TUI should place the cursor in the bonsai_term message input box. If a user presses enter, the message should be sent and the roundtrip time shown when the ack arrives.
* If the client disconnects, show a disconnection message and resume awaiting a new connection (TUI frozen again).

# High level overview - Client

* On start, establishes a bidirectional WebSocket connection to a server via IP address (or hostname).
* If the client initiated a disconnect (SIGINT/SIGTERM or explicit quit), print a disconnection message and exit.
* If the server disconnects, print a "server disconnected" message and exit.

# Project Management Process

* Analyze this document, discuss any questions until no open questions remain. Once decisions are made, make sure to update this document with any decisions.
* Before starting implementation, encode the behavior as expect tests. Make sure the behavior is FULLY encoded as tests, and await a final approval. Feel free to stub out any functions if necessary. Make sure project compiles and tests run (even if they fail). We are using TDD.
* Once the user is satisfied with the behavioral tests and gives approval, you will analyze the remaining work and the project, and create a checklist of tasks. Once the tasks are created, share them with the user and await approval before moving onto the implementation.
