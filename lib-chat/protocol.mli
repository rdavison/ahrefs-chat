(** The chat wire protocol: Async RPCs carried over a websocket. Both peers implement
    these so either side can send to the other. The message payload is a raw byte string
    (binprot), so no assumptions are made about its contents. *)

module Limits : sig
  (** Session parameters the server owns and advertises to a client at registration, so a
      compliant client can respect them — notably, not attempt to send a message larger
      than [max_message_size]. *)
  type t = { max_message_size : int } [@@deriving bin_io, sexp_of]
end

(** A connecting client claims the server's single session slot. On success the response
    carries the server's {!Limits.t}; it is [Error] when the server is already serving
    another client ("server busy"). *)
val register : (unit, Limits.t Or_error.t) Rpc.Rpc.t

(** Deliver one message. The response is the acknowledgment; the dispatch duration is the
    roundtrip time the sender displays. *)
val send_message : (string, unit Or_error.t) Rpc.Rpc.t
