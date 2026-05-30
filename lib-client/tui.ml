open! Import
open! Async

let run connection ~server =
  Components.run
    ~initial:{ Components.Screen.status = Connected server; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:
      (Components.Screen.Disconnected "server disconnected -- press Ctrl-C to quit")
;;
