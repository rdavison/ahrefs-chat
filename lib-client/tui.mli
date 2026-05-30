open! Import
open! Async

(** Run the client-side chat TUI for an established connection. [server] is the
    server's host:port, shown in the status line. Determined when the user quits
    (Ctrl-C). *)
val run : Connection.t -> server:string -> unit Deferred.Or_error.t
