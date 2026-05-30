let run connection ~server =
  Chat.App.run
    ~initial:{ Chat.Screen.status = Connected server; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:
      (Chat.Screen.Disconnected "server disconnected -- press Ctrl-C to quit")
;;
