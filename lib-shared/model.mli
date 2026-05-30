open! Import
open! Async

(** The chat wire protocol: Async RPCs carried over a websocket. Both peers
    implement these so either side can send to the other. The message payload is
    a raw byte string (binprot), so no assumptions are made about its contents. *)

(** A connecting client claims the server's single session slot. The response is
    [Error] when the server is already serving another client ("server busy"). *)
val register : (unit, unit Or_error.t) Rpc.Rpc.t

(** Deliver one message. The response is the acknowledgment; the dispatch
    duration is the roundtrip time the sender displays. *)
val send_message : (string, unit Or_error.t) Rpc.Rpc.t
