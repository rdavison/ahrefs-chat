open! Import
open! Async

let command =
  Command.async
    ~summary:"run in client mode: connect to a chat server"
    (let%map_open.Command host = anon ("HOST" %: string)
     and port =
       flag
         "-port"
         (optional_with_default 8080 int)
         ~doc:"PORT server port (default 8080)"
     and log_file =
       flag
         "-log-file"
         (optional string)
         ~doc:"FILE write structured logs here instead of stderr"
     in
     fun () ->
       Option.iter log_file ~f:(fun filename ->
         Log.Global.set_output [ Log.Output.file `Sexp ~filename ]);
       match%bind Connection.connect ~host ~port with
       | Error error ->
         Core.eprintf
           "could not connect to %s:%d: %s\n%!"
           host
           port
           (Error.to_string_hum error);
         return ()
       | Ok connection ->
         List.iter [ Signal.term; Signal.int ] ~f:(fun signal ->
           Signal.handle [ signal ] ~f:(fun (_ : Signal.t) ->
             don't_wait_for
               (let%bind () = Connection.close connection in
                Shutdown.shutdown 0;
                return ())));
         let%bind (_ : unit Or_error.t) =
           Tui.run connection ~server:(sprintf "%s:%d" host port)
         in
         let%bind () = Connection.close connection in
         Core.printf "disconnected\n%!";
         return ())
;;
