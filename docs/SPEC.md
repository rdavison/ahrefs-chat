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

lib-chat/        # the shared "chat" library (module Chat)
  protocol.ml    # the RPC wire protocol (register, send_message)
  rpc_session.ml # shared send (dispatch+roundtrip) + the local Events stream
  event.ml       # locally-observed connection events (Peer_connected, ...)
  screen.ml      # pure TUI view model: Screen type, render, apply_event
  app.ml         # interactive bonsai_term TUI driver (run)
  config.ml      # default host / port
  cli.ml         # shared CLI infra: run (logging + uncaught-exception trap), on_shutdown
  dune
lib-client/
  connection.ml  # Client.Connection: dial server, bidirectional RPC, send/events/closed
  tui.ml         # thin wrapper over Chat.App.run
  cmd.ml         # Core.Command entry: connect + TUI (via Chat.Cli)
  dune
lib-server/
  connection.ml  # Server.Connection: serve RPC-over-websocket, one client at a time
  tui.ml         # thin wrapper over Chat.App.run
  cmd.ml         # Core.Command entry: start + TUI (via Chat.Cli)
  dune
exe/
  main.ml        # single binary; client/server subcommands; log setup
  dune
test/            # async integration + CLI + signal + TUI-render expect tests
  dune

# Technical decisions common to both client and server

* OCaml version 5.2.x — specifically **OxCaml** `5.2.0+ox` (Jane Street's OCaml fork). `bonsai_term` requires OxCaml (it depends on `unboxed_datatypes` and `notty-community.0.2.4+ox`); there is no stock-OCaml build path.
* opam repository: the **OxCaml** opam repo (https://github.com/oxcaml/opam-repository) — this is where Jane Street publishes `bonsai`, `bonsai_term`, and the `+ox` dependencies for the OxCaml toolchain. (The plain https://github.com/janestreet/opam-repository does not carry `bonsai_term`.) Switch created with: `opam switch create . 5.2.0+ox --repos ox=git+https://github.com/oxcaml/opam-repository.git,default`
* Dependencies: dune, core, core_unix, async, ppx_jane, ppx_expect, bonsai, bonsai_term, bonsai_term_components (textbox), async_rpc_websocket, cohttp_async_websocket, async_websocket, async_rpc_kernel, uri
* All modules should have a .mli file exposing and documenting the public interface (except the `main.ml` entry point, by convention)
* `Core` and `Async` are opened in every module via dune `(flags (:standard -open Core -open Async))`; modules do not open them (or qualify with `Core.`/`Async.`) explicitly. The shared library is `lib-chat` (module `Chat`); client/server code references it qualified (`Chat.Event`, `Chat.Protocol`, `Chat.Screen`, `Chat.App`, `Chat.Cli`).
* Wire protocol: **Async RPC carried over a WebSocket** (`async_rpc_websocket` on the server; `cohttp_async_websocket` + `async_websocket` + `Rpc.Connection.create` on the client). Async RPC is binprot under the hood. The connection is bidirectional — both peers implement the RPCs — so either side can send and be acknowledged. See the Data model section.
* Dockerfile running a recent debian distribution (builds OxCaml + the project)
* Structured logs written via `Async.Log.Global` to stderr by default (captured by Docker / systemd); `-log-file FILE` redirects them to a file, which keeps the interactive TUI screen clean. No syslog dependency.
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

The wire protocol is two Async RPCs (`lib-chat/protocol.ml`), implemented by **both**
peers so either side can send to the other over one bidirectional connection:

```ocaml
(* A connecting client claims the server's single session slot. The response is
   [Error] when the server is already serving someone else ("server busy"). *)
val register : (unit, unit Or_error.t) Rpc.Rpc.t

(* Deliver one message. The RPC *response* is the acknowledgment, and the dispatch
   duration is the roundtrip time the sender shows. The payload is a raw byte
   string, so the protocol makes no assumptions about message contents. *)
val send_message : (string, unit Or_error.t) Rpc.Rpc.t
```

* **Ack & roundtrip** fall out of RPC: the `send_message` response *is* the
  acknowledgment, and the dispatch duration *is* the roundtrip — no manual ack
  matching, message ids, or framing.
* **Server busy / size limit**: `register` returns an error when occupied;
  `send_message`'s server-side implementation returns `Error "message exceeds
  max-message-size"` and closes the connection for oversized messages.
* **Disconnect** is observed via `Rpc.Connection.close_finished` (same for clean
  and unclean drops).

Each side surfaces what it observes as an `Event.t` (`lib-chat/event.ml`),
consumed by the TUI:

```ocaml
type t =
  | Peer_connected of string                       (* peer ip/host *)
  | Message_received of { id : int; content : string }  (* id = receive index *)
  | Peer_disconnected
```

The TUI's on-screen state is `Chat.Screen.t`: a `status` (Waiting /
Connected / Disconnected) plus a `transcript` of messages (each with an optional
roundtrip string shown next to one's own messages).

# Failure modes

* **Connection refused** (client tries to connect, server not running): client prints an error and exits.
* **Second client connects while server is occupied**: the server accepts the websocket/RPC connection but answers the client's `register` RPC with `Error "server busy"`; the client surfaces this as a connect failure. The existing session is unaffected.
* **Unclean disconnect** (process crash, network drop, SIGKILL): the RPC layer's `close_finished` fires; both sides treat this identically to a clean disconnect — show a disconnection message.
* **Corrupted / undecodable RPC traffic**: handled by the Async RPC layer, which closes the connection; surfaced as a disconnect.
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
