#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
uname -m
xcodebuild -version
xcrun --sdk macosx --show-sdk-version
xcrun clang --version
xcrun ld -version_details | python3 -c 'import json, sys; print("Apple linker=" + json.load(sys.stdin)["version"])'

if test "$(uname -m)" != arm64; then
    printf 'This fixture checks arm64 Mach-O call stubs.\n' >&2
    exit 2
fi

for layout in fixup_chains no_fixup_chains; do
    printf '\nlayout=%s\n' "$layout"
    mkdir "$layout"
    (
        cd "$layout"
        xcrun clang -O1 -Wall -Wextra -Werror -Wl,-"$layout" -dynamiclib "$fixture/provider.c" \
            -Wl,-install_name,@rpath/libBookProvider.dylib -o libBookProvider.dylib
        xcrun clang -O1 -Wall -Wextra -Werror -Wl,-"$layout" -dynamiclib "$fixture/interposer.c" \
            -L. -lBookProvider -Wl,-install_name,@rpath/libBookInterpose.dylib -o libBookInterpose.dylib
        xcrun clang -O1 -Wall -Wextra -Werror -Wl,-"$layout" "$fixture/main.c" \
            -L. -lBookProvider -Wl,-rpath,@loader_path -o baseline
        xcrun clang -O1 -Wall -Wextra -Werror -Wl,-"$layout" -DBOOK_INTERPOSE "$fixture/main.c" \
            -L. -lBookInterpose -lBookProvider -Wl,-rpath,@loader_path -o interposed

        xcrun otool -L baseline interposed
        xcrun otool -l libBookInterpose.dylib | grep -A 7 '^ *sectname __interpose$'
        for image in baseline interposed libBookInterpose.dylib; do
            xcrun otool -l "$image" > "$image.load.txt"
            xcrun dyld_info -fixups -disassemble "$image" > "$image.fixups.txt"
        done
        python3 "$fixture/check.py" "$layout"
    )
done
