# One-on-one chat — built on OxCaml on a recent Debian.
#
# Note: this image compiles the OxCaml compiler and the Jane Street dependency
# tree (bonsai, async, cohttp, ...) from source, so the first build takes a
# while. It is a single stage on purpose: the native binary links several system
# shared libraries (openssl, gmp, libev, ffi, zlib), and keeping the build image as
# the runtime image guarantees they are all present.
FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

# System build + runtime dependencies.
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
       autoconf \
       bubblewrap \
       build-essential \
       ca-certificates \
       curl \
       git \
       libev-dev \
       libffi-dev \
       libgmp-dev \
       libssl-dev \
       m4 \
       opam \
       pkg-config \
       rsync \
       unzip \
       zlib1g-dev \
  && rm -rf /var/lib/apt/lists/*

# Initialize opam (no sandbox: we are already inside a container) and create the
# OxCaml switch. The OxCaml opam repository is a moving git target — pin it to a
# specific commit so the build is reproducible. Without the pin, a later build
# resolves newer bleeding-edge package versions that have drifted from the APIs this
# code was written against (e.g. bonsai_term_components changing under us).
RUN opam init --bare --disable-sandboxing -y \
  && opam switch create 5.2.0+ox \
       --repos ox=git+https://github.com/oxcaml/opam-repository.git#dde24fbc07390ada8c41508871d4741e06069241,default -y

WORKDIR /app

# Sources (see .dockerignore for what is excluded).
COPY dune-project ./
COPY lib-chat lib-chat
COPY lib-client lib-client
COPY lib-server lib-server
COPY exe exe

# Install dependencies, build a release binary, and stage it. (The vendored
# ocaml-lsp under vendor/ is editor tooling for local development only — it is
# excluded via .dockerignore and never copied in, so it has no part in this build.)
RUN opam install -y \
       async \
       async_rpc_kernel \
       async_rpc_websocket \
       async_websocket \
       bonsai \
       bonsai_term \
       bonsai_term_components \
       cohttp_async_websocket \
       core \
       core_unix \
       dune \
       ppx_expect \
       ppx_jane \
       uri \
  && opam exec -- dune build --profile release exe/main.exe \
  && cp _build/default/exe/main.exe /usr/local/bin/ahrefs-chat

EXPOSE 8080

# Default to server mode on 8080. For client mode, override the command, e.g.:
#   docker run --rm -it <image> client <host> -port 8080
ENTRYPOINT ["/usr/local/bin/ahrefs-chat"]
CMD ["server", "-port", "8080"]
