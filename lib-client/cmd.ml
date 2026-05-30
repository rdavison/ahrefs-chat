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
       Chat.Cli.protect (fun () ->
         Option.iter log_file ~f:(fun filename ->
           Log.Global.set_output [ Log.Output.file `Sexp ~filename ]);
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
           List.iter [ Signal.term; Signal.int ] ~f:(fun signal ->
             Signal.handle [ signal ] ~f:(fun (_signal : Signal.t) ->
               don't_wait_for
                 (let%bind () = Connection.close connection in
                  Shutdown.shutdown 0;
                  return ())));
           let%bind tui_result = Tui.run connection ~server:(sprintf "%s:%d" host port) in
           (match tui_result with
            | Ok () -> ()
            | Error error ->
              Log.Global.error_s [%message "tui exited with error" (error : Error.t)]);
           let%bind () = Connection.close connection in
           Log.Global.info_s [%message "disconnected"];
           Log.Global.flushed ()))
;;
