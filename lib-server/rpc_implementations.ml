let register ~current ~events =
  Rpc.Rpc.implement Chat.Protocol.Register.rpc (fun (conn, address) () ->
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

let send ~events =
  Rpc.Rpc.implement Chat.Protocol.Send_message.rpc (fun (_conn, _address) content ->
    Chat.Events.message events content;
    return (Ok ()))
;;

let implementations ~current ~events =
  let register = register ~current ~events in
  let send = send ~events in
  Rpc.Implementations.create_exn
    ~implementations:[ register; send ]
    ~on_unknown_rpc:`Close_connection
    ~on_exception:Rpc.On_exception.Close_connection
;;
