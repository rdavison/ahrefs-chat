open! Import

(* A locally-observed event on one side of a connection. Distinct from the wire
   [Message.t]: this is what the TUI (or a test) sees happen, after acks and
   protocol bookkeeping have been handled. *)
type t =
  | Peer_connected of string
  | Message_received of
      { id : int
      ; content : string
      }
  | Peer_disconnected
[@@deriving sexp_of]
