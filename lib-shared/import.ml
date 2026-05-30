(* Convention module: re-exports the common standard library so the rest of the
   library can [open! Import] instead of [open! Core]. Modules that also need
   Async [open! Async] separately.

   This module intentionally has no [.mli]: an interface would just have to
   restate the whole of Core's signature, which is exactly what it re-exports. *)
include Core
