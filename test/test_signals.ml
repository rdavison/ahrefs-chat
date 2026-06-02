(* Spawns the real server binary as a subprocess, confirms it is still running
   after a grace period, then signals it and checks it shuts down cleanly (exit
   status 0, not killed by the default signal disposition).

   Liveness is read from the wait Deferred (not signal-0, which would see an
   unreaped child as a zombie), and we only deliver the signal if the process is
   genuinely still up -- so the outcome is deterministic against today's stub
   (which exits immediately => stayed_up:false) and meaningful against the real
   server (which stays up until signalled). *)
module Expect_test_config = Async.Expect_test_config

let main_exe = "../exe/main.exe"

let server_handles signal =
  let%bind process =
    Process.create_exn ~prog:main_exe ~args:[ "server"; "-port"; "0" ] ()
  in
  let pid = Process.pid process in
  let wait = Process.collect_output_and_wait process in
  (* Wait until the server has finished starting (and installed its signal handlers)
     before signalling, so this exercises the handler rather than racing process startup
     and hitting the OS default disposition. *)
  let%bind () = Clock_ns.after (Time_ns.Span.of_sec 2.0) in
  let stayed_up = Option.is_none (Deferred.peek wait) in
  if stayed_up
  then (
    let (_sent : [ `Ok | `No_such_process ]) = Signal_unix.send signal (`Pid pid) in
    ());
  let%map { Process.Output.exit_status; stdout = _stdout; stderr = _stderr } = wait in
  printf "stayed_up:%b clean_exit:%b\n" stayed_up (Result.is_ok exit_status)
;;

let%expect_test "the server stays up and exits cleanly on SIGTERM" =
  let%bind () = server_handles Signal.term in
  [%expect {| stayed_up:true clean_exit:true |}];
  return ()
;;

let%expect_test "the server stays up and exits cleanly on SIGINT" =
  let%bind () = server_handles Signal.int in
  [%expect {| stayed_up:true clean_exit:true |}];
  return ()
;;
