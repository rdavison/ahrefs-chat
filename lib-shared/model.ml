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
  [@@deriving bin_io, sexp]
end
