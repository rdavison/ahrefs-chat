(* The chat protocol is two RPCs, implemented by both peers so either side can
   send to the other:

   - [register]: a connecting client claims the server's single session slot. On
     success the response carries the server's [Limits] (so a compliant client
     can respect them); it is [Error] when the server is already serving someone
     else.

   - [send_message]: deliver one message. The RPC *response* is the
     acknowledgment, and the dispatch duration is the roundtrip time. The payload
     is a raw byte string, so the protocol makes no assumptions about message
     contents. *)

module Limits = struct
  (* Session parameters the server owns and advertises to a client when it registers.
     [max_message_size] is the largest message the server will accept; a compliant
     client uses it to avoid attempting an oversized send. *)
  type t = { max_message_size : int } [@@deriving bin_io, sexp_of]
end

let register =
  Rpc.Rpc.create
    ~name:"register"
    ~version:0
    ~bin_query:[%bin_type_class: unit]
    ~bin_response:[%bin_type_class: Limits.t Or_error.t]
    ~include_in_error_count:Rpc.How_to_recognize_errors.Or_error
;;

let send_message =
  Rpc.Rpc.create
    ~name:"send-message"
    ~version:0
    ~bin_query:[%bin_type_class: string]
    ~bin_response:[%bin_type_class: unit Or_error.t]
    ~include_in_error_count:Rpc.How_to_recognize_errors.Or_error
;;
