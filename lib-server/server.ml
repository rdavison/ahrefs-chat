(* The server serves the chat RPCs over a websocket. It admits one client at a
   time: a client claims the single slot with [register], and a second client's
   [register] is answered with "server busy". Because the RPC connection is
   bidirectional (both peers implement [send_message]), the server can also
   dispatch messages to the connected client and measure their roundtrip. *)

type t =
  { events : Chat.Events.t
  ; slot : Slot.t
  ; http_server : (Socket.Address.Inet.t, int) Cohttp_async.Server.t
  }

let events t = Chat.Events.reader t.events
let port t = Cohttp_async.Server.listening_on t.http_server

let start ~port =
  let events = Chat.Events.create () in
  let slot = Slot.none () in
  let monitored_http_server =
    (* [serve] raises (in its monitor) if the port cannot be bound, e.g. it is
     already in use; surface that as an error rather than a raw exception. *)
    Monitor.try_with ~extract_exn:true (fun () ->
      Rpc_websocket.Rpc.serve
        ~where_to_listen:(Tcp.Where_to_listen.of_port port)
        ~implementations:(Rpc_implementations.implementations ~slot ~events)
        ~initial_connection_state:(fun () _initiated_from address conn ->
          conn, Socket.Address.Inet.to_string address)
        ())
  in
  match%map monitored_http_server with
  | Error exn -> Error (Error.of_exn exn)
  | Ok http_server ->
    Log.Global.info_s
      [%message
        "server listening" ~port:(Cohttp_async.Server.listening_on http_server : int)];
    Ok { events; slot; http_server }
;;

let send t content =
  match Slot.connected t.slot with
  | None -> return (Or_error.error_string "no client connected")
  | Some conn -> Chat.Protocol.Send_message.dispatch conn content
;;

let close t =
  let%bind () = Cohttp_async.Server.close t.http_server in
  let%bind () =
    match Slot.connected t.slot with
    | Some conn -> Rpc.Connection.close conn
    | None -> return ()
  in
  Chat.Events.close t.events;
  return ()
;;

let abort t =
  match Slot.connected t.slot with
  | Some conn -> Rpc.Connection.close conn
  | None -> return ()
;;
