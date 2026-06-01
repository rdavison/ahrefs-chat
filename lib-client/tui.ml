let run connection ~host ~port =
  let server = sprintf "%s:%d" host port in
  let app =
    Chat.App.create
      ~initial:{ Chat.Screen.status = Connected server; transcript = [] }
      ~events:(Client.events connection)
      ~send:(Client.send connection)
      ~on_disconnect:(Chat.Screen.Status.Disconnected "server disconnected")
      ~max_message_size:(Client.max_message_size connection)
  in
  (* Exit the TUI when the server drops us, instead of hanging. *)
  upon (Client.closed connection) (fun () -> Chat.App.request_stop app);
  Chat.App.run app
;;
