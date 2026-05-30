open! Core

(* Single binary, started in either client or server mode. *)
let () =
  Command_unix.run
    (Command.group
       ~summary:"one-on-one chat over websockets"
       [ "server", Server.Cmd.command; "client", Client.Cmd.command ])
