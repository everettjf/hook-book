#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
cc=${WINDOWS_CC:-x86_64-w64-mingw32-gcc}
dlltool=${WINDOWS_DLLTOOL:-x86_64-w64-mingw32-dlltool}
objdump=${WINDOWS_OBJDUMP:-x86_64-w64-mingw32-objdump}
uname -sm
"$cc" --version | head -1
"$dlltool" --version | head -1
"$objdump" --version | head -1
"$cc" -std=c11 -O2 -Wall -Wextra -Werror -shared "$fixture/provider.c" -o bookdelay.dll
"$dlltool" --input-def "$fixture/provider.def" --output-delaylib libbookdelay.a \
    --dllname bookdelay.dll
"$cc" -std=c11 -O2 -Wall -Wextra -Werror "$fixture/main.c" -L. -lbookdelay -ldelayimp -o fixture.exe
"$objdump" -p fixture.exe > imports.txt
grep -E 'Entry d [0-9a-f]*[1-9a-f][0-9a-f]* [0-9a-f]+ Delay Import Directory' imports.txt
if grep -Fqi 'DLL Name: bookdelay.dll' imports.txt; then
    printf 'The test provider should be delay-loaded.\n' >&2
    exit 1
fi
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    "$BOOK_WINE" ./fixture.exe
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) printf 'Execution environment: Windows shell\n'; ./fixture.exe ;;
        *) printf 'Static delay-import check completed; PE was not executed.\n' ;;
    esac
fi
