(** The chat wire protocol: Async RPCs carried over a websocket, implemented by both peers
    so either side can send to the other. Each RPC lives in its own sub-module with the
    RPC value ([rpc], for [implement]ing it) and the caller-side [dispatch]; [dispatch]
    flattens the transport and application error layers into one [Or_error]. *)

module Register : sig
  (** A connecting client claims the server's single session slot. *)
  val rpc : (unit, unit Or_error.t) Rpc.Rpc.t

  (** Claim the slot. [Error] if the server is already serving another client ("server
      busy") or the dispatch itself fails. *)
  val dispatch : Rpc.Connection.t -> unit Or_error.t Deferred.t
end

module Send_message : sig
  (** Deliver one message (a raw byte string — no assumptions about its contents). *)
  val rpc : (string, unit Or_error.t) Rpc.Rpc.t

  (** Send [content] and return the acknowledgment roundtrip (the dispatch duration), or
      an error if it was not acknowledged (all-or-nothing: never partially delivered). *)
  val dispatch : Rpc.Connection.t -> string -> Time_ns.Span.t Or_error.t Deferred.t
end
