#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
readobj=${LLVM_READOBJ:-llvm-readobj}
objdump=${LLVM_OBJDUMP:-llvm-objdump}

uname -sm
clang --version
lld-link --version
"$readobj" --version
printf 'Target: x86_64-pc-windows-msvc\n'

clang --target=x86_64-pc-windows-msvc -O1 -c "$fixture/provider.c" -o provider.obj
clang --target=x86_64-pc-windows-msvc -O1 -c "$fixture/caller.c" -o caller.obj
lld-link /dll /noentry /nodefaultlib /out:provider.dll provider.obj
printf 'int facade_anchor(void) { return 0; }\n' |
    clang --target=x86_64-pc-windows-msvc -x c -c - -o facade.obj
lld-link /dll /noentry /nodefaultlib /out:facade.dll "/def:$fixture/forwarder.def" facade.obj
lld-link /nodefaultlib /entry:mainCRTStartup /subsystem:console /out:caller.exe caller.obj facade.lib

"$readobj" --coff-imports caller.exe > imports.txt
"$readobj" --coff-exports facade.dll provider.dll > exports.txt
"$objdump" -dr caller.obj > instructions.txt
cat imports.txt exports.txt instructions.txt
grep -Fq 'Name: facade.dll' imports.txt
grep -Fq 'Symbol: book_score' imports.txt
grep -Fq 'Name: book_score' exports.txt
grep -Fq '__imp_book_score' instructions.txt
grep -Fq 'local_score' instructions.txt
strings facade.dll | grep -x 'provider.book_score'
printf 'Verified static import, forwarder string, provider export, and distinct call sites.\n'

if test -n "${BOOK_WINE:-}"; then
    : "${WINEPREFIX:?Set WINEPREFIX to a dedicated Wine prefix}"
    "$BOOK_WINE" --version
    printf 'Execution environment: Wine compatibility layer\n'
    "$BOOK_WINE" ./caller.exe
    printf 'Forwarded import and direct local control verified (process exit 0).\n'
fi
