#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun --sdk iphonesimulator clang --version
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target=arm64-apple-ios17.0-simulator
printf '\ntarget=%s -O1\n' "$target"
if test -n "${BOOK_SIMULATOR_ID:-}"; then
    for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
        printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
    done
fi
xcrun --sdk iphonesimulator clang -target "$target" -isysroot "$sdk" -O1 \
    -dynamiclib "$fixture/provider.c" -Wl,-install_name,@rpath/libBookProvider.dylib \
    -o libBookProvider.dylib

for mode in -fixup_chains -no_fixup_chains; do
    printf '\nlinker=%s\n' "$mode"
    xcrun --sdk iphonesimulator clang -target "$target" -isysroot "$sdk" -O1 \
        "$fixture/caller.c" -L. -lBookProvider -Wl,-rpath,@loader_path \
        "-Wl,$mode" -o caller
    xcrun vtool -show-build caller
    xcrun dyld_info -imports -fixups caller > fixups.txt
    cat fixups.txt
    rg -q 'BookProvider.*_book_provider_score|_book_provider_score.*BookProvider' fixups.txt
    xcrun otool -l caller > commands.txt
    rg -A 3 'LC_DYLD_CHAINED_FIXUPS|LC_DYLD_INFO_ONLY' commands.txt
    case "$mode" in
        -fixup_chains) rg -q 'LC_DYLD_CHAINED_FIXUPS' commands.txt ;;
        -no_fixup_chains) rg -q 'LC_DYLD_INFO_ONLY' commands.txt ;;
    esac
    xcrun otool -Iv caller
    xcrun otool -tvV caller > instructions.txt
    cat instructions.txt
    rg -q 'bl[[:space:]].*_book_provider_score' instructions.txt
    rg -q 'bl[[:space:]].*_local_score' instructions.txt
    if test -n "${BOOK_SIMULATOR_ID:-}"; then
        xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/caller" > baseline.txt
        cat baseline.txt
        rg -qx 'unmodified imported=6 local=13' baseline.txt
    fi
done

if test -n "${BOOK_SIMULATOR_ID:-}"; then
    printf '\nLive binding inspection and classic rebinding\n'
    sh "$fixture/run-rebind.sh"
fi
