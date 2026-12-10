#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"

cc=${WINDOWS_CC:-x86_64-w64-mingw32-gcc}
objdump=${WINDOWS_OBJDUMP:-llvm-objdump}
readobj=${LLVM_READOBJ:-llvm-readobj}
uname -sm
"$cc" --version | sed -n '1p'
"$objdump" --version | sed -n '1p'
"$readobj" --version | sed -n '1p'

"$cc" -c "$fixture/frame.S" -o frame.obj
"$cc" -std=c11 -O1 -Wall -Wextra -Werror "$fixture/main.c" frame.obj -o unwind.exe
"$readobj" --unwind frame.obj > unwind.txt
test "$(rg -c '^  RuntimeFunction \{' unwind.txt)" = 1
rg -q 'StartAddress: book_static_frame' unwind.txt
rg -q 'PrologSize: 5' unwind.txt
rg -q '0x05: ALLOC_SMALL size=32' unwind.txt
rg -q '0x01: PUSH_NONVOL reg=RBX' unwind.txt
cat unwind.txt
"$objdump" -d frame.obj | sed '/<book_leaf>:/q'
"$readobj" --coff-imports unwind.exe > imports.txt
for symbol in RtlLookupFunctionEntry RtlVirtualUnwind RtlAddFunctionTable RtlDeleteFunctionTable; do
    rg "Symbol: $symbol " imports.txt
done

status=0
if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Select a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    WINEDEBUG=-all "$BOOK_WINE" ./unwind.exe > result.txt 2> wine.txt || status=$?
else
    case "$(uname -s)" in
        CYGWIN*|MINGW*|MSYS*) ./unwind.exe > result.txt || status=$? ;;
        *) printf 'Offline object and import checks passed; fixture was not executed.\n'; exit 0 ;;
    esac
fi
tr -d '\r' < result.txt > trace.txt
cat trace.txt
if test "$status" != 0; then
    if test -f wine.txt; then tail -30 wine.txt >&2; fi
    exit "$status"
fi
for phase in entry after_push body epilog registered_body; do
    rg -qx "$phase caller_ip=1 caller_sp=1 rbx=1" trace.txt
done
rg -qx 'private_sample lookup: before=absent registered=present removed=absent read_only=1 restored_result=6' trace.txt
