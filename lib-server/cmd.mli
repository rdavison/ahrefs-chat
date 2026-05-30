open! Import

(** Core.Command entry point for server mode. Takes an optional [-port] and the
    [-max-message-size] limit (bytes) from the spec. *)
val command : Command.t
