(** The server-side connection endpoint, decoupled from the TUI so it can be driven
    directly by tests. Accepts at most one client at a time; a second client attempting to
    connect is rejected (see {!Client.Connection.connect}). *)

type t

(** Start listening. [port] may be 0 to let the OS choose a free port (see {!port}).
    [max_message_size] is advertised to a connecting client (so a compliant client won't
    attempt a larger send) and enforced defensively against a noncompliant one — a larger
    inbound message is rejected and the connection closed. Returns an error if the port
    cannot be bound (e.g. it is already in use). *)
val start : port:int -> max_message_size:int -> t Or_error.t Deferred.t

(** The actual port being listened on (useful when [start] was given port 0). *)
val port : t -> int

(** The server's own message-size limit, for the TUI to respect on its outgoing messages. *)
val max_message_size : t -> int

(** Stream of locally-observed events: client connects, messages arrive, client
    disconnects, repeated across successive client sessions. *)
val events : t -> Chat.Event.t Pipe.Reader.t

(** Send a message to the currently-connected client. Resolves with the acknowledgment
    roundtrip time, or an error if there is no peer or the send could not be acknowledged
    (all-or-nothing: never partially delivered). *)
val send : t -> string -> Time_ns.Span.t Or_error.t Deferred.t

(** Stop listening and close any active session. *)
val close : t -> unit Deferred.t

(** Simulate an unclean disconnect: drop the transport immediately without sending the
    courtesy [Disconnected] notice, as if the process had crashed or the network dropped.
    The peer should still observe a disconnect. *)
val abort : t -> unit Deferred.t
