(* The client opens a websocket to the server, builds a bidirectional RPC
   connection over it (so the server can dispatch messages back to us and we can
   ack them), then claims the server's session slot with [register]. A busy
   server answers [register] with an error, surfaced as a connect failure. *)

module Events = Chat.Rpc_session.Events

type t =
  { conn : Rpc.Connection.t
  ; event_stream : Events.t
  }

let events t = Events.reader t.event_stream
let closed t = Rpc.Connection.close_finished t.conn

let connect ~host ~port =
  let uri = Uri.make ~scheme:"ws" ~host ~port ~path:"/" () in
  match%bind Cohttp_async_websocket.Client.create ~opcode:`Binary uri with
  | Error error -> return (Error error)
  | Ok (_response, websocket) ->
    let transport = Websocket.transport websocket in
    let event_stream = Events.create () in
    let send_impl =
      Rpc.Rpc.implement Chat.Protocol.send_message (fun () content ->
        Events.message event_stream content;
        return (Ok ()))
    in
    let implementations =
      Rpc.Implementations.create_exn
        ~implementations:[ send_impl ]
        ~on_unknown_rpc:`Close_connection
        ~on_exception:Rpc.On_exception.Close_connection
    in
    (match%bind
       Async_rpc_kernel.Rpc.Connection.create
         ~implementations
         ~connection_state:(fun _connection -> ())
         transport
     with
     | Error exn ->
       Events.close event_stream;
       return (Error (Error.of_exn exn))
     | Ok conn ->
       let server = sprintf "%s:%d" host port in
       (match%bind Rpc.Rpc.dispatch Chat.Protocol.register conn () with
        | Error error | Ok (Error error) ->
          Log.Global.info_s
            [%message "connect rejected" (server : string) (error : Error.t)];
          let%map () = Rpc.Connection.close conn in
          Events.close event_stream;
          Error error
        | Ok (Ok ()) ->
          Log.Global.info_s [%message "connected to server" (server : string)];
          Events.peer_connected event_stream server;
          upon (Rpc.Connection.close_finished conn) (fun () ->
            Log.Global.info_s [%message "disconnected from server" (server : string)];
            Events.peer_disconnected event_stream;
            Events.close event_stream);
          return (Ok { conn; event_stream })))
;;

let send t content = Chat.Rpc_session.send t.conn content
let close t = Rpc.Connection.close t.conn
let abort t = Rpc.Connection.close t.conn
