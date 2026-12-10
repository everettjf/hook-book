#!/bin/sh
set -eu
: "${BOOK_SIMULATOR_ID:?Set BOOK_SIMULATOR_ID to a booted iOS simulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
uname -m
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun --sdk iphonesimulator clang --version
for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
    printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
done
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target=arm64-apple-ios17.0-simulator
printf 'target=%s optimization=-O2\n' "$target"
xcrun --sdk iphonesimulator clang -target "$target" -isysroot "$sdk" -O2 \
    -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$fixture/main.m" -o fixture
xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/fixture"
