#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
uname -m
xcrun --sdk macosx --show-sdk-version
xcrun clang --version
for flag in -O0 -O2; do
    printf '%s\n' "$flag"
    xcrun clang "$flag" -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$fixture/main.m" -o owned-fixture
    ./owned-fixture
done
