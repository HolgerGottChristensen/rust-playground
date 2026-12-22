#!/usr/bin/env bash
# Build both images from the ready-made files in prebuilt/. No Rust is compiled.
#   ./build-prebuilt.sh          for this machine
#   ./build-prebuilt.sh amd64    for x86-64 (or arm64), on any machine
#
# Images for another architecture get it as their tag, so they never replace this machine's own.
set -euo pipefail
cd "$(dirname "$0")"

native=$(docker version --format '{{.Server.Arch}}')
arch=${1:-$native}
if [ ! -d "prebuilt/$arch" ]; then
    echo "There are no prebuilt files for '$arch'. Available: $(cd prebuilt && echo *64)" >&2
    exit 1
fi
tag=latest
[ "$arch" = "$native" ] || tag=$arch

for target in compiler ui; do
    DOCKER_BUILDKIT=1 docker build -f Dockerfile.prebuilt --platform "linux/$arch" \
        --build-arg "COMPILER_IMAGE=hkt-playground-compiler:$tag" \
        --target "$target" -t "hkt-playground-$target:$tag" .
done

if [ "$tag" != latest ]; then
    echo
    echo "Built hkt-playground-ui:$tag and hkt-playground-compiler:$tag."
    echo "Try them here, emulated:  HKT_TAG=$tag docker compose up -d"
fi
