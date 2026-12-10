#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"

cc=${WINDOWS_CC:-x86_64-w64-mingw32-gcc}
objdump=${WINDOWS_OBJDUMP:-x86_64-w64-mingw32-objdump}
uname -sm
"$cc" --version | sed -n '1p'
"$objdump" --version | sed -n '1p'
"$cc" -std=c11 -O1 -Wall -Wextra -Werror -municode "$fixture/main.c" -o fixture.exe
"$objdump" -p fixture.exe > imports.txt
for symbol in CreateProcessW OpenProcess DuplicateHandle GetProcessId SetPriorityClass WaitForSingleObject; do
    rg -w "$symbol" imports.txt
done

status=0
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    WINEDEBUG=-all "$BOOK_WINE" ./fixture.exe > output.txt 2> wine.txt || status=$?
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) ./fixture.exe > output.txt || status=$? ;;
        *) printf 'PE imports checked offline; fixture was not executed.\n'; exit 0 ;;
    esac
fi
tr -d '\r' < output.txt > trace.txt
cat trace.txt
if test "$status" != 0; then
    if test -f wine.txt; then tail -30 wine.txt >&2; fi
    exit "$status"
fi
rg -q '^duplicate_narrow .*same_child=1 wait=258 set_priority=0 error=5$' trace.txt
rg -q '^duplicate_same .*same_child=1 wait=258 set_priority=1 error=0$' trace.txt
rg -q '^existing_wide .*same_child=1 wait=258 set_priority=1 error=0$' trace.txt
rg -qx 'child_exit=23 handles_closed=1' trace.txt
