#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"

target=x86_64-pc-windows-msvc
uname -sm
clang-cl --version | sed -n '1p'
lld-link --version
llvm-readobj --version | sed -n '1,2p'
llvm-objdump --version | sed -n '1,2p'
printf 'Windows target=%s; artifact inspection only\n' "$target"

clang-cl --target="$target" /nologo /c /O2 /GS- /Fobaseline.obj -- "$fixture/call.c"
clang-cl --target="$target" /nologo /c /O2 /GS- /guard:cf /Foguarded.obj -- "$fixture/call.c"
clang --target="$target" -c "$fixture/load-config.s" -o load-config.obj
for object in baseline guarded; do
    llvm-readobj --sections --relocations "$object.obj" > "$object.object.txt"
done

inspect() {
    name=$1
    object=$2
    link_guard=$3
    lld-link /dll /noentry /nodefaultlib /dynamicbase "/guard:$link_guard" \
        "/out:$name.dll" "/lldmap:$name.map" "$object.obj" load-config.obj
    llvm-readobj --file-headers --coff-load-config "$name.dll" > "$name.pe.txt"
    llvm-objdump -d --no-show-raw-insn "$name.dll" > "$name.dis.txt"
}

inspect neither baseline no
inspect compiler_only guarded no
inspect linker_only baseline cf
inspect both guarded cf
python3 "$fixture/check.py"
