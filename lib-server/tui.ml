let run connection =
  let app =
    Chat.App.create
      ~initial:{ Chat.Screen.status = Waiting; transcript = [] }
      ~events:(Server.events connection)
      ~send:(Server.send connection)
      ~on_disconnect:Chat.Screen.Status.Waiting
  in
  (* The server resumes waiting on a client drop; it exits only on Ctrl-C — so no
     [request_stop] is wired. *)
  Chat.App.run app
;;
