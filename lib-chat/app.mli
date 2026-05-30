(** The interactive bonsai_term chat TUI (the controller over {!Chat.Screen}). *)

(** Run the chat TUI until the user quits (Ctrl-C). Incoming [events] update the
    transcript and connection status (via {!Chat.Screen.apply_event}); pressing Enter
    sends the input box contents via [send] and records the roundtrip. [on_disconnect] is
    the status to show when the peer leaves. *)
val run
  :  initial:Screen.t
  -> events:Event.t Pipe.Reader.t
  -> send:(string -> Time_ns.Span.t Or_error.t Deferred.t)
  -> on_disconnect:Screen.status
  -> unit Deferred.Or_error.t
