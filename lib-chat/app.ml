open Bonsai_term
open Bonsai.Let_syntax

(* The app's mutable state: the on-screen model, and a flag the caller raises (via
   {!request_stop}) to ask the TUI to exit. Both are bonsai [Var]s so the running
   [Bonsai_term] app can observe them; they are hidden behind the abstract [t]. *)
type t =
  { screen_var : Screen.t Bonsai.Expert.Var.t
  ; stop_requested : bool Bonsai.Expert.Var.t
  ; send : string -> Time_ns.Span.t Or_error.t Deferred.t
  ; max_message_size : int
  }

let request_stop t = Bonsai.Expert.Var.set t.stop_requested true
let screen t = Bonsai.Expert.Var.get t.screen_var

let bridge_incoming_events_into_bonsai_model ~events ~screen_var ~on_disconnect =
  don't_wait_for
    (Pipe.iter_without_pushback events ~f:(fun event ->
       Bonsai.Expert.Var.update screen_var ~f:(fun screen ->
         Screen.apply_event ~on_disconnect screen event)))
;;

let create ~initial ~events ~send ~on_disconnect ~max_message_size =
  let screen_var = Bonsai.Expert.Var.create initial in
  bridge_incoming_events_into_bonsai_model ~events ~screen_var ~on_disconnect;
  { screen_var; stop_requested = Bonsai.Expert.Var.create false; send; max_message_size }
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

  let on_enter ~screen_var ~send ~max_message_size ~string ~set : t = function
    | Key_press { key = Enter; mods = _mods } ->
      Some
        (* Empty, or over the server's advertised limit (the input bar shows why):
           a compliant client doesn't attempt the send. Otherwise send and clear. *)
        (if String.is_empty string || String.length string > max_message_size
         then Effect.Ignore
         else
           Effect.Many
             [ Effect.of_deferred_thunk (fun () ->
                 send_and_record ~screen_var ~send string)
             ; set ""
             ])
    | _ -> None
  ;;

  (* Scroll the transcript on non-typeable keys only, so letters (incl. j/k) stay
     available for typing. *)
  let on_scroll ~(scroll : Bonsai_tui_scroller.Action.t -> unit Effect.t) : t = function
    | Key_press { key = ASCII 'e'; mods = [ Ctrl ] } -> Some (scroll Down)
    | Key_press { key = ASCII 'y'; mods = [ Ctrl ] } -> Some (scroll Up)
    | Key_press { key = Page `Up; mods = _ } -> Some (scroll Up_half_screen)
    | Key_press { key = Page `Down; mods = _ } -> Some (scroll Down_half_screen)
    | Mouse { kind = Scroll `Up; _ } -> Some (scroll Up)
    | Mouse { kind = Scroll `Down; _ } -> Some (scroll Down)
    | _ -> None
  ;;
end

(* Make the three regions visually distinct (no borders, per spec): a coloured
   status header and input footer framing the plain transcript body. Tweak the
   colours here. *)
module Style = struct
  let rgb = Attr.Color.rgb

  (* A full-width coloured bar with [content] left-aligned on it. *)
  let bar ~width ~fg ~bg content =
    let height = Int.max 1 (View.height content) in
    View.zcat
      [ View.with_colors' ~fg ~bg content
      ; View.rectangle ~attrs:[ Attr.bg bg ] ~width ~height ()
      ]
  ;;

  let status ~width =
    bar ~width ~fg:(rgb ~r:235 ~g:235 ~b:235) ~bg:(rgb ~r:38 ~g:79 ~b:120)
  ;;

  let input ~width = bar ~width ~fg:(rgb ~r:225 ~g:225 ~b:225) ~bg:(rgb ~r:45 ~g:48 ~b:56)

  (* An attention-grabbing fragment (its explicit colour survives the input bar's
     [with_colors'], which only fills in unspecified colours). *)
  let warning text = View.with_colors' ~fg:(rgb ~r:235 ~g:140 ~b:90) (View.text text)
end

let run { stop_requested; screen_var; send; max_message_size } =
  Bonsai_term.start_with_exit ~dispose:true (fun ~exit ~dimensions (local_ graph) ->
    exit_if_stop_requested ~stop_requested ~exit graph;
    let textbox = Bonsai_tui_textbox.component ~is_focused:(Bonsai.return true) graph in
    let transcript =
      let%arr screen = Bonsai.Expert.Var.value screen_var in
      Screen.transcript_to_view screen
    in
    (* The transcript scrolls within the space left between the status line and
          the input box. *)
    let transcript_dimensions =
      let%arr { Dimensions.width; height } = dimensions in
      { Dimensions.width; height = Int.max 0 (height - 2) }
    in
    let%sub ~view:scrolled_transcript, ~inject:scroll, .. =
      Bonsai_tui_scroller.component
        ~default_stuck_to_bottom:true
        ~dimensions:transcript_dimensions
        transcript
        graph
    in
    let view =
      let%arr scrolled_transcript
      and screen = Bonsai.Expert.Var.value screen_var
      and { Bonsai_tui_textbox.view = input; string; _ } = textbox
      and { Dimensions.width; _ } = dimensions in
      let input_bar =
        let length = String.length string in
        if length > max_message_size
        then
          View.hcat
            [ input
            ; Style.warning
                (sprintf "  message too long: %d/%d bytes" length max_message_size)
            ]
        else input
      in
      View.vcat
        [ Style.status ~width (Screen.Status.to_view screen.status)
        ; scrolled_transcript
        ; Style.input ~width input_bar
        ]
    in
    let handler =
      let%arr { Bonsai_tui_textbox.string; set; handler = textbox_handler; view = _view } =
        textbox
      and scroll in
      Key_handler.captured_or_else
        [ Key_handler.on_ctrl_c ~exit
        ; Key_handler.on_enter ~screen_var ~send ~max_message_size ~string ~set
        ; Key_handler.on_scroll ~scroll
        ]
        ~default:textbox_handler
    in
    ~view, ~handler)
;;
