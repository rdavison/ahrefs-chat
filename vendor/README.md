# Vendored dependencies

## ocaml-lsp

A clone of [`oxcaml/ocaml-lsp`](https://github.com/oxcaml/ocaml-lsp) at commit
`c415e03fae4b5823e84bbee21f8adf759e6f04dd` — the exact source of the
`ocaml-lsp-server.1.19.0+ox` opam package.

**Why it's vendored:** the upstream `+ox` package does not compile on the
`5.2.0+ox` switch. The OxCaml `stdune` is missing `String.is_prefix`,
`String.is_suffix`, `String.is_prefixed`, and `String.is_suffixed`, which the
LSP sources expect, so the build fails with:

```
ocaml-lsp-server/src/diagnostic_util.ml:4
Error: Unbound value "String.is_prefix"
```

**The fix** (the only change vs. upstream) is in
`ocaml-lsp/ocaml-lsp-server/src/import.ml`: the `String` module already re-exports
a handful of `Base.String` helpers, so we add `is_prefix`/`is_suffix` there and
define the `~by` variants on top of them.

**Install** (puts `ocamllsp` in the switch):

```sh
opam pin add -y --kind=path ocaml-lsp-server.1.19.0+ox vendor/ocaml-lsp
```

`lsp.1.19.0+ox` and `jsonrpc.1.19.0+ox` (the other packages in this monorepo) build
fine from the opam repository, so only `ocaml-lsp-server` is pinned here.

This directory is excluded from the main project build via the root `dune`
(`(dirs :standard \ vendor)`).
