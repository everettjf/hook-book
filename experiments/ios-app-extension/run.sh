#!/bin/sh
set -eu
: "${BOOK_SIMULATOR_ID:?Select a booted iPhone simulator owned by the experiment}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
host_id=org.hookbook.extensionlab
runner_id=org.hookbook.extensionlab.tests.xctrunner
remove_apps=false
cleanup() {
    if "$remove_apps"; then
        for bundle in "$host_id" "$runner_id"; do
            xcrun simctl uninstall "$BOOK_SIMULATOR_ID" "$bundle" >/dev/null 2>&1 || :
        done
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
for bundle in "$host_id" "$runner_id"; do
    if xcrun simctl get_app_container "$BOOK_SIMULATOR_ID" "$bundle" >/dev/null 2>&1; then
        printf 'Fixture already installed: %s\n' "$bundle" >&2
        exit 2
    fi
done
sw_vers
uname -m
xcodebuild -version
xcodegen --version
printf 'iOS Simulator SDK=%s\n' "$(xcrun --sdk iphonesimulator --show-sdk-version)"
for key in SIMULATOR_RUNTIME_VERSION SIMULATOR_RUNTIME_BUILD_VERSION SIMULATOR_MODEL_IDENTIFIER; do
    printf '%s=%s\n' "$key" "$(xcrun simctl getenv "$BOOK_SIMULATOR_ID" "$key")"
done

cp -R "$fixture/project.yml" "$fixture/Host" "$fixture/Action" "$fixture/Tests" "$scratch/"
cd "$scratch"
xcodegen generate >/dev/null
remove_apps=true
if ! xcodebuild test -project HookBookExtension.xcodeproj -scheme HookBookExtension \
        -destination "platform=iOS Simulator,id=$BOOK_SIMULATOR_ID" -parallel-testing-enabled NO \
        -derivedDataPath Derived -resultBundlePath Result.xcresult > test.txt 2>&1; then
    tail -100 test.txt >&2
    exit 1
fi
host=Derived/Build/Products/Debug-iphonesimulator/Host.app
action=$host/PlugIns/Action.appex
test -d "$action"
for field in CFBundleIdentifier NSExtension.NSExtensionPointIdentifier NSExtension.NSExtensionPrincipalClass \
        NSExtension.NSExtensionAttributes.NSExtensionActivationRule.NSExtensionActivationSupportsText; do
    printf '%s=%s\n' "$field" "$(plutil -extract "$field" raw -o - "$action/Info.plist")"
done
codesign --verify --strict "$action"
codesign --verify --strict "$host"
codesign -dv "$action" 2> signature.txt
grep -E '^Signature=' signature.txt
xcrun vtool -show-build "$action/Action"
xcrun xcresulttool get test-results activities --path Result.xcresult \
    --test-id 'LifecycleTests/testActionLifecycle()' > activities.json
python3 - activities.json <<'PY'
from collections import Counter
import json
import sys

def titles(value):
    if isinstance(value, dict):
        if "title" in value:
            yield value["title"]
        for element in value.values():
            yield from titles(element)
    elif isinstance(value, list):
        for element in value:
            yield from titles(element)

expected = {
    "Unselected action: sheet dismissed": 1,
    "Completed action: nonce and distinct extension PID verified": 2,
    "Cancelled action: returned to activity sheet without completion": 1,
}
with open(sys.argv[1]) as file:
    observed = Counter(title for title in titles(json.load(file)) if title in expected)
assert observed == expected, observed
for title, count in observed.items():
    print(f"{title} ({count})")
PY
grep -F '** TEST SUCCEEDED **' test.txt
for bundle in "$host_id" "$runner_id"; do
    if xcrun simctl get_app_container "$BOOK_SIMULATOR_ID" "$bundle" >/dev/null 2>&1; then
        xcrun simctl uninstall "$BOOK_SIMULATOR_ID" "$bundle"
    fi
    if xcrun simctl get_app_container "$BOOK_SIMULATOR_ID" "$bundle" >/dev/null 2>&1; then
        printf 'Fixture remains installed: %s\n' "$bundle" >&2
        exit 1
    fi
done
remove_apps=false
printf 'Fixture and test runner removed\n'
