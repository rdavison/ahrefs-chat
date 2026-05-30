let run connection ~server =
  Chat.Components.run
    ~initial:{ Chat.Components.Screen.status = Connected server; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:
      (Chat.Components.Screen.Disconnected "server disconnected -- press Ctrl-C to quit")
;;
