# syntax=docker/dockerfile:1
#
# Two images: `--target compiler` (one container per session) and `--target ui` (the web server).
# Use build.sh, which supplies the `rustc-src` build context. The main context is the repository root.

# ---- The HKT compiler ----------------------------------------------------------------------------

FROM debian:bookworm-slim AS rustc-build
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates cmake curl g++ git libssl-dev llvm-15-dev make ninja-build pkg-config \
        python3 python3-distutils xz-utils zlib1g-dev \
    && rm -rf /var/lib/apt/lists/*
COPY --from=rustc-src . /src
COPY hkt/config.toml /build/
COPY hkt/patches /build/patches
COPY hkt/scripts/build-rustc.sh hkt/scripts/prepare-source.sh hkt/scripts/assemble-toolchain.sh /build/scripts/
RUN /build/scripts/build-rustc.sh /src /toolchain && rm -rf /src/build

# ---- The playground ------------------------------------------------------------------------------

FROM rust:1.99.1-bookworm AS backend-build
COPY compiler/base /playground-src/compiler/base
COPY ui /playground-src/ui
RUN cd /playground-src/ui && cargo build --release --locked && strip target/release/ui
RUN cd /playground-src/compiler/base/orchestrator && cargo build --release --locked --bin worker \
    && strip target/release/worker

# The output is the same for every architecture, so always build it natively.
FROM --platform=$BUILDPLATFORM node:24-bookworm-slim AS frontend-build
COPY ui/frontend /frontend
WORKDIR /frontend
RUN npm install -g pnpm@12 && pnpm install --frozen-lockfile && pnpm run build:production

# ---- Final image: compiler -----------------------------------------------------------------------

FROM debian:bookworm-slim AS compiler
RUN apt-get update && apt-get install -y --no-install-recommends gcc libc6-dev libllvm15 \
    && rm -rf /var/lib/apt/lists/* /usr/share/doc /usr/share/man /usr/share/locale \
    && useradd --create-home --home-dir /playground playground
COPY --from=rustc-build /toolchain /usr/local
COPY --from=backend-build /playground-src/compiler/base/orchestrator/target/release/worker /usr/local/bin/
COPY hkt/scripts/rustc-wrapper.sh /usr/local/bin/rustc-wrapper
COPY --chown=playground hkt/project /playground
COPY hkt/examples/functor.rs /tmp/functor.rs
ENV RUSTC_WRAPPER=/usr/local/bin/rustc-wrapper
USER playground
WORKDIR /playground
# Prove that the finished image can compile and run HKT code, and create Cargo.lock.
RUN mkdir src && cp /tmp/functor.rs src/main.rs && cargo run && cargo clean && rm src/main.rs
CMD ["worker", "/playground"]

# ---- Final image: web server ---------------------------------------------------------------------

FROM docker:29-cli AS docker-cli

FROM debian:bookworm-slim AS ui
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*
COPY --from=docker-cli /usr/local/bin/docker /usr/local/bin/docker
COPY --from=backend-build /playground-src/ui/target/release/ui /app/ui
COPY --from=frontend-build /frontend/build /app/build
ENV PLAYGROUND_UI_ROOT=/app/build \
    PLAYGROUND_UI_ADDRESS=0.0.0.0 \
    PLAYGROUND_UI_PORT=5000 \
    PLAYGROUND_COORDINATORS_LIMIT=8
WORKDIR /app
EXPOSE 5000
CMD ["/app/ui"]
