#!/usr/bin/env bash
# On an ARM64 Debian 12 system, cross-compile everything for x86-64.
#   cross-build-x86.sh <compiler source> <patched playground source> <output directory>
# Needs the packages for build-rustc.sh plus g++-x86-64-linux-gnu, the amd64 package lists
# (dpkg --add-architecture amd64 && apt-get update), and current Rust with the x86-64 target.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
src=$(realpath "$1") playground=$(realpath "$2")
mkdir -p "$3"
out=$(realpath "$3")
build=aarch64-unknown-linux-gnu
target=x86_64-unknown-linux-gnu
gcc=x86_64-linux-gnu

"$here/scripts/prepare-source.sh" "$src"

# x86-64 LLVM and the libraries it needs, unpacked next to the system's own ones.
x86="$out/.x86-libs"
if [ ! -e "$x86/done" ]; then
    mkdir -p "$x86/debs"
    (
        cd "$x86/debs"
        apt-get download $(printf '%s:amd64 ' llvm-15-dev libllvm15 libffi8 libedit2 libz3-4 zlib1g \
            libtinfo6 libxml2 libbsd0 libmd0 liblzma5 libicu72 libstdc++6 libgcc-s1)
        for deb in *.deb; do dpkg -x "$deb" "$x86"; done
    )
    touch "$x86/done"
fi
# The x86-64 llvm-config cannot run here. The native one gives the same answers, except for paths.
cat > "$x86/llvm-config" <<EOF
#!/bin/sh
/usr/lib/llvm-15/bin/llvm-config "\$@" | sed 's#/usr/lib/llvm-15#$x86/usr/lib/llvm-15#g'
EOF
# Lets the linker find the libraries that LLVM itself depends on.
cat > "$x86/linker" <<EOF
#!/bin/sh
exec $gcc-gcc "\$@" -Wl,-rpath-link,$x86/usr/lib/$gcc:$x86/lib/$gcc
EOF
chmod +x "$x86/llvm-config" "$x86/linker"

{
    sed "s/@TRIPLE@/$build/" "$here/config.toml"
    cat <<EOF

[target.$target]
cc = "$gcc-gcc"
cxx = "$gcc-g++"
ar = "$gcc-ar"
ranlib = "$gcc-ranlib"
linker = "$x86/linker"
llvm-config = "$x86/llvm-config"
EOF
} > "$src/config.toml"

(
    export CXXFLAGS="${CXXFLAGS:-} -include cstdint"
    cd "$src"
    # The x86-64 compiler. Stage 0 means that official Rust compiles it, as in build-rustc.sh.
    python3 x.py build --stage 0 --host "$target" --target "$target" compiler/rustc
    # std for x86-64, compiled by the native build of the same compiler.
    python3 x.py build --stage 1 --host "$build" --target "$target" library
)

rm -rf "$out/toolchain"
"$here/scripts/assemble-toolchain.sh" "$src/build/$target/stage1" \
    "$src/build/$build/stage1/lib/rustlib/$target/lib" "$target" "$out/toolchain" "$gcc-strip"

export CARGO_TARGET_X86_64_UNKNOWN_LINUX_GNU_LINKER=$gcc-gcc
export CC_x86_64_unknown_linux_gnu=$gcc-gcc AR_x86_64_unknown_linux_gnu=$gcc-ar
for project in "compiler/base/orchestrator worker" "ui ui"; do
    set -- $project
    (cd "$playground/$1" && cargo build --release --locked --bin "$2" --target "$target" --target-dir "$out/.cargo")
    "$gcc-strip" -o "$out/$2" "$out/.cargo/$target/release/$2"
done
