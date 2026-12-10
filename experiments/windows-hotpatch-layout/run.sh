#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
objdump=${LLVM_OBJDUMP:-llvm-objdump}
readobj=${LLVM_READOBJ:-llvm-readobj}
for tool in clang lld-link "$objdump" "$readobj"; do
    if ! command -v "$tool" >/dev/null; then
        printf 'Required tool not found: %s\n' "$tool" >&2
        exit 1
    fi
done
uname -sm
clang --version
lld-link --version
"$objdump" --version | head -2

for target in i686-pc-windows-msvc x86_64-pc-windows-msvc; do
    for mode in baseline prepared; do
        printf '\ntarget=%s mode=%s\n' "$target" "$mode"
        if test "$mode" = prepared; then
            clang --target="$target" -O1 -fms-hotpatch -c "$fixture/provider.c" -o code.obj
            lld-link /dll /nodefaultlib /noentry /functionpadmin /out:layout.dll code.obj
        else
            clang --target="$target" -O1 -c "$fixture/provider.c" -o code.obj
            lld-link /dll /nodefaultlib /noentry /out:layout.dll code.obj
        fi
        "$readobj" --coff-exports layout.dll
        "$objdump" -d layout.dll > disassembly.txt
        cat disassembly.txt
        entry=$(awk '/<book_short>:/ { getline; print; exit }' disassembly.txt)
        case "$mode:$entry" in
            baseline:*ret*|prepared:*nop*) ;;
            *) printf 'Unexpected entry layout for %s %s\n' "$target" "$mode" >&2; exit 1 ;;
        esac
    done
done

printf 'Verified baseline return and prepared entry nop for both architectures.\n'

target=aarch64-pc-windows-msvc
printf '\nARM64 target=%s\n' "$target"
clang --target="$target" -O1 -c "$fixture/provider.c" -o grouped.obj
clang --target="$target" -O1 -fms-hotpatch -c "$fixture/provider.c" -o compiler-flag.obj
clang --target="$target" -O1 -ffunction-sections -c "$fixture/provider.c" -o split.obj

for input in grouped compiler-flag split; do
    "$readobj" --codeview --symbols "$input.obj" > "$input-meta.txt"
    printf '\nObject grouping=%s\n' "$input"
    awk '
        /Name: book_/ {name = $2}
        name && /Section: / {print name, $0; name = ""}
        /Kind: S_COMPILE3|HotPatch \(0x4000\)/ {print}
    ' "$input-meta.txt"
    grep -F 'HotPatch (0x4000)' "$input-meta.txt" >/dev/null
done

status=0
lld-link /dll /nodefaultlib /noentry /functionpadmin /out:invalid.dll grouped.obj > invalid.txt 2>&1 || status=$?
test "$status" -ne 0
grep -F '/functionpadmin: invalid argument for this machine:' invalid.txt | sed 's/[[:blank:]]*$//'

inspect_arm64() {
    input=$1
    padding=$2
    expected_short=$3
    expected_score=$4
    printf '\ninput=%s /functionpadmin=%s\n' "$input" "$padding"
    set --
    if test "$padding" != 0; then
        set -- "/functionpadmin:$padding"
    fi
    lld-link /dll /nodefaultlib /noentry "$@" /out:layout.dll "$input.obj"

    "$readobj" --coff-exports layout.dll > exports.txt
    actual=$(awk '
        /Name: book_score/ {getline; score = $2}
        /Name: book_short/ {getline; short = $2}
        END {printf "%s %s", short, score}
    ' exports.txt)
    test "$actual" = "$expected_short $expected_score"
    printf 'book_short_rva=%s book_score_rva=%s\n' "$expected_short" "$expected_score"

    "$objdump" -d --disassemble-zeroes layout.dll > disassembly.txt
    awk '/^[[:xdigit:]]/ {print}' disassembly.txt
    awk '
        /<book_short>:/ {getline; if ($2 == "d65f03c0" && $3 == "ret") short_ret = 1}
        /<book_score>:/ {
            getline
            if ($2 == "531f7800" && $3 == "lsl") {
                getline
                if ($2 == "d65f03c0" && $3 == "ret") score_ret = 1
            }
        }
        END {if (!short_ret || !score_ret) exit 1}
    ' disassembly.txt
}

inspect_arm64 grouped 0 0x1000 0x1004
inspect_arm64 compiler-flag 0 0x1000 0x1004
inspect_arm64 grouped 16 0x1010 0x1014
inspect_arm64 split 0 0x1000 0x1004
inspect_arm64 split 8 0x1010 0x101C
inspect_arm64 split 16 0x1020 0x1034
printf '\nVerified ARM64 unchanged entry instructions and input-section-dependent padding.\n'
