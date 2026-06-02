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
         let register_cleanup = Chat.Cli.on_shutdown () in
         match%bind Client.connect ~host ~port with
         | Error error ->
           Log.Global.error_s
             [%message
               "could not connect to server"
                 (host : string)
                 (port : int)
                 (error : Error.t)];
           Log.Global.flushed ()
         | Ok connection ->
           register_cleanup (fun () -> Client.close connection);
           (* [Tui.run] returns when the user quits (Ctrl-C) or the server drops
              us (it is given the connection's [closed] as its stop signal). Keep log
              lines off the terminal while it owns the screen. *)
           let%bind tui_result =
             Chat.Cli.with_logs_off_terminal ~log_file (fun () ->
               Tui.run connection ~host ~port)
           in
           Or_error.iter_error tui_result ~f:(fun error ->
             Log.Global.error_s [%message "tui exited with error" (error : Error.t)]);
           let%bind () = Client.close connection in
           Log.Global.info_s [%message "disconnected"];
           Log.Global.flushed ()))
;;
