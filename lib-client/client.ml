(* The client opens a websocket to the server, builds a bidirectional RPC
   connection over it (so the server can dispatch messages back to us and we can
   ack them), then claims the server's session slot with [register]. A busy
   server answers [register] with an error, surfaced as a connect failure. *)

type t =
  { conn : Rpc.Connection.t
  ; events : Chat.Events.t
  ; max_message_size : int (* learned from the server at registration *)
  }

let events t = Chat.Events.reader t.events
let closed t = Rpc.Connection.close_finished t.conn
let max_message_size t = t.max_message_size

let connect ~host ~port =
  let uri = Uri.make ~scheme:"ws" ~host ~port ~path:"/" () in
  match%bind Cohttp_async_websocket.Client.create ~opcode:`Binary uri with
  | Error error -> return (Error error)
  | Ok (_response, websocket) ->
    let transport = Websocket.transport websocket in
    let events = Chat.Events.create () in
    (match%bind
       Async_rpc_kernel.Rpc.Connection.create
         ~implementations:(Rpc_implementations.implementations ~events)
         ~connection_state:(fun _connection -> ())
         transport
     with
     | Error exn ->
       Chat.Events.close events;
       return (Error (Error.of_exn exn))
     | Ok conn ->
       let server = sprintf "%s:%d" host port in
       let error_handler error =
         Log.Global.info_s
           [%message "connect rejected" (server : string) (error : Error.t)];
         let%map () = Rpc.Connection.close conn in
         Chat.Events.close events;
         Error error
       in
       (match%bind Rpc.Rpc.dispatch Chat.Protocol.register conn () with
        | Error dispatch_error -> error_handler dispatch_error
        | Ok result ->
          (match result with
           | Error result_error -> error_handler result_error
           | Ok { Chat.Protocol.Limits.max_message_size } ->
             Log.Global.info_s [%message "connected to server" (server : string)];
             Chat.Events.peer_connected events server;
             upon (Rpc.Connection.close_finished conn) (fun () ->
               Log.Global.info_s [%message "disconnected from server" (server : string)];
               Chat.Events.peer_disconnected events;
               Chat.Events.close events);
             return (Ok { conn; events; max_message_size }))))
;;

let send t content = Chat.Rpc_session.send t.conn content
let close t = Rpc.Connection.close t.conn
let abort t = Rpc.Connection.close t.conn
