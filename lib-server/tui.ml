let run connection =
  Chat.App.run
    ~initial:{ Chat.Screen.status = Waiting; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:Chat.Screen.Waiting
      (* The server resumes waiting on a client drop; it exits only on Ctrl-C. *)
    ~stop:(Deferred.never ())
;;
