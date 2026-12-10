#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
xcodebuild -version
printf 'iOS device SDK=%s\n' "$(xcrun --sdk iphoneos --show-sdk-version)"
xcrun --sdk iphoneos clang --version
sdk=$(xcrun --sdk iphoneos --show-sdk-path)

for arch in arm64 arm64e; do
    target="$arch-apple-ios17.0"
    mkdir "$arch"
    (
        cd "$arch"
        printf '\ntarget=%s optimization=-O1 mode=offline\n' "$target"
        xcrun --sdk iphoneos clang -target "$target" -isysroot "$sdk" -O1 \
            -dynamiclib "$fixture/provider.c" -Wl,-install_name,@rpath/libBookProvider.dylib \
            -o libBookProvider.dylib
        xcrun --sdk iphoneos clang -target "$target" -isysroot "$sdk" -O1 \
            "$fixture/caller.c" -L. -lBookProvider -Wl,-rpath,@loader_path -Wl,-fixup_chains \
            -o caller
        shasum -a 256 caller libBookProvider.dylib
        xcrun vtool -show-build caller > platform.txt
        cat platform.txt
        grep -Eq '^[[:space:]]+platform IOS$' platform.txt
        xcrun otool -hv caller > header.txt
        cat header.txt
        xcrun otool -l caller > commands.txt
        grep -E 'cmd LC_DYLD_CHAINED_FIXUPS' commands.txt

        xcrun dyld_info -imports -fixups -fixup_chains -fixup_chain_details caller > fixups.txt
        awk '/_book_provider_score|pointer_format:|raw:/' fixups.txt
        xcrun dyld_info -disassemble caller > disassembly.txt
        awk '
            $2 == "bl" && ($3 == "_book_provider_score" || $3 == "_local_score") { print }
            /^_book_provider_score:$/ { stub = 1; print; next }
            stub && /^[^0]/ { stub = 0 }
            stub { print }
        ' disassembly.txt > selected.txt
        sed 's/[[:blank:]]*$//' selected.txt
        grep -Eq '[[:space:]]bl[[:space:]]+_local_score' selected.txt
        grep -Eq '[[:space:]]bl[[:space:]]+_book_provider_score' selected.txt
        case "$arch" in
            arm64)
                grep -Eq 'ARM64[[:space:]]+ALL[[:space:]]' header.txt
                grep -Eq 'pointer_format:.*DYLD_CHAINED_PTR_64_OFFSET' fixups.txt
                grep -Eq '__got[[:space:]].*[[:space:]]bind[[:space:]]+libBookProvider/_book_provider_score$' fixups.txt
                grep -Eq '[[:space:]]br[[:space:]]+x16' selected.txt
                ;;
            arm64e)
                grep -Eq 'ARM64[[:space:]]+E[[:space:]]' header.txt
                grep -Eq 'pointer_format:.*DYLD_CHAINED_PTR_ARM64E_USERLAND24' fixups.txt
                grep -Eq '__auth_got[[:space:]].*auth-bind[[:space:]]+libBookProvider/_book_provider_score \(div=0x0000 ad=1 key=IA\)$' fixups.txt
                grep -Eq '[[:space:]]braa[[:space:]]+x16, x17' selected.txt
                ;;
        esac
    )
done
printf '\nVerified offline device targets: arm64 ordinary bind, arm64e authenticated bind\n'
