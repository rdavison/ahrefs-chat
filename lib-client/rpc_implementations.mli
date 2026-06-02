(** The client's side of the chat protocol. The connection is bidirectional, so the client
    also implements [send_message] — to receive messages the server sends it, surfacing
    each on [events]. *)
val implementations : events:Chat.Events.t -> unit Rpc.Implementations.t
