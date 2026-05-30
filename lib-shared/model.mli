open! Import

(** Wire messages exchanged between client and server. Serialized with binprot,
    so the protocol makes no assumptions about message contents: [content] is a
    raw byte buffer (an OCaml [string] is an immutable byte sequence). *)
module Message : sig
  type t =
    | Chat of
        { id : int (** monotonically increasing per-sender counter *)
        ; timestamp : float (** send time, for roundtrip measurement *)
        ; content : string (** raw message bytes, no encoding assumed *)
        }
    | Ack of
        { id : int (** id of the [Chat] being acknowledged *)
        ; roundtrip_ns : int64 (** measured acknowledgment roundtrip *)
        }
    | Connected of string (** remote ip/host, sent when a session begins *)
    | Disconnected (** best-effort notice sent before a connection closes *)
  [@@deriving bin_io, sexp]
end
