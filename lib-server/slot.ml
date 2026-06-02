(* A [ref] is the right tool here: "which client is connected" is genuine state that
   evolves as clients come and go, shared between the [register] handler and the send
   path. Encapsulating it keeps the claim/auto-release invariant in one place. The
   check-and-claim is atomic — Async is cooperative and there is no [bind] between reading
   and writing — so two clients can't both win the slot. *)
type t = Rpc.Connection.t option ref

let none () : t = ref None
let connected (t : t) = !t

let try_claim (t : t) conn =
  match !t with
  | Some _existing -> `Busy
  | None ->
    t := Some conn;
    upon (Rpc.Connection.close_finished conn) (fun () -> t := None);
    `Claimed
;;
