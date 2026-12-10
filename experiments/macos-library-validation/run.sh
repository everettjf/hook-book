#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
scratch=$(pwd -P)
sw_vers
uname -m
xcodebuild -version
xcrun --sdk macosx --show-sdk-version
xcrun clang --version

xcrun clang -O1 -Wall -Wextra -Werror "$fixture/main.c" -o ordinary
cp ordinary hardened
xcrun clang -O1 -Wall -Wextra -Werror -dynamiclib "$fixture/provider.c" \
    -Wl,-install_name,@rpath/libBookAdmission.dylib -o libBookAdmission.dylib
codesign --force --sign - ordinary 2> signing.txt
codesign --force --sign - --options runtime hardened 2>> signing.txt
codesign --force --sign - libBookAdmission.dylib 2>> signing.txt

for subject in ordinary hardened libBookAdmission.dylib; do
    printf '\nsignature subject=%s\n' "$subject"
    codesign --verify --strict "$subject"
    codesign -dv --verbose=4 "$subject" > signature.txt 2>&1
    grep -E '^(CodeDirectory|Signature=|TeamIdentifier=)' signature.txt
    grep -q '^Signature=adhoc' signature.txt
    grep -q '^TeamIdentifier=not set' signature.txt
    case "$subject" in
        hardened) grep -Eq 'flags=.*[(,]runtime[,)]' signature.txt ;;
        *) if grep -Eq 'flags=.*[(,]runtime[,)]' signature.txt; then exit 1; fi ;;
    esac
done

xcrun otool -L ordinary hardened > dependencies.txt
if grep -Fq 'libBookAdmission.dylib' dependencies.txt; then
    printf 'Unexpected launch-time dependency on the fixture dylib\n' >&2
    exit 1
fi
for host in ordinary hardened ordinary; do
    printf '\nlaunch=%s\n' "$host"
    status=0
    "./$host" "$scratch/libBookAdmission.dylib" "$host" > runtime.txt || status=$?
    sed "s|$scratch|<fixture-dir>|g" runtime.txt
    test "$status" = 0
done
