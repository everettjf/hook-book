#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
# Resolve filesystem aliases before comparing loaded image names.
scratch=$(pwd -P)

sw_vers
xcodebuild -version
xcrun clang --version

build() {
    sdk=$1
    target=$2
    printf '\nsdk=%s version=%s target=%s optimization=-O1\n' \
        "$sdk" "$(xcrun --sdk "$sdk" --show-sdk-version)" "$target"
    xcrun --sdk "$sdk" clang -target "$target" -O1 -dynamiclib -Wall -Wextra -Werror \
        "$fixture/provider.c" -Wl,-install_name,@rpath/libBookCache.dylib -o libBookCache.dylib
    xcrun --sdk "$sdk" clang -target "$target" -O1 -Wall -Wextra -Werror \
        "$fixture/main.c" -Wl,-fixup_chains -framework CoreFoundation -o inspect-cache
    xcrun vtool -show-build inspect-cache
    xcrun dyld_info -imports -fixups inspect-cache > fixups.txt
    grep -E '(_getpid|_CFGetTypeID)[[:space:]]|/(_getpid|_CFGetTypeID)$' fixups.txt
    xcrun otool -l inspect-cache > commands.txt
    grep -A 3 'LC_DYLD_CHAINED_FIXUPS' commands.txt
}

build macosx arm64-apple-macos12
./inspect-cache "$scratch/libBookCache.dylib"

if test -n "${BOOK_SIMULATOR_ID:-}"; then
    for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
        printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
    done
    build iphonesimulator arm64-apple-ios17.0-simulator
    xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/inspect-cache" "$scratch/libBookCache.dylib"
fi
