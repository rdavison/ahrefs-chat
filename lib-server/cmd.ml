(* Close the connection and exit cleanly on SIGINT/SIGTERM (and restore the
   terminal, since bonsai_term was started with ~dispose). *)
let install_signal_handlers ~shutdown =
  List.iter [ Signal.term; Signal.int ] ~f:(fun signal ->
    Signal.handle [ signal ] ~f:(fun (_signal : Signal.t) -> shutdown ()))
;;

let command =
  Command.async
    ~summary:"run in server mode: wait for a client to connect"
    (let%map_open.Command port =
       let default = Chat.Config.Default.port in
       flag
         "-port"
         (optional_with_default default int)
         ~doc:(sprintf "PORT listen port (default %d)" default)
     and max_message_size =
       flag
         "-max-message-size"
         (optional_with_default 65536 int)
         ~doc:"BYTES maximum allowed message size (default 65536)"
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
         match%bind Connection.start ~port ~max_message_size with
         | Error error ->
           Log.Global.error_s
             [%message "could not start server" (port : int) (error : Error.t)];
           Log.Global.flushed ()
         | Ok connection ->
           install_signal_handlers ~shutdown:(fun () ->
             don't_wait_for
               (let%bind () = Connection.close connection in
                Shutdown.shutdown 0;
                return ()));
           (match%bind Tui.run connection with
            | Ok () -> Connection.close connection
            | Error error ->
              (* No interactive terminal (e.g. running headless): keep serving
                 until a shutdown signal arrives. *)
              Log.Global.info_s
                [%message "no interactive terminal; serving headless" (error : Error.t)];
              Deferred.never ())))
;;
