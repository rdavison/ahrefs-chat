(** The local stream of observed {!Chat.Event}s consumed by the TUI. Owns a sequence
    counter so each inbound message gets a monotonically increasing id. *)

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
