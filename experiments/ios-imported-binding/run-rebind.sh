#!/bin/sh
set -eu
: "${BOOK_SIMULATOR_ID:?Set BOOK_SIMULATOR_ID to a booted iOS simulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun --sdk iphonesimulator clang --version
for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
    printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
done
target=arm64-apple-ios17.0-simulator
printf 'target=%s optimization=-O1\n' "$target"
xcrun --sdk iphonesimulator clang -target "$target" -O1 -dynamiclib "$fixture/provider.c" \
    -Wl,-install_name,@rpath/libBookProvider.dylib -o libBookProvider.dylib
xcrun --sdk iphonesimulator clang -target "$target" -O1 -dynamiclib "$fixture/peer.c" \
    -L. -lBookProvider -Wl,-install_name,@rpath/libBookPeer.dylib -o libBookPeer.dylib

for layout in chained classic; do
    case "$layout" in
        chained) option=-fixup_chains; segment=__DATA_CONST; section=__got; kind=bind ;;
        classic) option=-no_fixup_chains; segment=__DATA; section=__la_symbol_ptr; kind=lazy-bind ;;
    esac
    xcrun --sdk iphonesimulator clang -target "$target" -O1 -Wall -Wextra -Werror \
        "$fixture/rebind.c" -L. -lBookProvider -lBookPeer -Wl,-rpath,@loader_path \
        "-Wl,$option" -o "$layout"
    xcrun dyld_info -fixups "$layout" > fixups.txt
    address=$(awk -v segment="$segment" -v section="$section" -v kind="$kind" '
        $1 == segment && $2 == section && $4 == kind &&
        $5 == "libBookProvider/_book_provider_score" { print $3; found++ }
        END { if (found != 1) exit 1 }
    ' fixups.txt)
    printf '\nlayout=%s segment=%s section=%s fixup=%s preferred_address=%s\n' \
        "$layout" "$segment" "$section" "$kind" "$address"
    xcrun otool -l "$layout" > load-commands.txt
    start=$(awk -v segment="$segment" -v section="$section" '
        $1 == "sectname" { selected = ($2 == section) }
        selected && $1 == "segname" && $2 != segment { selected = 0 }
        selected && $1 == "addr" { print $2; found++; selected = 0 }
        END { if (found != 1) exit 1 }
    ' load-commands.txt)
    offset=$((address - start))
    xcrun simctl spawn "$BOOK_SIMULATOR_ID" "$scratch/$layout" "$layout" "$offset"
done
