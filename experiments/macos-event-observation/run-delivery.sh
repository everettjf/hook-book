#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
uname -sm
sw_vers
xcodebuild -version
printf 'macOS SDK=%s\n' "$(xcrun --sdk macosx --show-sdk-version)"
xcrun --sdk macosx clang --version
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
    -framework AppKit -framework CoreGraphics "$fixture/delivery.m" -o "$scratch/delivery"
status=0
"$scratch/delivery" > "$scratch/trace" || status=$?
cat "$scratch/trace"
test "$status" = 0
grep -qx 'phase=local_baseline route=appkit-queue tap=0 app=1 monitor=0' "$scratch/trace"
grep -qx 'phase=local_enabled route=appkit-queue tap=0 app=1 monitor=1' "$scratch/trace"
grep -qx 'phase=local_restored route=appkit-queue tap=0 app=1 monitor=0' "$scratch/trace"
