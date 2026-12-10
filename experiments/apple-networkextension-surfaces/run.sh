#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
sw_vers
xcodebuild -version
xcrun clang --version
xcrun swiftc --version

build() {
    if test "$surface" = URL_FILTER; then
        sdk_path=$(xcrun --sdk "$sdk" --show-sdk-path)
        xcrun --sdk "$sdk" swiftc -target "$target" -sdk "$sdk_path" -warnings-as-errors \
            "$fixture/url.swift" -o probe
    else
        xcrun --sdk "$sdk" clang -target "$target" -Wall -Wextra -Werror \
            -Wunguarded-availability -framework NetworkExtension -framework Foundation \
            "-DBOOK_$surface" "$fixture/probe.m" -o probe
    fi
}

probe() {
    sdk=$1
    target=$2
    surface=$3
    expected=$4
    printf 'target=%s surface=%s ' "$target" "$surface"
    if build > compiler.txt 2>&1; then
        test "$expected" = available
        printf 'compile_and_link=accepted\n'
        if test "$sdk" = macosx; then
            ./probe
        fi
    else
        test "$expected" != available || { cat compiler.txt >&2; exit 1; }
        grep -Eq "$expected" compiler.txt || { cat compiler.txt >&2; exit 1; }
        printf 'compile_and_link=rejected_as_expected\n'
        sed -n 's/^.* error: /compiler: /p' compiler.txt | head -1
    fi
}

for sdk in macosx iphonesimulator; do
    case "$sdk" in
        macosx) target=arm64-apple-macos26.0; platform_only=available ;;
        iphonesimulator) target=arm64-apple-ios26.0-simulator; platform_only="unavailable|undeclared identifier|unknown receiver" ;;
    esac
    printf '\nSDK %s %s\n' "$sdk" "$(xcrun --sdk "$sdk" --show-sdk-version)"
    for surface in FLOW_FILTER DNS_PROXY PACKET_TUNNEL URL_FILTER; do
        probe "$sdk" "$target" "$surface" available
    done
    for surface in PACKET_FILTER TRANSPARENT_PROXY; do
        probe "$sdk" "$target" "$surface" "$platform_only"
    done
done
probe macosx arm64-apple-macos15.0 URL_FILTER 'only available in macOS 26'
printf 'Provider activation, entitlement checks and traffic capture were not performed.\n'
