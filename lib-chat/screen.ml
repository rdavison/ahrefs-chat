(* Alias [View] rather than [open Bonsai_term], so [Event] keeps referring to our
   own connection-event module instead of bonsai_term's keyboard/mouse one. *)
module View = Bonsai_term.View

module Sender = struct
  type t =
    | Me
    | Peer
  [@@deriving sexp]

  let message_prefix = function
    | Me -> "->"
    | Peer -> "<-"
  ;;
end

module Message = struct
  type t =
    { sender : Sender.t
    ; content : string
    ; roundtrip : string option
    }
  [@@deriving sexp]

  (* Wrap to [max_width] so a long message spills onto more lines rather than being
     clipped at the edge of the screen. *)
  let to_view ~max_width { sender; content; roundtrip } =
    let prefix = Sender.message_prefix sender in
    let suffix =
      match roundtrip with
      | Some roundtrip -> sprintf "(%s)" roundtrip
      | None -> ""
    in
    Bonsai_tui_typography.text_wrap
      ~max_width
      (sprintf "(%s): %s %s" prefix content suffix)
  ;;
end

module Status = struct
  type t =
    | Waiting
    | Connected of string
    | Disconnected of string
  [@@deriving sexp]

  let to_view : t -> View.t = function
    | Waiting -> View.text "Waiting for a client to connect..."
    | Connected peer -> View.text (sprintf "-- connected to %s --" peer)
    | Disconnected message -> View.text message
  ;;
end

type t =
  { status : Status.t
  ; transcript : Message.t list
  }
[@@deriving sexp]

(* The transcript on its own (no status line). Kept separate from the status so
   the app can make just the transcript scrollable. Messages wrap to [max_width]. *)
let transcript_to_view ~max_width (t : t) =
  View.vcat (List.map t.transcript ~f:(Message.to_view ~max_width))
;;

(* Borderless: the conversation is a vertical stack of a status line followed by
   the (wrapped) transcript lines. *)
let to_view ~max_width { status; transcript } =
  View.vcat (Status.to_view status :: List.map transcript ~f:(Message.to_view ~max_width))
;;

let apply_event ~on_disconnect (screen : t) (event : Event.t) : t =
  match event with
  | Peer_connected peer -> { screen with status = Connected peer }
  | Peer_disconnected -> { screen with status = on_disconnect }
  | Message_received { id = _id; content } ->
    { screen with
      transcript = screen.transcript @ [ { sender = Peer; content; roundtrip = None } ]
    }
;;
