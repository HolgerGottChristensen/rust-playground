# HKT Rust playground

The [Rust playground](https://github.com/rust-lang/rust-playground), running the experimental
compiler with higher-kinded types from
[HolgerGottChristensen/rustc](https://github.com/HolgerGottChristensen/rustc).

This is a fork. The `main` branch follows upstream, and the `hkt` branch adds our changes:

- changes to the playground itself, made directly in `ui/` and `compiler/base/orchestrator/`
- this `hkt/` folder, with everything needed to build and host it

`git diff main...hkt` shows all of it. Run the commands below from this folder.

## Run the published images

The workflow publishes images for x86-64 and ARM64 after its tests pass. Download
[compose.published.yaml](compose.published.yaml), then:

```sh
docker compose -f compose.published.yaml up -d
# open http://127.0.0.1:5001
```

Set `HKT_VERSION` to the first 12 characters of a commit hash to run that version.

## Build and run

Needs Docker with BuildKit, internet access, and several GB of free disk space.

```sh
./build.sh
docker compose up -d
# open http://127.0.0.1:5001
```

`build.sh` uses the **committed** state of a `rustc` checkout next to this repository. Set `RUSTC_REPO` to use another checkout.

It builds two images for the machine's own architecture:

| Image | Purpose |
|---|---|
| `hkt-playground-ui` | Web server. Runs all the time and starts the session containers. |
| `hkt-playground-compiler` | Compiler. One container per session, removed afterwards. |

### Without compiling

`prebuilt/` holds ready-made programs for both architectures (it is not in git):

```sh
./build-prebuilt.sh          # for this machine
./build-prebuilt.sh amd64    # for x86-64, on any machine
```

Images for another architecture are tagged with it, such as `hkt-playground-ui:amd64`, so they never
replace this machine's own. To try them here, emulated: `HKT_TAG=amd64 docker compose up -d`.

To move them to an x86-64 machine, along with `compose.yaml`:

```sh
docker save hkt-playground-ui:amd64 hkt-playground-compiler:amd64 | gzip > images-amd64.tar.gz
# there:
docker load -i images-amd64.tar.gz
HKT_TAG=amd64 docker compose up -d
```

`scripts/cross-build-x86.sh` made the x86-64 programs on ARM64, in about 8 minutes. Its header lists
what it needs.

## Test

```sh
./smoke-test.py                  # a running playground, including the sandbox
node tests/ui-test.mjs           # the web UI; needs Node 22+ and Chromium
```

To test the server without Docker, put `tests/fake-docker` on the `PATH` under the name `docker`, and
pass `--no-sandbox` to `smoke-test.py`. It runs user code directly on the machine, so never use it for
hosting.

## Limits

- Session containers have no network, 512 MB of memory and at most 512 processes.
- A compilation is stopped after 30 seconds (`HKT_COMPILE_TIMEOUT` in the compiler image).
- At most 8 sessions run at once (`PLAYGROUND_COORDINATORS_LIMIT` in `compose.yaml`).
- Only `std` is available, and Rust 2021 is the newest edition.
- Documentation tests are skipped: `rustdoc` in the fork does not compile.
- The Share button needs `PLAYGROUND_GITHUB_TOKEN`.

## Security

The web server can access the Docker socket, which is equivalent to root on the host. It therefore
listens on `127.0.0.1` only. For public use, run it on a dedicated VM behind a TLS reverse proxy.

## Files

| Path | Purpose |
|---|---|
| `Dockerfile`, `build.sh`, `compose.yaml` | Build and run |
| `scripts/build-rustc.sh`, `config.toml` | Build the compiler with Debian's LLVM 15 |
| `scripts/rustc-wrapper.sh` | Explains compiler crashes and stops endless compilations |
| `scripts/cross-build-x86.sh` | Builds everything for x86-64 on ARM64 |
| `patches/` | For the compiler: turns off x86-64-only size checks that the fork does not pass |
| `project/` | The Cargo project that user code is placed in |
| `examples/` | Programs used by the tests |
