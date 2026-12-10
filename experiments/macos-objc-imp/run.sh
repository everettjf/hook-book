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
for optimization in -O0 -O2; do
    printf '\nconfiguration=%s -fobjc-arc\n' "$optimization"
    xcrun --sdk macosx clang "$optimization" -fobjc-arc -Wall -Wextra -Werror \
        "$fixture/main.m" -framework Foundation -o counter
    file counter
    ./counter
    xcrun --sdk macosx clang "$optimization" -fobjc-arc -Wall -Wextra -Werror \
        "$fixture/inheritance.m" -framework Foundation -o inheritance
    xcrun otool -tvV inheritance > inheritance.txt
    awk '
        /^-\[BookLeft scoreViaSuper:\]:$/ { body = 1; next }
        body && /^[[:xdigit:]]/ && /_objc_msgSendSuper2/ {
            print "scoreViaSuper: " $0
            found = 1
        }
        body && !/^[[:xdigit:]]/ { body = 0 }
        END { if (!found) exit 1 }
    ' inheritance.txt
    ./inheritance
done
