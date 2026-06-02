(* The chat protocol is two RPCs, implemented by both peers so either side can
   send to the other. Each lives in its own sub-module with the RPC itself ([rpc],
   used by both peers to [implement] it) and the caller-side [dispatch] (the one
   generic way to invoke it). The dispatch flattens the two error layers Async RPC
   returns — "did the RPC complete?" (outer) and "did the peer accept it?" (inner) —
   into a single [Or_error]. *)

module Register = struct
  (* A connecting client claims the server's single session slot; the response is
     [Error] when the server is already serving someone else ("server busy"). *)
  let rpc =
    Rpc.Rpc.create
      ~name:"register"
      ~version:0
      ~bin_query:[%bin_type_class: unit]
      ~bin_response:[%bin_type_class: unit Or_error.t]
      ~include_in_error_count:Rpc.How_to_recognize_errors.Or_error
  ;;

  let dispatch conn = Rpc.Rpc.dispatch rpc conn () >>| Or_error.join
end

module Send_message = struct
  (* Deliver one message. The payload is a raw byte string, so the protocol makes no
     assumptions about its contents. The RPC *response* is the acknowledgment, so the
     dispatch duration is the roundtrip the sender displays. *)
  let rpc =
    Rpc.Rpc.create
      ~name:"send-message"
      ~version:0
      ~bin_query:[%bin_type_class: string]
      ~bin_response:[%bin_type_class: unit Or_error.t]
      ~include_in_error_count:Rpc.How_to_recognize_errors.Or_error
  ;;

  let dispatch conn content =
    let started = Time_ns.now () in
    let%map.Deferred.Or_error () = Rpc.Rpc.dispatch rpc conn content >>| Or_error.join in
    Time_ns.abs_diff started (Time_ns.now ())
  ;;
end
