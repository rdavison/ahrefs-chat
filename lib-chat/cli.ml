let report_bug exn =
  Log.Global.error_s
    [%message "internal error (this is a bug; please report it)" ~exn:(exn : Exn.t)];
  (* Flush the log, then shut down cleanly so bonsai_term's at-exit handler
     restores the terminal. *)
  don't_wait_for
    (let%bind () = Log.Global.flushed () in
     Shutdown.shutdown 1;
     return ())
;;

let protect f =
  match%bind Monitor.try_with ~rest:(`Call report_bug) f with
  | Ok () -> return ()
  | Error exn ->
    report_bug exn;
    (* Wait for the shutdown initiated by [report_bug]. *)
    Deferred.never ()
;;

let setup_log ?log_file () =
  Log.Global.set_level `Info;
  match log_file with
  | Some filename -> Log.Global.set_output [ Log.Output.file `Sexp ~filename ]
  | None -> Log.Global.set_output [ Log.Output.stderr () ]
;;

let run ?log_file f =
  setup_log ?log_file ();
  protect f
;;

(* While the TUI owns the terminal, keep log lines off it — on stderr they would be
   drawn over the UI (the user's connection/message notifications are surfaced in the
   status bar and transcript instead). Logs directed to a file via [-log-file] keep
   flowing; stderr logging is paused for the duration and restored afterwards, so a
   headless run or a post-exit message still reaches the console — as does a bug report
   if [f] happens to raise. *)
let with_logs_off_terminal ~log_file f =
  match log_file with
  | Some _ -> f ()
  | None ->
    Log.Global.set_output [];
    Monitor.protect f ~finally:(fun () ->
      Log.Global.set_output [ Log.Output.stderr () ];
      return ())
;;

let on_shutdown () =
  (* Install the handlers immediately, before any startup work, so a signal that lands
     during startup still exits cleanly (0) instead of via the OS default disposition
     (terminate). The cleanup is settable so the caller can register it once there is a
     connection to close. *)
  let cleanup = ref (fun () -> return ()) in
  List.iter [ Signal.term; Signal.int ] ~f:(fun signal ->
    Signal.handle [ signal ] ~f:(fun (_signal : Signal.t) ->
      don't_wait_for
        (let%bind () = !cleanup () in
         Shutdown.shutdown 0;
         return ())));
  fun new_cleanup -> cleanup := new_cleanup
;;
