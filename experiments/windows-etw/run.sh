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
"$cc" -std=c11 -O1 -Wall -Wextra -Werror "$fixture/main.c" -ladvapi32 -o fixture.exe
"$objdump" -p fixture.exe > imports.txt
for symbol in EventRegister EventEnabled EventWrite StartTraceW EnableTraceEx2 ControlTraceW OpenTraceW ProcessTrace; do
    grep -w "$symbol" imports.txt
done
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    status=0
    if test "${BOOK_WINE_ETW_DIAGNOSTIC:-0}" = 1; then
        WINEDEBUG=-all,fixme+eventlog,warn+ntdll,fixme+ntdll "$BOOK_WINE" ./fixture.exe --diagnostic \
            > trace.txt 2> diagnostics.txt || status=$?
        tr -d '\r' < trace.txt
        for api in EtwEventRegister StartTraceW EnableTraceEx2 EtwEventEnabled EtwEventWrite ControlTraceW OpenTraceW; do
            lines=$(rg -c "(warn|fixme):(ntdll|eventlog):$api\b.*stub" diagnostics.txt || :)
            printf 'wine_stub %s messages=%s\n' "$api" "${lines:-0}"
        done
    else
        "$BOOK_WINE" ./fixture.exe || status=$?
    fi
    printf 'fixture_exit=%s\n' "$status"
    exit "$status"
fi
case "$(uname -s)" in
    CYGWIN*|MINGW*|MSYS*) printf 'Execution environment: Windows shell\n'; ./fixture.exe ;;
    *) printf 'Static ETW import check completed; PE was not executed.\n' ;;
esac
