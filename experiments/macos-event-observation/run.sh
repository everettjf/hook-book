#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
uname -sm
sw_vers
xcrun --sdk macosx --show-sdk-version
xcrun clang -std=c11 -Wall -Wextra -Werror -framework CoreGraphics \
    "$fixture/main.c" -o "$scratch/inventory"
"$scratch/inventory"

# List probe descriptions without enabling a probe or recording application activity.
status=0
/usr/sbin/dtrace -l >/dev/null 2>"$scratch/dtrace-error" || status=$?
printf 'DTrace list exit=%s\n' "$status"
cat "$scratch/dtrace-error"
