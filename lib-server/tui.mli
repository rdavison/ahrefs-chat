open! Import
open! Async

(** Run the server-side chat TUI for an established connection endpoint. The screen starts
    frozen on the waiting message and returns to it whenever a client disconnects.
    Determined when the user quits (Ctrl-C). *)
val run : Connection.t -> unit Deferred.Or_error.t
