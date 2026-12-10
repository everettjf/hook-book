#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

sw_vers
uname -m
xcrun swiftc --version 2>&1
xcrun xctrace version
printf 'macOS SDK=%s\n' "$(xcrun --sdk macosx --show-sdk-version)"
xcrun swiftc -o "$scratch/BookSignpost" "$fixture/main.swift"

capture() {
    phase=$1
    shift
    trace="$scratch/$phase.trace"
    if ! xcrun xctrace record --template Logging --no-prompt --time-limit 10s --output "$trace" \
        --target-stdout "$scratch/$phase.stdout" --launch -- "$scratch/BookSignpost" "$@" >&2; then
        return 1
    fi
    xcrun xctrace export "$trace" --toc --output "$scratch/$phase-toc.xml" >&2
    for schema in os-signpost OSSignpostIntervals; do
        xcrun xctrace export "$trace" --xpath "/trace-toc/run[@number='1']/data/table[@schema='$schema']" \
            --output "$scratch/$phase-$schema.xml" >&2
    done
    python3 "$fixture/check.py" "$scratch" "$phase"
}

capture baseline
capture enabled --signpost
capture restored
