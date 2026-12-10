#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
cc=${WINDOWS_CC:-x86_64-w64-mingw32-gcc}
objdump=${WINDOWS_OBJDUMP:-x86_64-w64-mingw32-objdump}
windres=${WINDOWS_WINDRES:-x86_64-w64-mingw32-windres}
uname -sm
"$cc" --version | head -1
"$objdump" --version | head -1
"$windres" -I"$fixture" "$fixture/fixture.rc" fixture-resource.o
"$cc" -std=c11 -O1 -Wall -Wextra -Werror "$fixture/main.c" fixture-resource.o -lcomctl32 -luser32 -o owned-window.exe
grep -Fq -a 'Microsoft.Windows.Common-Controls' owned-window.exe
printf 'Common Controls v6 manifest embedded\n'
"$objdump" -p owned-window.exe > imports.txt
grep -E '(Set|Get|Remove)WindowSubclass|DefSubclassProc|SendMessageW' imports.txt
for symbol in SetWindowSubclass GetWindowSubclass RemoveWindowSubclass DefSubclassProc SendMessageW; do
    grep -qw "$symbol" imports.txt
done
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    "$BOOK_WINE" ./owned-window.exe
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) ./owned-window.exe ;;
        *) printf 'Static PE import check passed. This host did not execute the Windows program.\n' ;;
    esac
fi
