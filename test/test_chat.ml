(* Run async bodies inside expect tests. *)
module Expect_test_config = Async.Expect_test_config
module Event = Chat.Event

(* The websocket/RPC layers log connection teardown via the global log; silence
   it so it doesn't pollute these in-process expect tests. *)
let () = Log.Global.set_output []
let host = "127.0.0.1"
let max_size = 1024

(* Ephemeral ports vary run-to-run; render them stably. *)
let scrub_addr addr =
  match String.rsplit2 addr ~on:':' with
  | Some (h, _port) -> h ^ ":PORT"
  | None -> addr
;;

let render_event (ev : Event.t) =
  match ev with
  | Peer_connected addr -> sprintf "peer_connected %s" (scrub_addr addr)
  | Message_received { id; content } -> sprintf "recv id=%d %S" id content
  | Peer_disconnected -> "peer_disconnected"
;;

let show_events evs = List.iter evs ~f:(fun ev -> print_endline (render_event ev))

(* Drain whatever events are available within a short window. *)
let collect reader =
  let rec loop acc =
    match%bind Clock_ns.with_timeout (Time_ns.Span.of_ms 50.) (Pipe.read reader) with
    | `Result `Eof | `Timeout -> return (List.rev acc)
    | `Result (`Ok ev) -> loop (ev :: acc)
  in
  loop []
;;

let connect_exn ~port = Chat_client.Client.connect ~host ~port >>| Or_error.ok_exn

(* ------------------------------------------------------------------ *)
(* Connection lifecycle                                                *)
(* ------------------------------------------------------------------ *)

let%expect_test "a connecting client is observed by the server" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  let%bind server_events = collect (Chat_server.Server.events server) in
  show_events server_events;
  [%expect {| peer_connected 127.0.0.1:PORT |}];
  let%bind () = Chat_client.Client.close client in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

let%expect_test "a second client is rejected while the server is occupied" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let port = Chat_server.Server.port server in
  let%bind first = connect_exn ~port in
  let%bind second = Chat_client.Client.connect ~host ~port in
  print_s [%sexp (Result.map second ~f:(const "connected") : (string, Error.t) Result.t)];
  [%expect {| (Error "server busy") |}];
  let%bind () = Chat_client.Client.close first in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

let%expect_test "after a client disconnects the server resumes and accepts a new one" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let port = Chat_server.Server.port server in
  let%bind c1 = connect_exn ~port in
  let%bind () = Chat_client.Client.close c1 in
  let%bind c2 = Chat_client.Client.connect ~host ~port in
  print_s [%sexp (Result.is_ok c2 : bool)];
  [%expect {| true |}];
  let%bind server_events = collect (Chat_server.Server.events server) in
  show_events server_events;
  [%expect
    {|
    peer_connected 127.0.0.1:PORT
    peer_disconnected
    peer_connected 127.0.0.1:PORT
    |}];
  let%bind () =
    match c2 with
    | Ok c -> Chat_client.Client.close c
    | Error _error -> return ()
  in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

let%expect_test "the client observes the server disconnecting" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  let%bind () = Chat_server.Server.close server in
  let%bind client_events = collect (Chat_client.Client.events client) in
  show_events client_events;
  [%expect {|
    peer_connected 127.0.0.1:PORT
    peer_disconnected
    |}];
  let%bind () = Chat_client.Client.close client in
  return ()
;;

let%expect_test "an unclean client drop is still observed as a disconnect by the server" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  (* No clean close / no courtesy Disconnected: simulate a crash or network drop. *)
  let%bind () = Chat_client.Client.abort client in
  let%bind server_events = collect (Chat_server.Server.events server) in
  show_events server_events;
  [%expect {|
    peer_connected 127.0.0.1:PORT
    peer_disconnected
    |}];
  let%bind () = Chat_server.Server.close server in
  return ()
;;

(* ------------------------------------------------------------------ *)
(* Messaging                                                           *)
(* ------------------------------------------------------------------ *)

let%expect_test "a message delivers exact bytes and the sender sees a roundtrip time" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  (* Arbitrary bytes: all 256 values, no encoding assumptions. *)
  let payload = String.init 256 ~f:Char.of_int_exn in
  let%bind send_result = Chat_client.Client.send client payload in
  (match send_result with
   | Ok roundtrip ->
     printf
       "sent ok, roundtrip_positive=%b\n"
       (Time_ns.Span.( > ) roundtrip Time_ns.Span.zero)
   | Error e -> printf "send failed: %s\n" (Error.to_string_hum e));
  let%bind server_events = collect (Chat_server.Server.events server) in
  List.iter server_events ~f:(fun ev ->
    match (ev : Event.t) with
    | Message_received { id; content } ->
      printf
        "server recv id=%d bytes=%d intact=%b\n"
        id
        (String.length content)
        (String.equal content payload)
    | Peer_connected _ | Peer_disconnected -> ());
  [%expect
    {|
    sent ok, roundtrip_positive=true
    server recv id=0 bytes=256 intact=true
    |}];
  let%bind () = Chat_client.Client.close client in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

let%expect_test "acknowledgment works in both directions" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  let acked = function
    | Ok (_span : Time_ns.Span.t) -> "acked"
    | Error (_error : Error.t) -> "not-acked"
  in
  let%bind c2s = Chat_client.Client.send client "client to server" in
  printf "client->server: %s\n" (acked c2s);
  let%bind s2c = Chat_server.Server.send server "server to client" in
  printf "server->client: %s\n" (acked s2c);
  [%expect {|
    client->server: acked
    server->client: acked
    |}];
  let%bind () = Chat_client.Client.close client in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

let%expect_test "message ids increase monotonically per sender" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  let%bind () =
    Deferred.List.iter ~how:`Sequential [ "a"; "b"; "c" ] ~f:(fun msg ->
      let%map (_result : Time_ns.Span.t Or_error.t) =
        Chat_client.Client.send client msg
      in
      ())
  in
  let%bind server_events = collect (Chat_server.Server.events server) in
  let ids =
    List.filter_map server_events ~f:(function
      | Message_received { id; content = _content } -> Some (Int.to_string id)
      | Peer_connected _ | Peer_disconnected -> None)
  in
  printf "ids: %s\n" (String.concat ~sep:" " ids);
  [%expect {| ids: 0 1 2 |}];
  let%bind () = Chat_client.Client.close client in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

(* ------------------------------------------------------------------ *)
(* Limits and failure modes                                            *)
(* ------------------------------------------------------------------ *)

let%expect_test "the server advertises its message-size limit to a connecting client" =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  printf "client learned limit: %d\n" (Chat_client.Client.max_message_size client);
  [%expect {| client learned limit: 1024 |}];
  let%bind () = Chat_client.Client.close client in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

(* [Client.send] is the raw connection primitive (the compliant client refuses an
   oversized send in the App before ever calling it), so sending oversized here exercises
   the server's defense against a noncompliant client. *)
let%expect_test "the server rejects and disconnects a noncompliant client's oversized \
                 message"
  =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:8 >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  let%bind send_result =
    Chat_client.Client.send client "this is much longer than eight bytes"
  in
  (match send_result with
   | Ok (_span : Time_ns.Span.t) -> print_endline "unexpectedly accepted"
   | Error e -> printf "rejected: %s\n" (Error.to_string_hum e));
  let%bind client_events = collect (Chat_client.Client.events client) in
  show_events client_events;
  [%expect
    {|
    rejected: message exceeds max-message-size
    peer_connected 127.0.0.1:PORT
    peer_disconnected
    |}];
  let%bind () = Chat_client.Client.close client in
  let%bind () = Chat_server.Server.close server in
  return ()
;;

let%expect_test "an unacknowledged message is reported as failed, never partially \
                 delivered"
  =
  let%bind server =
    Chat_server.Server.start ~port:0 ~max_message_size:max_size >>| Or_error.ok_exn
  in
  let%bind client = connect_exn ~port:(Chat_server.Server.port server) in
  (* Tear the server down, then attempt a send that can never be acked. *)
  let%bind () = Chat_server.Server.close server in
  let%bind send_result = Chat_client.Client.send client "lost in transit" in
  (match send_result with
   | Ok (_span : Time_ns.Span.t) -> print_endline "unexpectedly acked"
   | Error (_error : Error.t) -> print_endline "send failed (all-or-nothing)");
  [%expect {| send failed (all-or-nothing) |}];
  let%bind () = Chat_client.Client.close client in
  return ()
;;
