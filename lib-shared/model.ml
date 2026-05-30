open! Import

module Message = struct
  type t =
    | Chat of
        { id : int
        ; timestamp : float
        ; content : string
        }
    | Ack of
        { id : int
        ; roundtrip_ns : int64
        }
    | Connected of string
    | Disconnected
  [@@deriving bin_io, sexp, equal]

  (* One websocket binary frame carries one binprot-serialized message, so no
     manual length-framing is needed here. *)
  let to_string t = Bigstring.to_string (Bin_prot.Utils.bin_dump bin_writer_t t)

  let of_string s = bin_read_t (Bigstring.of_string s) ~pos_ref:(ref 0)
end

let%expect_test "binprot round-trip makes no assumptions about content bytes" =
  let roundtrips msg = Message.equal msg (Message.of_string (Message.to_string msg)) in
  let all_bytes = String.init 256 ~f:Char.of_int_exn in
  let cases =
    [ "empty content", Message.Chat { id = 0; timestamp = 0.; content = "" }
    ; ( "all 256 byte values"
      , Message.Chat { id = 1; timestamp = 1.5; content = all_bytes } )
    ; ( "embedded nulls and newlines"
      , Message.Chat { id = 2; timestamp = 2.; content = "a\x00b\nc\r\x00" } )
    ; "ack", Message.Ack { id = 7; roundtrip_ns = 123_456_789L }
    ; "connected", Message.Connected "192.168.0.1:54321"
    ; "disconnected", Message.Disconnected
    ]
  in
  List.iter cases ~f:(fun (name, msg) ->
    printf "%-28s %s\n" name (if roundtrips msg then "ok" else "MISMATCH"));
  [%expect
    {|
    empty content                ok
    all 256 byte values          ok
    embedded nulls and newlines  ok
    ack                          ok
    connected                    ok
    disconnected                 ok
    |}]
