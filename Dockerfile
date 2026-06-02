# One-on-one chat — built on OxCaml on a recent Debian.
#
# Multi-stage: the `build` stage compiles the OxCaml compiler and the Jane Street
# dependency tree from source (a large, slow, one-time cost). The `runtime` stage is a
# slim image containing only the native binary and the handful of shared libraries it
# actually links — so the published image is ~a few hundred MB, not the multi-GB build
# environment.
FROM debian:bookworm-slim AS build

ENV DEBIAN_FRONTEND=noninteractive

# System build dependencies. autoconf is a depext of the OxCaml compiler; the -dev
# libraries are depexts of the OCaml packages (libffi for ctypes, etc.).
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

# Initialize opam (no sandbox: we are already inside a container) and create the OxCaml
# switch. The OxCaml opam repository is a moving git target — pin it to a specific commit
# so the build is reproducible (otherwise a later build resolves newer bleeding-edge
# package versions that have drifted from the APIs this code was written against).
RUN opam init --bare --disable-sandboxing -y \
  && opam switch create 5.2.0+ox \
       --repos ox=git+https://github.com/oxcaml/opam-repository.git#dde24fbc07390ada8c41508871d4741e06069241,default -y

WORKDIR /app

# Install dependencies first, so this layer is cached unless the dependency set changes.
# Deps are declared in dune-project (-> ahrefs-chat.opam); ahrefs-chat.opam.locked pins
# the exact transitive versions, and --locked installs precisely those (together with the
# pinned repo above, the dependency set is fully reproducible).
COPY dune-project ahrefs-chat.opam ahrefs-chat.opam.locked ./
RUN opam install . --deps-only --locked -y

# Then the sources, and build the release binary.
COPY lib-chat lib-chat
COPY lib-client lib-client
COPY lib-server lib-server
COPY exe exe
RUN opam exec -- dune build --profile release exe/main.exe

# --- runtime stage: a slim image with just the binary and the libraries it links ---
FROM debian:bookworm-slim AS runtime

ENV DEBIAN_FRONTEND=noninteractive

# The runtime shared libraries the native binary links (per `ldd`): openssl, ffi, gmp,
# zlib. (async uses epoll directly, so libev is not linked.)
RUN apt-get update \
  && apt-get install -y --no-install-recommends \
       libffi8 \
       libgmp10 \
       libssl3 \
       zlib1g \
  && rm -rf /var/lib/apt/lists/*

COPY --from=build /app/_build/default/exe/main.exe /usr/local/bin/ahrefs-chat

EXPOSE 8080

# Default to server mode on 8080. For client mode, override the command, e.g.:
#   docker run --rm -it <image> client <host> -port 8080
ENTRYPOINT ["/usr/local/bin/ahrefs-chat"]
CMD ["server", "-port", "8080"]
