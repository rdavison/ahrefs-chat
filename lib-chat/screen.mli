(** The TUI's view model: what to draw, and how connection events change it. Pure — none
    of the bonsai_term app wiring lives here (that is {!Chat.App}). *)

module Sender : sig
  type t =
    | Me
    | Peer
  [@@deriving sexp]
end

module Message : sig
  type t =
    { sender : Sender.t
    ; content : string
    ; roundtrip : string option
    (** roundtrip time shown next to one's own acknowledged messages *)
    }
  [@@deriving sexp]

  (** Render the message, wrapping to [max_width] display columns. *)
  val to_view : max_width:int -> t -> Bonsai_term.View.t
end

module Status : sig
  type t =
    | Waiting (** server, before a client connects *)
    | Connected of string (** peer ip/host *)
    | Disconnected of string (** message to show after the peer leaves *)
  [@@deriving sexp]

  val to_view : t -> Bonsai_term.View.t
end

type t =
  { status : Status.t
  ; transcript : Message.t list (** oldest first *)
  }
[@@deriving sexp_of]

(** Render the screen as a borderless view: a status line above the transcript, with
    messages wrapped to [max_width]. *)
val to_view : max_width:int -> t -> Bonsai_term.View.t

(** Render just the transcript (no status line) — the part the app makes scrollable — with
    messages wrapped to [max_width]. *)
val transcript_to_view : max_width:int -> t -> Bonsai_term.View.t

(** Update the screen for an incoming connection event. [on_disconnect] is the status to
    show when the peer leaves (the server resumes [Waiting]; the client shows a
    [Disconnected] message). *)
val apply_event : on_disconnect:Status.t -> t -> Event.t -> t
