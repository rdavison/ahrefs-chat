(** The server's single-client slot: it holds the currently-connected client, if any, and
    admits one client at a time. {!try_claim} succeeds only while the slot is free, and
    the slot is released automatically when that client's connection closes. *)

type t

(** An empty slot — no client connected. *)
val none : unit -> t

(** The currently-connected client's connection, if any. *)
val connected : t -> Rpc.Connection.t option

(** Claim the slot for [conn] if it is free, releasing it automatically when [conn]
    closes. [`Busy] if a client is already connected. *)
val try_claim : t -> Rpc.Connection.t -> [ `Claimed | `Busy ]
