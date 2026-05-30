open! Import
open! Async

let command =
  Command.async
    ~summary:"run in client mode: connect to a chat server"
    (let%map_open.Command host = anon ("HOST" %: string)
     and port =
       flag
         "-port"
         (optional_with_default 8080 int)
         ~doc:"PORT server port (default 8080)"
     in
     fun () ->
       Core.printf "client: hello, would connect to %s:%d\n%!" host port;
       Deferred.unit)
