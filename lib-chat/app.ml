open Bonsai_term
open Bonsai.Let_syntax

(* The app's mutable state: the on-screen model, and a flag the caller raises (via
   {!request_stop}) to ask the TUI to exit. Both are bonsai [Var]s so the running
   [Bonsai_term] app can observe them; they are hidden behind the abstract [t]. *)
type t =
  { screen_var : Screen.t Bonsai.Expert.Var.t
  ; stop_requested : bool Bonsai.Expert.Var.t
  ; send : string -> Time_ns.Span.t Or_error.t Deferred.t
  }

let request_stop t = Bonsai.Expert.Var.set t.stop_requested true
let screen t = Bonsai.Expert.Var.get t.screen_var

let bridge_incoming_events_into_bonsai_model ~events ~screen_var ~on_disconnect =
  don't_wait_for
    (Pipe.iter_without_pushback events ~f:(fun event ->
       Bonsai.Expert.Var.update screen_var ~f:(fun screen ->
         Screen.apply_event ~on_disconnect screen event)))
;;

let create ~initial ~events ~send ~on_disconnect =
  let screen_var = Bonsai.Expert.Var.create initial in
  bridge_incoming_events_into_bonsai_model ~events ~screen_var ~on_disconnect;
  { screen_var; stop_requested = Bonsai.Expert.Var.create false; send }
;;

let send_and_record ~screen_var ~send content =
  let%map.Deferred result = send content in
  let roundtrip =
    match result with
    | Ok span -> Time_ns.Span.to_string_hum span
    | Error _error -> "not delivered"
  in
  Bonsai.Expert.Var.update screen_var ~f:(fun (screen : Screen.t) ->
    { screen with
      transcript =
        screen.transcript @ [ { sender = Me; content; roundtrip = Some roundtrip } ]
    })
;;

let exit_if_stop_requested ~stop_requested ~exit graph =
  (* Exit once a stop is requested — after a display, so the final status is shown. *)
  Bonsai.Edge.on_change
    ~trigger:`After_display
    ~equal:Bool.equal
    (Bonsai.Expert.Var.value stop_requested)
    ~callback:
      (Bonsai.return (fun should_stop -> if should_stop then exit () else Effect.Ignore))
    graph
;;

module Key_handler = struct
  (* A partial event handler: it either captures an event (returning the effect to
     run) or ignores it ([None]), passing it on to the next handler.
     cf. {!Bonsai_term.Captured_or_ignored}: [Some] ~ Captured, [None] ~ Ignored. *)
  type t = Event.t -> unit Effect.t option

  (* Run the first handler to capture [event]; if none do, fall back to [default]. *)
  let captured_or_else (handlers : t list) ~default event =
    match List.find_map handlers ~f:(fun handler -> handler event) with
    | Some effect -> effect
    | None -> default event
  ;;

  let on_ctrl_c ~exit : t = function
    | Key_press { key = ASCII ('C' | 'c'); mods = [ Ctrl ] } -> Some (exit ())
    | Key_press { key = Uchar uchar; mods = [ Ctrl ] }
      when Uchar.(of_char 'C' = uchar) || Uchar.(of_char 'c' = uchar) -> Some (exit ())
    | _ -> None
  ;;

  let on_enter ~screen_var ~send ~string ~set : t = function
    | Key_press { key = Enter; mods = _mods } ->
      Some
        (match String.is_empty string with
         | true -> Effect.Ignore (* captured, but a no-op *)
         | false ->
           Effect.Many
             [ Effect.of_deferred_thunk (fun () ->
                 send_and_record ~screen_var ~send string)
             ; set ""
             ])
    | _ -> None
  ;;
end

let run { stop_requested; screen_var; send } =
  Bonsai_term.start_with_exit
    ~dispose:true
    (fun ~exit ~dimensions:(_dimensions : Dimensions.t Bonsai.t) (local_ graph) ->
       exit_if_stop_requested ~stop_requested ~exit graph;
       let textbox =
         Bonsai_tui_textbox.component ~is_focused:(Bonsai.return true) graph
       in
       let view =
         let%arr textbox
         and screen = Bonsai.Expert.Var.value screen_var in
         View.vcat [ Screen.to_view screen; textbox.Bonsai_tui_textbox.view ]
       in
       let handler =
         let%arr { Bonsai_tui_textbox.string
                 ; set
                 ; handler = textbox_handler
                 ; view = _view
                 }
           =
           textbox
         in
         Key_handler.captured_or_else
           [ Key_handler.on_ctrl_c ~exit
           ; Key_handler.on_enter ~screen_var ~send ~string ~set
           ]
           ~default:textbox_handler
       in
       ~view, ~handler)
;;
