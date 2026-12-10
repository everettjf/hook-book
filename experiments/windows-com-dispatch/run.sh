#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
cxx=${WINDOWS_CXX:-x86_64-w64-mingw32-g++}
objdump=${WINDOWS_OBJDUMP:-x86_64-w64-mingw32-objdump}
uname -sm
"$cxx" --version | head -1
"$objdump" --version | head -1
"$cxx" -std=c++17 -O0 -Wall -Wextra -Werror -static "$fixture/main.cpp" -lole32 -luuid -o fixture.exe
"$objdump" -p fixture.exe > imports.txt
grep -w 'CoInitializeEx' imports.txt
grep -w 'CoUninitialize' imports.txt
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    "$BOOK_WINE" ./fixture.exe
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) printf 'Execution environment: Windows shell\n'; ./fixture.exe ;;
        *) printf 'Static COM fixture check completed; PE was not executed.\n' ;;
    esac
fi
