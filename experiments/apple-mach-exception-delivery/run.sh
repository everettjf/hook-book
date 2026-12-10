#!/bin/sh
set -eu
test "$(uname -s)-$(uname -m)" = Darwin-arm64
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
printf 'architecture=%s\n' "$(uname -m)"
xcodebuild -version
printf 'macOS SDK (MIG definition)=%s\n' "$(xcrun --sdk macosx --show-sdk-version)"
sdk=$(xcrun --sdk macosx --show-sdk-path)
xcrun --sdk macosx mig -isysroot "$sdk" -I"$sdk/usr/include" -sheader server.h \
    -server server.c -header /dev/null -user /dev/null "$sdk/usr/include/mach/mach_exc.defs"

if test -n "${BOOK_SIMULATOR_ID:-}"; then
    platform=iphonesimulator
    mach_platform=IOSSIMULATOR
    target=arm64-apple-ios17.0-simulator
    for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
        printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
    done
else
    platform=macosx
    mach_platform=MACOS
    target=arm64-apple-macos14.0
fi
printf 'target=%s SDK=%s optimization=-O0\n' "$target" "$(xcrun --sdk "$platform" --show-sdk-version)"
xcrun --sdk "$platform" clang --version
sdk=$(xcrun --sdk "$platform" --show-sdk-path)
xcrun --sdk "$platform" clang -target "$target" -isysroot "$sdk" -O0 -I. \
    -Wall -Wextra -Werror -c "$fixture/main.c" -o main.o
xcrun --sdk "$platform" clang -target "$target" -isysroot "$sdk" -O0 \
    main.o server.c "$fixture/trap.s" -o fixture
xcrun vtool -show-build fixture > build.txt
cat build.txt
grep -Eq "^[[:space:]]+platform $mach_platform$" build.txt
if test "$platform" = iphonesimulator; then
    xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/fixture" > observed.txt
else
    ./fixture > observed.txt
fi
cat observed.txt
grep -qx 'baseline=7 breakpoint_ports=0 received=0' observed.txt
grep -qx 'installed=1 control=13 received=0' observed.txt
grep -Eq '^received=EXC_BREAKPOINT flavor=ARM_THREAD_STATE64 expected_pc=1 code0=[0-9]+$' observed.txt
grep -qx 'resumed=7 received=1' observed.txt
grep -qx 'restored=7 breakpoint_ports=0 received=1' observed.txt
