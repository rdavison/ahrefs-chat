let command =
  Command.async
    ~summary:"run in server mode: wait for a client to connect"
    (let%map_open.Command port =
       let default = Chat.Config.Default.port in
       flag
         "-port"
         (optional_with_default default int)
         ~doc:(sprintf "PORT listen port (default %d)" default)
     and log_file =
       flag
         "-log-file"
         (optional Filename_unix.arg_type)
         ~doc:"FILE write structured logs here instead of stderr"
     in
     fun () ->
       Chat.Cli.run ?log_file (fun () ->
         Chat.Cli.on_shutdown ();
         match%bind Server.start ~port with
         | Error error ->
           Log.Global.error_s
             [%message "could not start server" (port : int) (error : Error.t)];
           Log.Global.flushed ()
         | Ok connection ->
           (* Close on any exit path (clean quit or signal). *)
           Shutdown.at_shutdown (fun () -> Server.close connection);
           (* Keep log lines off the terminal while the TUI owns the screen. (A
              headless run returns [Error] here, with stderr logging restored, and
              keeps logging to the console as it serves.) *)
           (match%bind
              Chat.Cli.with_logs_off_terminal ~log_file (fun () -> Tui.run connection)
            with
            | Ok () -> return ()
            | Error error ->
              (* No interactive terminal (e.g. running headless): keep serving
                 until a shutdown signal arrives. *)
              Log.Global.info_s
                [%message "no interactive terminal; serving headless" (error : Error.t)];
              Deferred.never ())))
;;
