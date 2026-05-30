(** Shared CLI infrastructure for the client and server entry points. *)

(** [protect f] runs [f] — the body of a [Command.async] — so that any {e uncaught}
    exception is logged via {!Log} and the process is shut down cleanly (restoring the
    terminal), instead of a raw exception being printed over the TUI.

    An uncaught exception reaching here should only ever indicate a bug: expected failures
    are handled as values ([Or_error.t]) and never raise. This also catches exceptions
    raised in detached tasks (e.g. RPC handlers) spawned by [f]. *)
val protect : (unit -> unit Deferred.t) -> unit Deferred.t
