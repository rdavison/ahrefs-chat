(** Shared CLI infrastructure for the client and server entry points. *)

(** [run ?log_file f] configures structured logging (to [log_file] if given, otherwise
    stderr) and runs [f] — the body of a [Command.async] — so that any {e uncaught}
    exception is logged via {!Log} and the process is shut down cleanly (restoring the
    terminal), instead of a raw exception being printed over the TUI.

    An uncaught exception reaching here should only ever indicate a bug: expected failures
    are handled as values ([Or_error.t]) and never raise. This also catches exceptions
    raised in detached tasks (e.g. RPC handlers) spawned by [f]. *)
val run : ?log_file:string -> (unit -> unit Deferred.t) -> unit Deferred.t

(** Install SIGINT/SIGTERM handlers that run [cleanup] and then shut the process down
    cleanly (exit 0), restoring the terminal. *)
val on_shutdown : cleanup:(unit -> unit Deferred.t) -> unit
