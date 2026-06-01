(** The interactive bonsai_term chat TUI (the controller over {!Chat.Screen}). *)

type t

(** Build a chat app: a {!Chat.Screen} model that consumes [events] (applying
    {!Chat.Screen.apply_event} with [on_disconnect]) and sends via [send].
    [max_message_size] is the limit this side respects on its own outgoing messages —
    Enter on a longer one is refused (and flagged in the input bar) rather than sent. The
    TUI is not started yet — call {!run}. *)
val create
  :  initial:Screen.t
  -> events:Event.t Pipe.Reader.t
  -> send:(string -> Time_ns.Span.t Or_error.t Deferred.t)
  -> on_disconnect:Screen.Status.t
  -> max_message_size:int
  -> t

(** Ask the running TUI to exit (e.g. wire this to the connection closing, so a server
    drop exits the client instead of hanging). *)
val request_stop : t -> unit

(** The current on-screen model. Useful for observing the controller in tests without
    running the bonsai_term loop. *)
val screen : t -> Screen.t

(** Run the TUI until the user quits (Ctrl-C) or {!request_stop} is called. Pressing Enter
    sends the input box contents via [send] and records the roundtrip. *)
val run : t -> unit Deferred.Or_error.t
