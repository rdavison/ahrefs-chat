open! Import

(** A locally-observed event on one side of a connection, surfaced to the TUI (or a test)
    after acks and protocol bookkeeping are handled. Roundtrip timing for sent messages is
    returned by [send], not reported here. *)
type t =
  | Peer_connected of string (** the peer's ip/host, when a session begins *)
  | Message_received of
      { id : int (** sender-assigned id of the received message *)
      ; content : string (** raw message bytes *)
      }
  | Peer_disconnected (** the peer's session ended (clean or unclean) *)
[@@deriving sexp_of]
