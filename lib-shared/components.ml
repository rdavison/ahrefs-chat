open! Import
open Bonsai_term

let app_name = "ahrefs-chat"

module Screen = struct
  type message =
    { sender : [ `Me | `Peer ]
    ; content : string
    ; roundtrip : string option
    }

  type t =
    | Awaiting_connection
    | Connected of
        { peer : string
        ; transcript : message list
        }
end

let render_message ({ sender; content; roundtrip } : Screen.message) =
  let prefix =
    match sender with
    | `Me -> "you"
    | `Peer -> "them"
  in
  let suffix =
    match roundtrip with
    | Some roundtrip -> sprintf " (%s)" roundtrip
    | None -> ""
  in
  View.text (sprintf "%s: %s%s" prefix content suffix)

(* Borderless: the conversation is just a vertical stack of text lines. *)
let render (screen : Screen.t) =
  match screen with
  | Awaiting_connection -> View.text "Waiting for a client to connect..."
  | Connected { peer; transcript } ->
    View.vcat
      (View.text (sprintf "-- connected to %s --" peer)
       :: List.map transcript ~f:render_message)
