#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${ANDROID_SERIAL:?Select an owned API 35 userdebug emulator with non-root adbd}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
adb=$ANDROID_HOME/platform-tools/adb
remote=''
restore_shell=false
cleanup() {
    if test -n "$remote"; then
        "$adb" shell "rm -f '$remote/counter'; rmdir '$remote'" >/dev/null 2>&1 || :
    fi
    if "$restore_shell"; then
        "$adb" unroot >&2 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test "$("$adb" shell getprop ro.build.type)" = userdebug
test "$("$adb" shell id -u)" = 2000
"$adb" shell 'uname -sr; getprop ro.build.fingerprint; id -Z; getenforce'
"$ANDROID_HOME/emulator/emulator" -version | sed -n '1p'

ndk=$ANDROID_HOME/ndk/29.0.14206865
clang=$(find "$ndk/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
"$clang" --version | sed -n '1p'
"$clang" -std=c11 -O2 -Wall -Wextra -Werror "$fixture/main.c" -o "$scratch/counter"

test_directory=$("$adb" shell 'mktemp -d /data/local/tmp/hookbook-bpf.XXXXXXXX')
case "$test_directory" in
    /data/local/tmp/hookbook-bpf.*) remote=$test_directory ;;
    *) exit 2 ;;
esac
"$adb" push "$scratch/counter" "$remote/counter" >/dev/null 2>&1
"$adb" shell "chmod 755 '$remote/counter'; '$remote/counter' --shell-control" > "$scratch/control.txt"
cat "$scratch/control.txt"
pid=$(sed -n 's/^nonroot uid=2000 pid=\([0-9]*\) map_create_error=[0-9]*$/\1/p' "$scratch/control.txt")
test -n "$pid"

restore_shell=true
"$adb" root >&2
"$adb" wait-for-device
test "$("$adb" shell id -u)" = 0
"$adb" shell 'id -Z; getenforce; zcat /proc/config.gz | grep -E "^CONFIG_BPF_SYSCALL=|^CONFIG_BPF_EVENTS="'
printf 'kernel.unprivileged_bpf_disabled=%s\n' "$("$adb" shell cat /proc/sys/kernel/unprivileged_bpf_disabled)"
if "$adb" shell dmesg 2>/dev/null | rg "avc:.*denied.*map_create.*pid=$pid\b.*tclass=bpf"; then
    printf 'shell_map_create_avc=matched\n'
else
    printf 'shell_map_create_avc=not_observed\n'
fi
"$adb" shell "'$remote/counter'"
"$adb" shell "rm '$remote/counter'; rmdir '$remote'; test ! -e '$remote'"
remote=''
"$adb" unroot >&2
"$adb" wait-for-device
test "$("$adb" shell id -u)" = 2000
restore_shell=false
printf 'fixture_file_removed=1 adb_shell_restored=1\n'
