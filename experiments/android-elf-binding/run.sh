#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
bin=$(find "$ANDROID_HOME/ndk/29.0.14206865/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
bin=$(dirname "$bin")
clang=$bin/aarch64-linux-android28-clang
printf 'Target: aarch64-linux-android28; NDK 29.0.14206865\n'
"$clang" --version
"$clang" -O1 -fPIC -shared "$fixture/provider.c" -Wl,-soname,libBookElf.so -o libBookElf.so
"$clang" -O1 -fPIC -shared -DBOOK_PROVIDER_OFFSET=1 "$fixture/provider.c" \
    -Wl,-soname,libBookElf.so -o alternate.so
"$clang" -O1 -fPIE -pie "$fixture/main.c" -L. -lBookElf -Wl,-z,relro,-z,now \
    '-Wl,-rpath,$ORIGIN' -o caller
"$bin/llvm-readelf" -d -r caller > metadata.txt
"$bin/llvm-objdump" -d caller > instructions.txt
grep -E 'RUNPATH|NEEDED|BIND_NOW|JUMP_SLOT.*book_elf_score' metadata.txt | sed 's/[[:blank:]]*$//'
grep -E 'bl.*(book_elf_score@plt|local_control)' instructions.txt
grep -q 'JUMP_SLOT.*book_elf_score' metadata.txt
grep -q 'bl.*book_elf_score@plt' instructions.txt
grep -q 'bl.*local_control' instructions.txt
if test -z "${ANDROID_SERIAL:-}"; then
    exit 0
fi

adb=$ANDROID_HOME/platform-tools/adb
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
"$adb" shell getprop ro.build.fingerprint
guest=$("$adb" shell mktemp -d /data/local/tmp/hookbook-elf.XXXXXX)
case "$guest" in /data/local/tmp/hookbook-elf.??????) ;; *) exit 2 ;; esac
trap '"$adb" shell rm -f "$guest/caller" "$guest/libBookElf.so" >/dev/null; "$adb" shell rmdir "$guest"; rm -rf "$scratch"' EXIT
"$adb" push caller "$guest/caller" >/dev/null
"$adb" shell chmod 700 "$guest/caller"
run_case() {
    "$adb" push "$1" "$guest/libBookElf.so" >/dev/null
    output=$("$adb" shell "$guest/caller")
    printf '%s %s\n' "$2" "$output"
    test "$output" = "score=$3 control=13"
}
run_case libBookElf.so baseline 6
run_case alternate.so alternate 7
run_case libBookElf.so restored 6
