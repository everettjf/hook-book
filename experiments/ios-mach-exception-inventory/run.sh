#!/bin/sh
set -eu
: "${BOOK_SIMULATOR_ID:?Set BOOK_SIMULATOR_ID to a booted iOS simulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
pid=''
launcher=''
name="bookexc$$"
cleanup() {
    if test -n "$pid" && test "$(ps -p "$pid" -o comm=)" = "$scratch/$name"; then
        kill "$pid" 2>/dev/null || true
    fi
    if test -n "$launcher"; then
        kill "$launcher" 2>/dev/null || true
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
cd "$scratch"
sw_vers
uname -m
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun --sdk iphonesimulator clang --version
xcrun lldb --version
for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
    printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
done
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
target=arm64-apple-ios17.0-simulator
printf 'target=%s scope=own-task-and-thread mask=EXC_MASK_BREAKPOINT optimization=-O0\n' "$target"
xcrun --sdk iphonesimulator clang -target "$target" -isysroot "$sdk" -g -O0 \
    -Wall -Wextra -Werror "$fixture/main.c" -o "$name"
printf '\nBaseline\n'
xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/$name" > baseline.txt
cat baseline.txt
grep -qx 'first=7 second=9 control=13' baseline.txt

printf '\nDebugger run\n'
xcrun simctl spawn --wait-for-debugger "$BOOK_SIMULATOR_ID" "$scratch/$name" > child.txt 2>&1 &
launcher=$!
for attempt in 1 2 3 4 5; do
    pid=$(pgrep -fx "$scratch/$name" || true)
    if test -n "$pid"; then break; fi
    sleep 1
done
case "$pid" in
    ''|*[!0-9]*) cat child.txt >&2; exit 1 ;;
esac
status=0
xcrun lldb --no-lldbinit --batch \
    -o 'breakpoint set --name book_breakpoint_score' \
    -o "process attach --pid $pid" -o continue -o 'frame variable value' \
    -o 'breakpoint list 1' -o 'breakpoint disable 1' -o continue \
    -- "$scratch/$name" > debugger.txt 2>&1 || status=$?
tr -d '\r' < debugger.txt | expand -t 4 | sed \
    -e "s|$scratch|<fixture-dir>|g" -e "s|$fixture|<source-dir>|g" \
    -e "s|$name|book-fixture|g" -e "s|Process $pid|Process <pid>|g" \
    -e "s|--pid $pid|--pid <pid>|g" -e 's/[[:blank:]]*$//'
test "$status" = 0
grep -q 'stop reason = breakpoint 1.1' debugger.txt
grep -q '(int) value = 3' debugger.txt
grep -q 'hit count = 1' debugger.txt
grep -q 'exited with status = 0' debugger.txt
wait "$launcher"
launcher=''
pid=''
cat child.txt
grep -qx 'first=7 second=9 control=13' child.txt

printf '\nFresh baseline\n'
xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/$name" > recovery.txt
cat recovery.txt
cmp baseline.txt recovery.txt
