(* The client opens a websocket to the server, builds a bidirectional RPC
   connection over it (so the server can dispatch messages back to us and we can
   ack them), then claims the server's session slot with [register]. A busy
   server answers [register] with an error, surfaced as a connect failure. *)

type t =
  { conn : Rpc.Connection.t
  ; events : Chat.Event.t Pipe.Reader.t
  }

let events t = t.events
let closed t = Rpc.Connection.close_finished t.conn

let connect ~host ~port =
  let uri = Uri.make ~scheme:"ws" ~host ~port ~path:"/" () in
  match%bind Cohttp_async_websocket.Client.create ~opcode:`Binary uri with
  | Error error -> return (Error error)
  | Ok (_response, websocket) ->
    let transport = Websocket.transport websocket in
    let events, events_w = Pipe.create () in
    let recv_id = ref 0 in
    let emit event =
      if not (Pipe.is_closed events_w) then Pipe.write_without_pushback events_w event
    in
    let send_impl =
      Rpc.Rpc.implement Chat.Protocol.send_message (fun () content ->
        let id = !recv_id in
        incr recv_id;
        emit (Chat.Event.Message_received { id; content });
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
       Pipe.close events_w;
       return (Error (Error.of_exn exn))
     | Ok conn ->
       let server = sprintf "%s:%d" host port in
       (match%bind Rpc.Rpc.dispatch Chat.Protocol.register conn () with
        | Error error | Ok (Error error) ->
          Log.Global.info_s
            [%message "connect rejected" (server : string) (error : Error.t)];
          let%map () = Rpc.Connection.close conn in
          Pipe.close events_w;
          Error error
        | Ok (Ok ()) ->
          Log.Global.info_s [%message "connected to server" (server : string)];
          emit (Chat.Event.Peer_connected server);
          upon (Rpc.Connection.close_finished conn) (fun () ->
            Log.Global.info_s [%message "disconnected from server" (server : string)];
            emit Chat.Event.Peer_disconnected;
            if not (Pipe.is_closed events_w) then Pipe.close events_w);
          return (Ok { conn; events })))
;;

let send t content =
  let started = Time_ns.now () in
  match%map Rpc.Rpc.dispatch Chat.Protocol.send_message t.conn content with
  | Error error -> Error error
  | Ok (Error error) -> Error error
  | Ok (Ok ()) -> Ok (Time_ns.diff (Time_ns.now ()) started)
;;

let close t = Rpc.Connection.close t.conn
let abort t = Rpc.Connection.close t.conn
