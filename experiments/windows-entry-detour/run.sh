#!/bin/sh
set -eu
: "${BOOK_MINHOOK_DIR:?Set BOOK_MINHOOK_DIR to a local MinHook checkout}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
source=$(CDPATH='' cd -- "$BOOK_MINHOOK_DIR" && pwd)
revision=$(git -C "$source" rev-parse HEAD)
test "$revision" = c3fcafdc10146beb5919319d0683e44e3c30d537
test -z "$(git -C "$source" status --porcelain --untracked-files=no)"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
cc=${WINDOWS_CC:-x86_64-w64-mingw32-gcc}
objdump=${WINDOWS_OBJDUMP:-x86_64-w64-mingw32-objdump}
uname -sm
"$cc" --version | head -1
"$objdump" --version | head -1
printf 'MinHook v1.3.4 %s\n' "$revision"
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
fi
for implementation in buffer hook trampoline hde/hde64; do
    "$cc" -O2 -I"$source/include" -c "$source/src/$implementation.c" \
        -o "${implementation##*/}.o"
done
for optimization in -O0 -O2; do
    printf '\noptimization=%s\n' "$optimization"
    "$cc" -std=c11 "$optimization" -Wall -Wextra -Werror -shared "$fixture/provider.c" \
        -Wl,--out-implib,libbookprovider.a -o bookprovider.dll
    "$cc" -std=c11 "$optimization" -Wall -Wextra -Werror -I"$source/include" \
        "$fixture/main.c" buffer.o hook.o trampoline.o hde64.o -L. -lbookprovider -o fixture.exe
    "$objdump" -p fixture.exe > imports.txt
    grep -E 'DLL Name: bookprovider.dll|[[:blank:]]book_score$' imports.txt
    if test -n "${BOOK_WINE:-}"; then
        printf 'Execution environment: Wine compatibility layer\n'
        "$BOOK_WINE" ./fixture.exe
    else
        case "$(uname -s)" in
            CYGWIN*|MINGW*|MSYS*) printf 'Execution environment: Windows shell\n'; ./fixture.exe ;;
            *) printf 'Static build only. PE was not executed.\n' ;;
        esac
    fi
done
