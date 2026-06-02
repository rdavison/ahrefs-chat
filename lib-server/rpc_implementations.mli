(** The server's side of the chat protocol. [register] claims the single client slot
    (rejecting a second client with "server busy") and, on success, wires the connection's
    teardown to a [Peer_disconnected]; [send_message] delivers an inbound message to
    [events]. [current] tracks the connected client, if any. *)
val implementations
  :  current:Rpc.Connection.t option ref
  -> events:Chat.Events.t
  -> (Rpc.Connection.t * string) Rpc.Implementations.t
