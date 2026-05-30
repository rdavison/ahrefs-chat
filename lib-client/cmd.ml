let command =
  Command.async
    ~summary:"run in client mode: connect to a chat server"
    (let%map_open.Command host =
       anon (maybe_with_default Chat.Config.Default.host ("HOST" %: string))
     and port =
       let default = Chat.Config.Default.port in
       flag
         "-port"
         (optional_with_default default int)
         ~doc:(sprintf "PORT server port (default %d)" default)
     and log_file =
       flag
         "-log-file"
         (optional Filename_unix.arg_type)
         ~doc:"FILE write structured logs here instead of stderr"
     in
     fun () ->
       Chat.Cli.run ?log_file (fun () ->
         match%bind Connection.connect ~host ~port with
         | Error error ->
           Log.Global.error_s
             [%message
               "could not connect to server"
                 (host : string)
                 (port : int)
                 (error : Error.t)];
           Log.Global.flushed ()
         | Ok connection ->
           Chat.Cli.on_shutdown ~cleanup:(fun () -> Connection.close connection);
           (* [Tui.run] returns when the user quits (Ctrl-C) or the server drops
              us (it is given the connection's [closed] as its stop signal). *)
           let%bind tui_result = Tui.run connection ~server:(sprintf "%s:%d" host port) in
           (match tui_result with
            | Ok () -> ()
            | Error error ->
              Log.Global.error_s [%message "tui exited with error" (error : Error.t)]);
           let%bind () = Connection.close connection in
           Log.Global.info_s [%message "disconnected"];
           Log.Global.flushed ()))
;;
