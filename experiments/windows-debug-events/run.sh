#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
cc=${WINDOWS_CC:-x86_64-w64-mingw32-gcc}
objdump=${WINDOWS_OBJDUMP:-x86_64-w64-mingw32-objdump}
uname -sm
"$cc" --version | head -1
"$objdump" --version | head -1
"$cc" -std=c11 -O1 -Wall -Wextra -Werror -municode "$fixture/main.c" -o fixture.exe
"$objdump" -p fixture.exe > imports.txt
for symbol in CreateProcessW AddVectoredExceptionHandler WaitForDebugEvent ContinueDebugEvent RaiseException; do
    grep -w "$symbol" imports.txt
done
status=0
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    "$BOOK_WINE" ./fixture.exe > output.txt || status=$?
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) ./fixture.exe > output.txt || status=$? ;;
        *) printf 'Static debug and exception API imports verified. PE was not executed.\n'; exit 0 ;;
    esac
fi
tr -d '\r' < output.txt > trace.txt
cat trace.txt
test "$status" = 0
test "$(grep -cx 'child mode=plain returned=2 callback_counts=1,2 removed=1' trace.txt)" = 2
grep -qx 'debug marker=1 first_chance=1 initial_thread=1 disposition=DBG_CONTINUE' trace.txt
grep -qx 'debug marker=2 first_chance=1 initial_thread=1 disposition=DBG_EXCEPTION_NOT_HANDLED' trace.txt
grep -qx 'child mode=debug returned=2 callback_counts=0,1 removed=1' trace.txt
grep -qx 'debug handled=1 passed=1 last_chance=0 exit_event=0' trace.txt
grep -qx 'parent mode=debug process_signaled=1 child_exit=0' trace.txt
