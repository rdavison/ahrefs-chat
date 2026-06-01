open Bonsai_test
open Bonsai_term
open Bonsai.Let_syntax
module Screen = Chat.Screen

(* Render a static screen and print it (the surrounding box is drawn by the test
   harness, not by our component). *)
let show ?(width = 40) ?(height = 6) screen =
  let handle =
    Bonsai_term_test.create_handle_without_handler
      ~capability:Not_ansi
      ~initial_dimensions:{ width; height }
      (fun ~dimensions:_ (local_ _graph) ->
         Bonsai.return (Screen.to_view ~max_width:width screen))
  in
  Handle.show handle
;;

let%expect_test "before a client connects, the screen is frozen on a waiting message" =
  show { Screen.status = Waiting; transcript = [] };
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
    { Screen.status = Connected "127.0.0.1"
    ; transcript =
        [ { sender = Peer; content = "hi there"; roundtrip = None }
        ; { sender = Me; content = "hello"; roundtrip = Some "0.42ms" }
        ]
    };
  [%expect
    {|
    ┌────────────────────────────────────────┐
    │-- connected to 127.0.0.1 --            │
    │(<-): hi there                          │
    │(->): hello (0.42ms)                    │
    │                                        │
    │                                        │
    └────────────────────────────────────────┘
    |}]
;;

let%expect_test "a message longer than the width wraps onto multiple lines" =
  show
    ~width:20
    { Screen.status = Connected "h"
    ; transcript =
        [ { sender = Peer
          ; content = "this message is definitely longer than twenty columns"
          ; roundtrip = None
          }
        ]
    };
  [%expect
    {|
    ┌────────────────────┐
    │-- connected to h --│
    │(<-): this message  │
    │is definitely longer│
    │than twenty columns │
    │                    │
    └────────────────────┘
    |}]
;;

let%expect_test "a multi-line message (composed with Alt+Enter) keeps its line breaks" =
  show
    ~width:20
    { Screen.status = Connected "h"
    ; transcript = [ { sender = Me; content = "line one\nline two"; roundtrip = None } ]
    };
  [%expect
    {|
    ┌────────────────────┐
    │-- connected to h --│
    │(->): line one      │
    │line two            │
    │                    │
    │                    │
    └────────────────────┘
    |}]
;;

let%expect_test "a received non-text (binary) message renders safely, never crashing" =
  (* The transcript must not assume UTF-8: a binary message's invalid bytes become
     replacement characters rather than crashing the renderer (cf. View.text, which warns
     it may crash on invalid UTF-8 — our wrapping path sanitizes instead). *)
  show
    ~width:24
    { Screen.status = Connected "peer"
    ; transcript =
        [ { sender = Peer; content = "\xff\xfe\x00\x80\x01"; roundtrip = None } ]
    };
  [%expect
    {|
    ┌────────────────────────┐
    │-- connected to peer -- │
    │(<-): ��\000�\001       │
    │                        │
    │                        │
    │                        │
    └────────────────────────┘
    |}]
;;

(* A transcript taller than the viewport is clipped; with the chat's
   [~default_stuck_to_bottom] it shows the newest lines, and scrolls on input. *)
let%expect_test "the transcript scroller clips, sticks to the bottom, and scrolls" =
  let tall_transcript =
    Bonsai.return
      (View.vcat (List.init 20 ~f:(fun i -> View.text (sprintf "line-%02d" i))))
  in
  let handle =
    Bonsai_term_test.create_handle
      ~capability:Not_ansi
      ~initial_dimensions:{ width = 8; height = 4 }
      (fun ~dimensions (local_ graph) ->
         let%sub ~view, ~less_keybindings_handler, .. =
           Bonsai_tui_scroller.component
             ~default_stuck_to_bottom:true
             ~dimensions
             tall_transcript
             graph
         in
         ~view, ~handler:less_keybindings_handler)
  in
  (* Stuck to the bottom: only the newest lines are visible. *)
  Handle.show handle;
  [%expect
    {|
    ┌────────┐
    │line-16 │
    │line-17 │
    │line-18 │
    │line-19 │
    └────────┘
    |}];
  (* [k] scrolls up one line (a "less" keybinding), revealing an older line. *)
  Bonsai_term_test.send_event handle (Key_press { key = ASCII 'k'; mods = [] });
  Handle.show handle;
  [%expect
    {|
    ┌────────┐
    │line-15 │
    │line-16 │
    │line-17 │
    │line-18 │
    └────────┘
    |}]
;;
