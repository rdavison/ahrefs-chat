let register ~slot ~events =
  Rpc.Rpc.implement Chat.Protocol.Register.rpc (fun (conn, address) () ->
    match Slot.try_claim slot conn with
    | `Busy -> return (Or_error.error_string "server busy")
    | `Claimed ->
      Chat.Events.reset_ids events;
      Log.Global.info_s [%message "client connected" (address : string)];
      Chat.Events.peer_connected events address;
      upon (Rpc.Connection.close_finished conn) (fun () ->
        Log.Global.info_s [%message "client disconnected" (address : string)];
        Chat.Events.peer_disconnected events);
      return (Ok ()))
;;

let send ~events =
  Rpc.Rpc.implement Chat.Protocol.Send_message.rpc (fun (_conn, _address) content ->
    Chat.Events.message events content;
    return (Ok ()))
;;

let implementations ~slot ~events =
  let register = register ~slot ~events in
  let send = send ~events in
  Rpc.Implementations.create_exn
    ~implementations:[ register; send ]
    ~on_unknown_rpc:`Close_connection
    ~on_exception:Rpc.On_exception.Close_connection
;;
