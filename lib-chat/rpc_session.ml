let send conn content =
  let started = Time_ns.now () in
  match%map Rpc.Rpc.dispatch Protocol.send_message conn content with
  | Error dispatch_error -> Error dispatch_error
  | Ok result ->
    (match result with
     | Error result_error -> Error result_error
     | Ok () ->
       let ended = Time_ns.now () in
       let duration = Time_ns.abs_diff started ended in
       Ok duration)
;;
