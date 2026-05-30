open Bonsai_term
open Bonsai.Let_syntax

let send_and_record ~model_var ~send content =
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

let run ~initial ~events ~send ~on_disconnect ~stop =
  let model_var = Bonsai.Expert.Var.create initial in
  (* Bridge incoming connection events into the Bonsai model. *)
  don't_wait_for
    (Pipe.iter_without_pushback events ~f:(fun event ->
       Bonsai.Expert.Var.update model_var ~f:(fun screen ->
         Screen.apply_event ~on_disconnect screen event)));
  (* [stop] (e.g. the peer disconnecting) asks the TUI to exit; surface it as a
     Bonsai value so the app can run the [exit] effect. *)
  let stop_var = Bonsai.Expert.Var.create false in
  upon stop (fun () -> Bonsai.Expert.Var.set stop_var true);
  let app ~exit ~dimensions:(_dimensions : Dimensions.t Bonsai.t) (local_ graph) =
    let textbox = Bonsai_tui_textbox.component ~is_focused:(Bonsai.return true) graph in
    (* Exit once [stop] fires — after a display, so the final status is shown. *)
    Bonsai.Edge.on_change
      ~trigger:`After_display
      ~equal:Bool.equal
      (Bonsai.Expert.Var.value stop_var)
      ~callback:
        (Bonsai.return (fun should_stop -> if should_stop then exit () else Effect.Ignore))
      graph;
    let view =
      let%arr textbox
      and model = Bonsai.Expert.Var.value model_var in
      View.vcat [ Screen.render model; textbox.Bonsai_tui_textbox.view ]
    in
    let handler =
      let%arr { Bonsai_tui_textbox.string; set; handler = input_handler; view = _view } =
        textbox
      in
      fun (event : Event.t) ->
        match event with
        (* Ctrl-C quits (matching bonsai_term's own [start]). *)
        | Key_press { key = ASCII ('C' | 'c'); mods = [ Ctrl ] } -> exit ()
        | Key_press { key = Uchar uchar; mods = [ Ctrl ] }
          when Uchar.equal (Uchar.of_char 'C') uchar
               || Uchar.equal (Uchar.of_char 'c') uchar -> exit ()
        | Key_press { key = Enter; mods = _mods } ->
          if String.is_empty string
          then Effect.Ignore
          else
            Effect.Many
              [ Effect.of_deferred_thunk (fun () ->
                  send_and_record ~model_var ~send string)
              ; set ""
              ]
        (* Anything else: hand off to the textbox's own handler. *)
        | Key_press _ | Mouse _ | Paste _ -> input_handler event
    in
    ~view, ~handler
  in
  Bonsai_term.start_with_exit ~dispose:true app
;;
