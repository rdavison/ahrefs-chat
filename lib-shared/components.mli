open! Import
open! Async

(* Alias the shared connection-event module before [open Bonsai_term] shadows
   [Event]. *)
module Conn_event = Event
open Bonsai_term

(** Shared TUI for both client and server, built with bonsai_term. *)

(** Display name of the application. *)
val app_name : string

(** What to draw on screen. *)
module Screen : sig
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
end

(** Render a screen. The conversation area is borderless (per spec): a status
    line followed by the transcript. *)
val render : Screen.t -> View.t

(** Run the interactive chat TUI until the user quits (Ctrl-C). Incoming
    [events] update the transcript and connection status; pressing Enter sends
    the input box contents via [send] and records the roundtrip. [on_disconnect]
    is the status to show when the peer leaves (the server resumes [Waiting]; the
    client shows a [Disconnected] message). *)
val run
  :  initial:Screen.t
  -> events:Conn_event.t Pipe.Reader.t
  -> send:(string -> Time_ns.Span.t Or_error.t Deferred.t)
  -> on_disconnect:Screen.status
  -> unit Deferred.Or_error.t
