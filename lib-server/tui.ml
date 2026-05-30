let run connection =
  Chat.Components.run
    ~initial:{ Chat.Components.Screen.status = Waiting; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:Chat.Components.Screen.Waiting
;;
