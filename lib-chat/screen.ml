(* Alias [View] rather than [open Bonsai_term], so [Event] keeps referring to our
   own connection-event module instead of bonsai_term's keyboard/mouse one. *)
module View = Bonsai_term.View

type message =
  { sender : [ `Me | `Peer ]
  ; content : string
  ; roundtrip : string option
  }

type status =
  | Waiting
  | Connected of string
  | Disconnected of string

type t =
  { status : status
  ; transcript : message list
  }

let render_message ({ sender; content; roundtrip } : message) =
  let direction =
    match sender with
    | `Me -> "->"
    | `Peer -> "<-"
  in
  let suffix =
    match roundtrip with
    | Some roundtrip -> sprintf "(%s)" roundtrip
    | None -> ""
  in
  View.text (sprintf "(%s): %s %s" direction content suffix)
;;

let render_status = function
  | Waiting -> View.text "Waiting for a client to connect..."
  | Connected peer -> View.text (sprintf "-- connected to %s --" peer)
  | Disconnected message -> View.text message
;;

(* Borderless: the conversation is a vertical stack of a status line followed by
   the transcript lines. *)
let render ({ status; transcript } : t) =
  View.vcat (render_status status :: List.map transcript ~f:render_message)
;;

let apply_event ~on_disconnect (screen : t) (event : Event.t) : t =
  match event with
  | Peer_connected peer -> { screen with status = Connected peer }
  | Peer_disconnected -> { screen with status = on_disconnect }
  | Message_received { id = _id; content } ->
    { screen with
      transcript = screen.transcript @ [ { sender = `Peer; content; roundtrip = None } ]
    }
;;
