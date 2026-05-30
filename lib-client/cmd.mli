open! Import

(** Core.Command entry point for client mode. Takes the server host as an
    anonymous argument and an optional [-port]. *)
val command : Command.t
