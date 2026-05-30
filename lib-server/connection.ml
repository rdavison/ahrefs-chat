(* The server serves the chat RPCs over a websocket. It admits one client at a
   time: a client claims the single slot with [register], and a second client's
   [register] is answered with "server busy". Because the RPC connection is
   bidirectional (both peers implement [send_message]), the server can also
   dispatch messages to the connected client and measure their roundtrip. *)

module Events = Chat.Rpc_session.Events

type t =
  { event_stream : Events.t
  ; current : Rpc.Connection.t option ref
  ; http_server : (Socket.Address.Inet.t, int) Cohttp_async.Server.t
  }

let events t = Events.reader t.event_stream
let port t = Cohttp_async.Server.listening_on t.http_server

let start ~port ~max_message_size =
  let event_stream = Events.create () in
  let current = ref None in
  let register_impl =
    Rpc.Rpc.implement Chat.Protocol.register (fun (conn, address) () ->
      match !current with
      | Some _existing -> return (Or_error.error_string "server busy")
      | None ->
        current := Some conn;
        Events.reset_ids event_stream;
        Log.Global.info_s [%message "client connected" (address : string)];
        Events.peer_connected event_stream address;
        upon (Rpc.Connection.close_finished conn) (fun () ->
          match !current with
          | Some active when phys_equal active conn ->
            current := None;
            Log.Global.info_s [%message "client disconnected" (address : string)];
            Events.peer_disconnected event_stream
          | Some _ | None -> ());
        return (Ok ()))
  in
  let send_impl =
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
        Events.message event_stream content;
        return (Ok ())))
  in
  let implementations =
    Rpc.Implementations.create_exn
      ~implementations:[ register_impl; send_impl ]
      ~on_unknown_rpc:`Close_connection
      ~on_exception:Rpc.On_exception.Close_connection
  in
  (* [serve] raises (in its monitor) if the port cannot be bound, e.g. it is
     already in use; surface that as an error rather than a raw exception. *)
  match%map
    Monitor.try_with ~extract_exn:true (fun () ->
      Rpc_websocket.Rpc.serve
        ~where_to_listen:(Tcp.Where_to_listen.of_port port)
        ~implementations
        ~initial_connection_state:(fun () _initiated_from address conn ->
          conn, Socket.Address.Inet.to_string address)
        ())
  with
  | Error exn -> Error (Error.of_exn exn)
  | Ok http_server ->
    Log.Global.info_s
      [%message
        "server listening"
          ~port:(Cohttp_async.Server.listening_on http_server : int)
          (max_message_size : int)];
    Ok { event_stream; current; http_server }
;;

let send t content =
  match !(t.current) with
  | None -> return (Or_error.error_string "no client connected")
  | Some conn -> Chat.Rpc_session.send conn content
;;

let close t =
  let%bind () = Cohttp_async.Server.close t.http_server in
  let%bind () =
    match !(t.current) with
    | Some conn -> Rpc.Connection.close conn
    | None -> return ()
  in
  Events.close t.event_stream;
  return ()
;;

let abort t =
  match !(t.current) with
  | Some conn -> Rpc.Connection.close conn
  | None -> return ()
;;
