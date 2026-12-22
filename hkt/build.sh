#!/usr/bin/env bash
# Build both images for this machine's architecture.
#   ./build.sh                     uses the compiler in a `rustc` folder next to this repository (committed files only)
#   RUSTC_REPO=/path ./build.sh    uses another checkout
set -euo pipefail
cd "$(dirname "$0")"

repo=${RUSTC_REPO:-../../rustc}
src=.build/rustc-src
rm -rf "$src"
mkdir -p "$src"
git -C "$repo" archive HEAD | tar -x -C "$src"

for target in compiler ui; do
    DOCKER_BUILDKIT=1 docker build -f Dockerfile --build-context "rustc-src=$src" \
        --target "$target" -t "hkt-playground-$target" ..
done

docker images --filter 'reference=hkt-playground-*'
