let send ~events =
  Rpc.Rpc.implement Chat.Protocol.Send_message.rpc (fun () content ->
    Chat.Events.message events content;
    return (Ok ()))
;;

let implementations ~events =
  let send = send ~events in
  Rpc.Implementations.create_exn
    ~implementations:[ send ]
    ~on_unknown_rpc:`Close_connection
    ~on_exception:Rpc.On_exception.Close_connection
;;
