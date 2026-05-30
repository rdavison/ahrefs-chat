(* Drives the real built binary as a subprocess, so Command's [exit] is contained
   to the child. We assert on [-help] shape and error handling, which stay stable
   regardless of how server/client are eventually implemented. *)
module Expect_test_config = Async.Expect_test_config

(* Resolved relative to the inline-test runner's cwd (_build/default/test). *)
let main_exe = "../exe/main.exe"

let run args =
  let%bind process = Process.create_exn ~prog:main_exe ~args () in
  Process.collect_output_and_wait process
;;

let%expect_test "top level lists the client and server subcommands" =
  let%bind { Process.Output.stdout; stderr = _stderr; exit_status = _exit_status } =
    run [ "-help" ]
  in
  let has substring = String.is_substring stdout ~substring in
  printf "client:%b server:%b\n" (has "client") (has "server");
  [%expect {| client:true server:true |}];
  return ()
;;

let%expect_test "server -help documents -port and -max-message-size with defaults" =
  let%bind { Process.Output.stdout; stderr = _stderr; exit_status = _exit_status } =
    run [ "server"; "-help" ]
  in
  let has substring = String.is_substring stdout ~substring in
  printf
    "port_flag:%b size_flag:%b port_default:%b size_default:%b\n"
    (has "-port")
    (has "-max-message-size")
    (has "8080")
    (has "65536");
  [%expect {| port_flag:true size_flag:true port_default:true size_default:true |}];
  return ()
;;

let%expect_test "client -help documents the HOST argument and -port" =
  let%bind { Process.Output.stdout; stderr = _stderr; exit_status = _exit_status } =
    run [ "client"; "-help" ]
  in
  let has substring = String.is_substring stdout ~substring in
  printf "host_arg:%b port_flag:%b\n" (has "HOST") (has "-port");
  [%expect {| host_arg:true port_flag:true |}];
  return ()
;;

let%expect_test "client with no host targets the default host" =
  (* HOST is optional and defaults to Chat.Config.Default.host; with no server
     listening there, the connect fails and names the default host. *)
  let%bind { Process.Output.stderr; exit_status = _exit_status; stdout = _stdout } =
    run [ "client" ]
  in
  printf
    "mentions_default_host:%b\n"
    (String.is_substring stderr ~substring:Chat.Config.Default.host);
  [%expect {| mentions_default_host:true |}];
  return ()
;;

let%expect_test "an unknown subcommand is an error" =
  let%bind { Process.Output.exit_status; stdout = _stdout; stderr = _stderr } =
    run [ "frobnicate" ]
  in
  printf "nonzero_exit:%b\n" (Result.is_error exit_status);
  [%expect {| nonzero_exit:true |}];
  return ()
;;
