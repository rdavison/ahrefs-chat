open! Import
open! Async

let command =
  Command.async
    ~summary:"run in server mode: wait for a client to connect"
    (let%map_open.Command port =
       flag
         "-port"
         (optional_with_default 8080 int)
         ~doc:"PORT listen port (default 8080)"
     and max_message_size =
       flag
         "-max-message-size"
         (optional_with_default 65536 int)
         ~doc:"BYTES maximum allowed message size (default 65536)"
     in
     fun () ->
       Core.printf
         "server: hello, would listen on port %d (max message size %d bytes)\n%!"
         port
         max_message_size;
       Deferred.unit)
