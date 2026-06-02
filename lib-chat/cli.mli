(** Shared CLI infrastructure for the client and server entry points. *)

(** [run ?log_file f] configures structured logging (to [log_file] if given, otherwise
    stderr) and runs [f] — the body of a [Command.async] — so that any {e uncaught}
    exception is logged via {!Log} and the process is shut down cleanly (restoring the
    terminal), instead of a raw exception being printed over the TUI.

    An uncaught exception reaching here should only ever indicate a bug: expected failures
    are handled as values ([Or_error.t]) and never raise. This also catches exceptions
    raised in detached tasks (e.g. RPC handlers) spawned by [f]. *)
val run : ?log_file:string -> (unit -> unit Deferred.t) -> unit Deferred.t

(** [with_logs_off_terminal ~log_file f] runs [f] — the interactive TUI — with log output
    kept off the terminal, so log lines aren't drawn over the UI. The user-facing
    notifications (connection status, message roundtrips) are shown in the TUI itself.

    With [-log-file] set, logs are already going to a file, so [f] runs unchanged.
    Otherwise stderr logging is paused while [f] runs and restored afterwards — so startup
    errors (before the TUI), a headless run, post-exit messages, and bug reports still
    reach the console. *)
val with_logs_off_terminal
  :  log_file:string option
  -> (unit -> 'a Deferred.t)
  -> 'a Deferred.t

(** Install SIGINT/SIGTERM handlers immediately — before binding a port or connecting — so
    a signal arriving during startup still shuts the process down cleanly (exit 0,
    restoring the terminal) rather than via the OS default disposition. Returns a function
    to register the cleanup to run on shutdown, once there is a connection to close. *)
val on_shutdown : unit -> (unit -> unit Deferred.t) -> unit
