#!/bin/sh
# Used by cargo as RUSTC_WRAPPER: explains compiler crashes and stops compilations that hang.
limit="${HKT_COMPILE_TIMEOUT:-30}"

# When the compiler crashes, it prints a long backtrace unless told otherwise.
export RUST_BACKTRACE="${RUST_BACKTRACE:-0}"

# On some errors this compiler also prints its own backtrace to stdout. Cargo only needs stdout
# when it asks rustc a question.
case " $* " in
    *" --print"* | *" -vV "* | *" --version "* | *" -V "*) ;;
    *) exec >/dev/null ;;
esac

timeout --foreground --kill-after=2 "$limit" "$@"
status=$?

# rustc exits with 1 for ordinary errors, 101 when it panics, and above 128 when killed by a signal.
if [ "$status" -eq 124 ]; then
    cat >&2 <<EOF

error: the experimental HKT compiler was stopped after $limit seconds.
  The compiler may not be able to finish checking this program. Try simplifying it.

EOF
elif [ "$status" -eq 101 ] || [ "$status" -gt 128 ]; then
    cat >&2 <<EOF

error: the experimental HKT compiler crashed.
  This is a limitation of the prototype compiler, not necessarily an error in your code.
  Please do not report it to the Rust project.

EOF
fi

exit "$status"
