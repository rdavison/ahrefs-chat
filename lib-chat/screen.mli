(** The TUI's view model: what to draw, and how connection events change it. Pure — none
    of the bonsai_term app wiring lives here (that is {!Chat.App}). *)

type message =
  { sender : [ `Me | `Peer ]
  ; content : string
  ; roundtrip : string option
  (** roundtrip time shown next to one's own acknowledged messages *)
  }

type status =
  | Waiting (** server, before a client connects *)
  | Connected of string (** peer ip/host *)
  | Disconnected of string (** message to show after the peer leaves *)

type t =
  { status : status
  ; transcript : message list (** oldest first *)
  }

(** Render the screen as a borderless view: a status line above the transcript. *)
val render : t -> Bonsai_term.View.t

(** Update the screen for an incoming connection event. [on_disconnect] is the status to
    show when the peer leaves (the server resumes [Waiting]; the client shows a
    [Disconnected] message). *)
val apply_event : on_disconnect:status -> t -> Event.t -> t
