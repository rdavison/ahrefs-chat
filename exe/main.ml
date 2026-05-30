open! Core

(* Single binary, started in either client or server mode. Structured logs go to
   stderr by default (captured by Docker / systemd); each subcommand accepts
   [-log-file] to redirect them to a file, which keeps the interactive TUI screen
   clean. *)
let () =
  Async.Log.Global.set_level `Info;
  Async.Log.Global.set_output [ Async.Log.Output.stderr () ];
  Command_unix.run
    (Command.group
       ~summary:"one-on-one chat over websockets"
       [ "server", Server.Cmd.command; "client", Client.Cmd.command ])
;;
