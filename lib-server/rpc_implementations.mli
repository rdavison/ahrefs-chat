(** The server's side of the chat protocol. [register] claims the single-client [slot]
    (rejecting a second client with "server busy") and, on success, wires the connection's
    teardown to a [Peer_disconnected]; [send_message] delivers an inbound message to
    [events]. *)
val implementations
  :  slot:Slot.t
  -> events:Chat.Events.t
  -> (Rpc.Connection.t * string) Rpc.Implementations.t
