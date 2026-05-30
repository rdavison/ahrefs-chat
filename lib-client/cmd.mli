(** Command entry point for client mode. Takes the server host as an optional anonymous
    argument (defaulting to {!Chat.Config.Default.host}) and an optional [-port]. *)
val command : Command.t
