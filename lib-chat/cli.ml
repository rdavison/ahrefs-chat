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
