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
"$cc" -std=c11 -O1 -Wall -Wextra -Werror "$fixture/main.c" -o fixture.exe
"$objdump" -p fixture.exe > imports.txt
for symbol in AddVectoredExceptionHandler RemoveVectoredExceptionHandler RaiseException; do
    grep -w "$symbol" imports.txt
done
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    "$BOOK_WINE" ./fixture.exe
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) ./fixture.exe ;;
        *) printf 'Static PE exception-handler imports verified. Windows execution was not performed.\n' ;;
    esac
fi
