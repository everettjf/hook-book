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
for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
    printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
done

sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target=arm64-apple-ios17.0-simulator
printf 'target=%s\n' "$target"
xcrun swiftc --version 2>&1
for optimization in -Onone -O; do
    printf '\noptimization=%s\n' "$optimization"
    for variant in baseline replacement; do
        set --
        if test "$variant" = replacement; then
            set -- -D BOOK_REPLACE
        fi
        xcrun --sdk iphonesimulator swiftc -module-name BookSwiftDispatch -target "$target" \
            -sdk "$sdk" "$optimization" "$@" "$fixture/main.swift" -o "$variant"
    done
    xcrun --sdk iphonesimulator swiftc -module-name BookSwiftDispatch -target "$target" \
        -sdk "$sdk" "$optimization" -D BOOK_REPLACE -emit-sil "$fixture/main.swift" -o replacement.sil
    xcrun vtool -show-build replacement
    xcrun otool -tV replacement > replacement.native
    xcrun nm -an replacement > replacement.symbols
    python3 "$fixture/check.py" "$optimization"
    printf 'baseline: '
    xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/baseline" 3
    printf 'replacement: '
    xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/replacement" 3
    printf 'restored: '
    xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/baseline" 3
done
