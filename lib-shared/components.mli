open! Import
open Bonsai_term

(** Shared TUI building blocks used by both client and server, built with
    bonsai_term. *)

(** Display name of the application. *)
val app_name : string

(** The state to be drawn on screen. *)
module Screen : sig
  type message =
    { sender : [ `Me | `Peer ]
    ; content : string
    ; roundtrip : string option
        (** roundtrip time to show next to one's own acknowledged messages *)
    }

  type t =
    | Awaiting_connection (** frozen waiting state, before a client connects *)
    | Connected of
        { peer : string
        ; transcript : message list (** oldest first *)
        }
end

(** Render the chat screen. The conversation area is borderless (per spec).
    Before a client connects, the screen is frozen on a waiting message. *)
val render : Screen.t -> View.t
