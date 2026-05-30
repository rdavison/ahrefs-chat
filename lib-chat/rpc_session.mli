(** Mechanics shared by both ends of a chat connection: sending a message (dispatch +
    roundtrip timing), and the local event stream that surfaces inbound messages and
    lifecycle changes to the TUI. The pieces that differ between the two ends (the
    server's size limit and single-client routing, the client's fixed connection) stay in
    their respective [Connection] modules. *)

(** Dispatch {!Chat.Protocol.send_message} on [conn], returning the acknowledgment
    roundtrip, or an error if it was not acknowledged. *)
val send : Rpc.Connection.t -> string -> Time_ns.Span.t Or_error.t Deferred.t

(** The local stream of observed {!Chat.Event}s consumed by the TUI. Owns a sequence
    counter so each inbound message gets a monotonically increasing id. *)
module Events : sig
  type t

  val create : unit -> t

  (** The read end, handed to the TUI. *)
  val reader : t -> Event.t Pipe.Reader.t

  val peer_connected : t -> string -> unit
  val peer_disconnected : t -> unit

  (** Emit the next inbound message (assigning it the next id). *)
  val message : t -> string -> unit

  (** Restart message ids at 0 for a new session (used by the server when a new client
      connects). *)
  val reset_ids : t -> unit

  (** Close the stream. *)
  val close : t -> unit
end
