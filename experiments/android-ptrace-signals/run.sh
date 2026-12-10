#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME to the SDK containing NDK 29.0.14206865}"
: "${ANDROID_SERIAL:?Select a dedicated API 35 ARM64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
adb=$ANDROID_HOME/platform-tools/adb
guest=
cleanup() {
    if test -n "$guest"; then
        "$adb" shell rm -f "$guest/fixture" >/dev/null 2>&1 || :
        "$adb" shell rmdir "$guest" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
ndk=$ANDROID_HOME/ndk/29.0.14206865
clang=$(find "$ndk/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
"$adb" shell getprop ro.build.fingerprint
"$adb" shell uname -srm
"$adb" shell getenforce
"$adb" shell id -Z
printf 'uid=%s\n' "$("$adb" shell id -u)"
"$ANDROID_HOME/emulator/emulator" -version 2>/dev/null | head -1
printf 'NDK=29.0.14206865 target=aarch64-linux-android28\n'
"$clang" --version
"$clang" -std=c11 -O1 -Wall -Wextra -Werror "$fixture/main.c" -o "$scratch/fixture"

directory=$("$adb" shell mktemp -d /data/local/tmp/hookbook-ptrace.XXXXXX)
case "$directory" in /data/local/tmp/hookbook-ptrace.??????) guest=$directory ;; *) exit 2 ;; esac
"$adb" push "$scratch/fixture" "$guest/fixture" >/dev/null
"$adb" shell chmod 700 "$guest/fixture"
status=0
"$adb" shell "$guest/fixture" --report-context > "$scratch/trace" || status=$?
cat "$scratch/trace"
test "$status" = 0
test "$(grep -cx 'tracee mode=plain tracer_before=none tracer_after=none signal_counts=1,2,3' "$scratch/trace")" = 2
grep -qx 'tracee mode=traced tracer_before=parent tracer_after=none signal_counts=0,1,2' "$scratch/trace"
grep -qx 'Verified baseline, trace stops, detach and fresh baseline' "$scratch/trace"
"$adb" shell rm -f "$guest/fixture"
"$adb" shell rmdir "$guest"
guest=
printf 'Temporary guest directory removed\n'
