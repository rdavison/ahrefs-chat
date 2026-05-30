open! Import
open! Async

(* Stub implementation. Returns benign values so the integration tests compile
   and run to completion (failing on expectation diffs rather than exceptions).
   Real behavior is specified by test/test_chat.ml. *)

type t = unit

let start ~port:(_ : int) ~max_message_size:(_ : int) = return ()
let port (_ : t) = 0
let events (_ : t) : Event.t Pipe.Reader.t = Pipe.of_list []
let send (_ : t) (_ : string) = return (Or_error.error_string "not implemented")
let close (_ : t) = return ()
let abort (_ : t) = return ()
