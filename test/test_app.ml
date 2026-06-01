module Expect_test_config = Async.Expect_test_config

(* Drives the App controller directly — feeding it events and reading its screen —
   without starting the bonsai_term render loop. *)
let%expect_test "the controller applies incoming events to its screen" =
  let events = Chat.Events.create () in
  let app =
    Chat.App.create
      ~initial:{ Chat.Screen.status = Waiting; transcript = [] }
      ~events:(Chat.Events.reader events)
      ~send:(fun (_ : string) -> return (Ok (Time_ns.Span.of_ms 1.)))
      ~on_disconnect:Chat.Screen.Status.Waiting
      ~max_message_size:1024
  in
  let show () =
    (* Let the (async) events-into-model bridge drain before reading. *)
    let%map () = Scheduler.yield_until_no_jobs_remain () in
    print_s [%sexp (Chat.App.screen app : Chat.Screen.t)]
  in
  Chat.Events.peer_connected events "1.2.3.4:5678";
  Chat.Events.message events "hi";
  Chat.Events.message events "there";
  let%bind () = show () in
  [%expect
    {|
    ((status (Connected 1.2.3.4:5678))
     (transcript
      (((sender Peer) (content hi) (roundtrip ()))
       ((sender Peer) (content there) (roundtrip ())))))
    |}];
  (* A disconnect moves the status to [on_disconnect] but keeps the transcript. *)
  Chat.Events.peer_disconnected events;
  let%bind () = show () in
  [%expect
    {|
    ((status Waiting)
     (transcript
      (((sender Peer) (content hi) (roundtrip ()))
       ((sender Peer) (content there) (roundtrip ())))))
    |}];
  return ()
;;
