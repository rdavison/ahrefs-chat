let send conn content =
  let started = Time_ns.now () in
  match%map Rpc.Rpc.dispatch Protocol.send_message conn content with
  | Error error | Ok (Error error) -> Error error
  | Ok (Ok ()) -> Ok (Time_ns.diff (Time_ns.now ()) started)
;;

module Events = struct
  type t =
    { reader : Event.t Pipe.Reader.t
    ; writer : Event.t Pipe.Writer.t
    ; mutable next_id : int
    }

  let create () =
    let reader, writer = Pipe.create () in
    { reader; writer; next_id = 0 }
  ;;

  let reader t = t.reader

  let emit t event =
    if not (Pipe.is_closed t.writer) then Pipe.write_without_pushback t.writer event
  ;;

  let peer_connected t address = emit t (Event.Peer_connected address)
  let peer_disconnected t = emit t Event.Peer_disconnected

  let message t content =
    let id = t.next_id in
    t.next_id <- id + 1;
    emit t (Event.Message_received { id; content })
  ;;

  let reset_ids t = t.next_id <- 0
  let close t = if not (Pipe.is_closed t.writer) then Pipe.close t.writer
end
