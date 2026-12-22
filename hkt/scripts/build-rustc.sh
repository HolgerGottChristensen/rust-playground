#!/usr/bin/env bash
# Build the stage 1 HKT compiler and std for this machine, then assemble a minimal toolchain.
#   build-rustc.sh <compiler source (writable copy)> <output directory>
# Needs: llvm-15-dev, a C++ compiler, cmake, ninja, python3, curl, xz.
set -euo pipefail

src=$(realpath "$1")
mkdir -p "$2"
out=$(realpath "$2")
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
triple="$(uname -m)-unknown-linux-gnu"

"$here/scripts/prepare-source.sh" "$src"
sed "s/@TRIPLE@/$triple/" "$here/config.toml" > "$src/config.toml"

# LLVM 15's headers rely on <cstdint> being included indirectly, which newer GCCs stopped doing.
export CXXFLAGS="${CXXFLAGS:-} -include cstdint"

cd "$src"
# rustdoc is left out: the fork has not updated it for higher-kinded types.
python3 x.py build --stage 1 library

sysroot="$src/build/$triple/stage1"
"$here/scripts/assemble-toolchain.sh" "$sysroot" "$sysroot/lib/rustlib/$triple/lib" "$triple" "$out"
