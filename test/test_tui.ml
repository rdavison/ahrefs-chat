open! Core
open Bonsai_test
open Bonsai_term
module Components = Shared.Components

(* Render a static screen and print it (the surrounding box is drawn by the test
   harness, not by our component). *)
let show ?(width = 40) ?(height = 6) screen =
  let handle =
    Bonsai_term_test.create_handle_without_handler
      ~capability:Not_ansi
      ~initial_dimensions:{ width; height }
      (fun ~dimensions:_ (local_ _graph) -> Bonsai.return (Components.render screen))
  in
  Handle.show handle
;;

let%expect_test "before a client connects, the screen is frozen on a waiting message" =
  show { Components.Screen.status = Waiting; transcript = [] };
  [%expect
    {|
    ┌────────────────────────────────────────┐
    │Waiting for a client to connect...      │
    │                                        │
    │                                        │
    │                                        │
    │                                        │
    └────────────────────────────────────────┘
    |}]
;;

let%expect_test "a connected conversation shows messages with roundtrips and no borders" =
  show
    { Components.Screen.status = Connected "127.0.0.1"
    ; transcript =
        [ { sender = `Peer; content = "hi there"; roundtrip = None }
        ; { sender = `Me; content = "hello"; roundtrip = Some "0.42ms" }
        ]
    };
  [%expect
    {|
    ┌────────────────────────────────────────┐
    │-- connected to 127.0.0.1 --            │
    │them: hi there                          │
    │you: hello (0.42ms)                     │
    │                                        │
    │                                        │
    └────────────────────────────────────────┘
    |}]
;;
