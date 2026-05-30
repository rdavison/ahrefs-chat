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

let run ~initial ~events ~send ~on_disconnect =
  let model_var = Bonsai.Expert.Var.create initial in
  (* Bridge incoming connection events into the Bonsai model. *)
  don't_wait_for
    (Pipe.iter_without_pushback events ~f:(fun event ->
       Bonsai.Expert.Var.update model_var ~f:(fun screen ->
         Screen.apply_event ~on_disconnect screen event)));
  let app ~dimensions:(_dimensions : Dimensions.t Bonsai.t) (local_ graph) =
    let textbox = Bonsai_tui_textbox.component ~is_focused:(Bonsai.return true) graph in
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
