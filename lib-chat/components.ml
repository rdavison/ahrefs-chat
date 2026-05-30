(* Alias the shared connection-event module before [open Bonsai_term] shadows
   [Event] with bonsai_term's own keyboard/mouse [Event]. *)
module Conn_event = Event
open Bonsai_term
open Bonsai.Let_syntax

let app_name = "ahrefs-chat"

module Screen = struct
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
;;

let render_status (status : Screen.status) =
  match status with
  | Waiting -> View.text "Waiting for a client to connect..."
  | Connected peer -> View.text (sprintf "-- connected to %s --" peer)
  | Disconnected message -> View.text message
;;

(* Borderless: the conversation is a vertical stack of a status line followed by
   the transcript lines. *)
let render ({ status; transcript } : Screen.t) =
  View.vcat (render_status status :: List.map transcript ~f:render_message)
;;

let apply_event ~on_disconnect (screen : Screen.t) (event : Conn_event.t) : Screen.t =
  match event with
  | Peer_connected peer -> { screen with status = Connected peer }
  | Peer_disconnected -> { screen with status = on_disconnect }
  | Message_received { id = _id; content } ->
    { screen with
      transcript = screen.transcript @ [ { sender = `Peer; content; roundtrip = None } ]
    }
;;

let send_and_record ~model_var ~send content =
  (* Use Async's [Deferred.map] explicitly: [open Bonsai.Let_syntax] has rebound
     [let%map] to the Bonsai applicative. *)
  Deferred.map (send content) ~f:(fun result ->
    let roundtrip =
      match result with
      | Ok span -> Time_ns.Span.to_string_hum span
      | Error _error -> "not delivered"
    in
    Bonsai.Expert.Var.update model_var ~f:(fun (screen : Screen.t) ->
      { screen with
        transcript =
          screen.transcript @ [ { sender = `Me; content; roundtrip = Some roundtrip } ]
      }))
;;

let run ~initial ~events ~send ~on_disconnect =
  let model_var = Bonsai.Expert.Var.create initial in
  (* Bridge incoming connection events into the Bonsai model. *)
  don't_wait_for
    (Pipe.iter_without_pushback events ~f:(fun event ->
       Bonsai.Expert.Var.update model_var ~f:(fun screen ->
         apply_event ~on_disconnect screen event)));
  let app ~dimensions:(_dimensions : Dimensions.t Bonsai.t) (local_ graph) =
    let textbox = Bonsai_tui_textbox.component ~is_focused:(Bonsai.return true) graph in
    let view =
      let%arr textbox
      and model = Bonsai.Expert.Var.value model_var in
      View.vcat [ render model; textbox.Bonsai_tui_textbox.view ]
    in
    let handler =
      let%arr { Bonsai_tui_textbox.string; set; handler = input_handler; view = _view } =
        textbox
      in
      fun (event : Event.t) ->
        match event with
        | Key_press { key = Enter; mods = _mods } ->
          if String.is_empty string
          then Effect.Ignore
          else
            Effect.Many
              [ Effect.of_deferred_thunk (fun () ->
                  send_and_record ~model_var ~send string)
              ; set ""
              ]
        (* Anything other than Enter: hand off to the textbox's own handler. The
           [_] payloads are forced by the or-pattern over distinct constructors. *)
        | Key_press _ | Mouse _ | Paste _ -> input_handler event
    in
    ~view, ~handler
  in
  Bonsai_term.start ~dispose:true app
;;
