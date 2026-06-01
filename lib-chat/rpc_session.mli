(** Mechanics shared by both ends of a chat connection: sending a message (dispatch +
    roundtrip timing), and the local event stream that surfaces inbound messages and
    lifecycle changes to the TUI. The pieces that differ between the two ends (the
    server's size limit and single-client routing, the client's fixed connection) stay in
    their respective [Connection] modules. *)

(** Dispatch {!Chat.Protocol.send_message} on [conn], returning the acknowledgment
    roundtrip, or an error if it was not acknowledged. *)
val send : Rpc.Connection.t -> string -> Time_ns.Span.t Or_error.t Deferred.t
