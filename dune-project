(lang dune 3.17)

(generate_opam_files true)

(package
 (name ahrefs-chat)
 (synopsis "A simple one-on-one chat over websockets")
 (depends
  dune
  core
  core_unix
  async
  async_rpc_kernel
  async_rpc_websocket
  async_websocket
  cohttp_async_websocket
  bonsai
  bonsai_term
  bonsai_term_components
  uri
  ppx_jane
  (ppx_expect :with-test)
  (bonsai_test :with-test)
  (bonsai_term_test :with-test)))
