let register ~current ~events =
  Rpc.Rpc.implement Chat.Protocol.register (fun (conn, address) () ->
    match !current with
    | Some _existing -> return (Or_error.error_string "server busy")
    | None ->
      current := Some conn;
      Chat.Events.reset_ids events;
      Log.Global.info_s [%message "client connected" (address : string)];
      Chat.Events.peer_connected events address;
      upon (Rpc.Connection.close_finished conn) (fun () ->
        (* Only the accepted client registers this handler, and the slot stays
           claimed (rejecting others with "server busy") until it fires — so
           [current] still points at this connection. *)
        current := None;
        Log.Global.info_s [%message "client disconnected" (address : string)];
        Chat.Events.peer_disconnected events);
      return (Ok ()))
;;

let send ~max_message_size ~events =
  Rpc.Rpc.implement Chat.Protocol.send_message (fun (conn, _address) content ->
    if String.length content > max_message_size
    then (
      Log.Global.info_s
        [%message
          "rejected oversized message"
            ~length:(String.length content : int)
            (max_message_size : int)];
      (* Flush this error response before tearing the connection down, so the
           sender sees the reason rather than a bare "connection closed". *)
      don't_wait_for
        (Rpc.Connection.close
           ~wait_for_open_queries_timeout:(Time_ns.Span.of_sec 5.)
           conn);
      return (Or_error.error_string "message exceeds max-message-size"))
    else (
      Chat.Events.message events content;
      return (Ok ())))
;;

let implementations ~current ~events ~max_message_size =
  let register = register ~current ~events in
  let send = send ~max_message_size ~events in
  Rpc.Implementations.create_exn
    ~implementations:[ register; send ]
    ~on_unknown_rpc:`Close_connection
    ~on_exception:Rpc.On_exception.Close_connection
;;
