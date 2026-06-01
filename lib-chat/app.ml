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

  (* Plain Enter sends the current input and clears it; [Alt]+Enter (below) inserts a
     newline instead. *)
  let on_enter ~screen_var ~send ~text ~set_text : t = function
    | Key_press { key = Enter; mods = [] } ->
      Some
        (match String.is_empty text with
         | true -> Effect.Ignore (* captured, but a no-op *)
         | false ->
           Effect.Many
             [ Effect.of_deferred_thunk (fun () -> send_and_record ~screen_var ~send text)
             ; set_text ""
             ])
    | _ -> None
  ;;

  (* [Alt]+Enter inserts a literal newline into the input (terminals can't distinguish
     [Shift]+Enter from plain Enter, so [Alt] is the modifier we can actually see). *)
  let on_newline
    ~(send_actions : Bonsai_tui_text_editor.Action.t Nonempty_list.t -> unit Effect.t)
    : t
    = function
    | Key_press { key = Enter; mods = [ Meta ] } ->
      Some (send_actions (Nonempty_list.singleton Bonsai_tui_text_editor.Action.Newline))
    | _ -> None
  ;;

  (* Scroll the transcript on non-typeable keys only, so everything else stays available
     for editing the input. (Plain letters and Ctrl-chords belong to the editor.) *)
  let on_scroll ~(scroll : Bonsai_tui_scroller.Action.t -> unit Effect.t) : t = function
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

  (* Dim placeholder shown while the input is empty, so it reads as "type here". Its
     explicit (dim) colour survives the input bar's [with_colors']. *)
  let ghost text = View.text ~attrs:[ Attr.fg (rgb ~r:130 ~g:130 ~b:140) ] text
end

let run { stop_requested; screen_var; send } =
  Bonsai_term.start_with_exit ~dispose:true (fun ~exit ~dimensions (local_ graph) ->
    exit_if_stop_requested ~stop_requested ~exit graph;
    (* The input is a multi-line text editor: it word-wraps and grows with its content,
       up to half the screen (then it scrolls internally). *)
    let editor =
      let width =
        let%arr { Dimensions.width; _ } = dimensions in
        width
      in
      let max_height =
        let%arr { Dimensions.height; _ } = dimensions in
        Int.max 1 (height / 2)
      in
      Bonsai_tui_text_editor.component
        ~text_attrs:(Bonsai.return [])
        ~width
        ~max_height
        graph
    in
    let input = editor.Bonsai_tui_text_editor.view in
    let transcript =
      let%arr screen = Bonsai.Expert.Var.value screen_var
      and { Dimensions.width; _ } = dimensions in
      Screen.transcript_to_view ~max_width:width screen
    in
    (* The transcript fills the space left between the status line (one row) and the
       input box (however tall it currently is), so the input stays pinned to the bottom
       and grows upward into the transcript. *)
    let transcript_dimensions =
      let%arr { Dimensions.width; height } = dimensions
      and input in
      { Dimensions.width; height = Int.max 0 (height - 1 - View.height input) }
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
      and input
      and text = editor.Bonsai_tui_text_editor.text
      and { Dimensions.width; _ } = dimensions in
      (* Empty input shows the placeholder; the moment there's text, show the editor
         (which carries the cursor) instead. Both are one row tall, so the layout is
         unchanged either way. *)
      let input_view =
        if String.is_empty text then Style.ghost "Type a message..." else input
      in
      View.vcat
        [ Style.status ~width (Screen.Status.to_view screen.status)
        ; scrolled_transcript
        ; Style.input ~width input_view
        ]
    in
    (* Place the terminal cursor where the editor's cursor lands within the whole view. *)
    let set_cursor = Effect.set_cursor graph in
    let cursor =
      let%arr view
      and get_cursor_position = editor.Bonsai_tui_text_editor.get_cursor_position in
      Option.map (get_cursor_position view) ~f:(fun position ->
        { Cursor.position; kind = Cursor.Kind.Bar_blinking })
    in
    Bonsai.Edge.on_change
      ~trigger:`After_display
      ~equal:[%equal: Cursor.t option]
      cursor
      ~callback:
        (let%arr set_cursor in
         fun cursor -> set_cursor cursor)
      graph;
    let handler =
      let%arr text = editor.Bonsai_tui_text_editor.text
      and set_text = editor.Bonsai_tui_text_editor.set_text
      and send_actions = editor.Bonsai_tui_text_editor.send_actions
      and scroll in
      Key_handler.captured_or_else
        [ Key_handler.on_ctrl_c ~exit
        ; Key_handler.on_enter ~screen_var ~send ~text ~set_text
        ; Key_handler.on_newline ~send_actions
        ; Key_handler.on_scroll ~scroll
        ]
        ~default:(Bonsai_tui_text_editor.default_keybindings_handler send_actions)
    in
    ~view, ~handler)
;;
