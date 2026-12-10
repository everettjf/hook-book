#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${ANDROID_SERIAL:?Select an owned API 35 emulator already using root adbd}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
remote=''
adb=$ANDROID_HOME/platform-tools/adb
cleanup() {
    if test -n "$remote"; then
        "$adb" shell "rm -f '$remote/fixture' '$remote/twin'; rmdir '$remote'" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test "$("$adb" shell id -u)" = 0
test "$("$adb" shell getprop ro.build.type)" = userdebug
"$adb" shell 'uname -sr; getprop ro.build.fingerprint; id -Z; getenforce'
"$adb" shell 'zcat /proc/config.gz | grep -E "^CONFIG_UPROBES=|^CONFIG_UPROBE_EVENTS="'
"$ANDROID_HOME/emulator/emulator" -version | sed -n '1p'

ndk=$ANDROID_HOME/ndk/29.0.14206865
clang=$(find "$ndk/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
bin=$(dirname "$clang")
"$clang" --version | sed -n '1p'
"$clang" -O1 -Wall -Wextra -Werror -fPIE -pie -Wl,--image-base=0x100000 \
    "$fixture/main.c" -o "$scratch/fixture"
"$bin/llvm-readelf" -W -h -l -s "$scratch/fixture" > "$scratch/elf.txt"
offset=$(python3 "$fixture/file-offset.py" "$scratch/elf.txt" 2> "$scratch/offset.txt")
cat "$scratch/offset.txt"
"$bin/llvm-objdump" -d --disassemble-symbols=book_target "$scratch/fixture" | sed "s|$scratch/||g"

test_directory=$("$adb" shell 'mktemp -d /data/local/tmp/hookbook-uprobe.XXXXXXXX')
case "$test_directory" in
    /data/local/tmp/hookbook-uprobe.*) remote=$test_directory ;;
    *) exit 2 ;;
esac
suffix=${remote##*.}
printf '%s\n' "$suffix" | rg -qx '[[:alnum:]]{8}'
group=hookbook_$suffix
"$adb" push "$scratch/fixture" "$remote/fixture" >/dev/null 2>&1
"$adb" push "$scratch/fixture" "$remote/twin" >/dev/null 2>&1
"$adb" shell sh -s "$remote" "$offset" "$group" < "$fixture/device.sh"
"$adb" shell "rm '$remote/fixture' '$remote/twin'; rmdir '$remote'; test ! -e '$remote'"
remote=''
printf 'fixture_files_removed=1\n'
