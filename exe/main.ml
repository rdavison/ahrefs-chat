(* Single binary, started in either client or server mode. Each subcommand
   configures logging and traps uncaught exceptions via {!Chat.Cli.run}. *)
let () =
  Command_unix.run
    (Command.group
       ~summary:"one-on-one chat over websockets"
       [ "server", Server.Cmd.command; "client", Client.Cmd.command ])
;;
