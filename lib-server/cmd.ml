open! Import
open! Async

(* Close the connection and exit cleanly on SIGINT/SIGTERM (and restore the
   terminal, since bonsai_term was started with ~dispose). *)
let install_signal_handlers ~shutdown =
  List.iter [ Signal.term; Signal.int ] ~f:(fun signal ->
    Signal.handle [ signal ] ~f:(fun (_ : Signal.t) -> shutdown ()))
;;

let command =
  Command.async
    ~summary:"run in server mode: wait for a client to connect"
    (let%map_open.Command port =
       flag
         "-port"
         (optional_with_default 8080 int)
         ~doc:"PORT listen port (default 8080)"
     and max_message_size =
       flag
         "-max-message-size"
         (optional_with_default 65536 int)
         ~doc:"BYTES maximum allowed message size (default 65536)"
     in
     fun () ->
       let%bind connection = Connection.start ~port ~max_message_size in
       install_signal_handlers ~shutdown:(fun () ->
         don't_wait_for
           (let%bind () = Connection.close connection in
            Shutdown.shutdown 0;
            return ()));
       match%bind Tui.run connection with
       | Ok () -> Connection.close connection
       | Error _ ->
         (* No interactive terminal (e.g. running headless): keep serving until
            a shutdown signal arrives. *)
         Deferred.never ())
;;
