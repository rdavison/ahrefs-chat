let run connection =
  Chat.App.run
    ~initial:{ Chat.Screen.status = Waiting; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:Chat.Screen.Waiting
;;
