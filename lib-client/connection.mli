open! Import
open! Async

(** The client-side connection endpoint, decoupled from the TUI so it can be
    driven directly by tests.

    All functions are currently stubbed; behavior is specified by the tests in
    [test/test_chat.ml]. *)

type t

(** Connect to a server. Returns an error if the connection is refused or the
    server is already serving another client ("server busy"). *)
val connect : host:string -> port:int -> t Or_error.t Deferred.t

(** Stream of locally-observed events: connected, messages arrive, server
    disconnects. *)
val events : t -> Event.t Pipe.Reader.t

(** Send a message to the server. Resolves with the acknowledgment roundtrip
    time, or an error if the send could not be acknowledged (all-or-nothing:
    never partially delivered). *)
val send : t -> string -> Time_ns.Span.t Or_error.t Deferred.t

(** Disconnect from the server. *)
val close : t -> unit Deferred.t

(** Simulate an unclean disconnect: drop the transport immediately without
    sending the courtesy [Disconnected] notice, as if the process had crashed or
    the network dropped. The peer should still observe a disconnect. *)
val abort : t -> unit Deferred.t
