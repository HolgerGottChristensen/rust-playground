#!/usr/bin/env bash
# Collect only what is needed to compile and link programs.
#   assemble-toolchain.sh <sysroot> <std library directory> <triple> <output directory> [strip command]
set -euo pipefail
sysroot=$1 std=$2 triple=$3 out=$4 strip=${5:-strip}

mkdir -p "$out/bin" "$out/lib/rustlib/$triple"
cp "$sysroot/bin/rustc" "$out/bin/"
# Not all of lib/: a cross build also leaves macros there that are only used to compile rustc.
cp -P "$sysroot"/lib/lib{rustc_driver,std,test}-*.so "$out/lib/"
cp -rL "$std" "$out/lib/rustlib/$triple/lib"
"$strip" --strip-unneeded "$out"/bin/* "$out"/lib/*.so
find "$out/lib/rustlib" -name '*.so' -exec "$strip" --strip-unneeded {} +

# The matching upstream cargo, from the day the fork's base commit was made.
cargo="cargo-nightly-$triple"
curl --retry 3 -sSfL "https://static.rust-lang.org/dist/2023-01-08/$cargo.tar.xz" |
    tar -xJ --no-same-owner -C "$out/bin" --strip-components=3 "$cargo/cargo/bin/cargo"

# Bootstrap leaves some libraries readable only by their owner; the playground runs unprivileged.
chmod -R a+rX "$out"
du -sh "$out"
