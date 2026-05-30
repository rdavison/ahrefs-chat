open! Import
open! Async

let run connection =
  Components.run
    ~initial:{ Components.Screen.status = Waiting; transcript = [] }
    ~events:(Connection.events connection)
    ~send:(Connection.send connection)
    ~on_disconnect:Components.Screen.Waiting
;;
