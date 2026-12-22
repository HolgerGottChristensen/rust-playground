#!/usr/bin/env bash
# Make an exported copy of the compiler source ready to build.
#   prepare-source.sh <compiler source (writable copy)>
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# git archive leaves submodules empty; fetch the ones needed, at their pinned commits.
fetch() { # path repo commit
    [ -z "$(ls -A "$1" 2>/dev/null)" ] || return 0
    mkdir -p "$1"
    curl --retry 3 -sSfL "https://github.com/rust-lang/$2/archive/$3.tar.gz" | tar -xz --strip-components=1 -C "$1"
}
cd "$1"
fetch library/backtrace        backtrace-rs   07872f28cd8a65c3c7428811548dc85f1f2fb05b
fetch library/stdarch          stdarch        790411f93c4b5eada3c23abb4c9a063fb0b24d99
fetch src/tools/cargo          cargo          8c460b2237a6359a7e3335890db8da049bdd62fc
fetch src/tools/rust-installer rust-installer 5b2eee7eed72b4894909c5eecbf014ea0b5ad995

for patch in "$here"/patches/*.patch; do
    done="$(basename "$patch").applied"
    [ -e "$done" ] || { git apply -p1 "$patch" && touch "$done"; }
done
