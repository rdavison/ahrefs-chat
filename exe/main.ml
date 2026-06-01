let group =
  Command.group
    ~summary:"one-on-one chat over websockets"
    [ "server", Chat_server.Cmd.command; "client", Chat_client.Cmd.command ]
;;

let () = Command_unix.run group
