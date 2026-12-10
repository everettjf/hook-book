#!/bin/sh
set -eu
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")/../ios-app-extension" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"

sw_vers
uname -m
xcodebuild -version
xcodegen --version
printf 'iPhoneOS SDK=%s\n' "$(xcrun --sdk iphoneos --show-sdk-version)"
printf 'iPhoneSimulator SDK=%s\n' "$(xcrun --sdk iphonesimulator --show-sdk-version)"
xcrun swiftc --version 2>&1

cp -R "$fixture/project.yml" "$fixture/Host" "$fixture/Action" "$fixture/Tests" .
xcodegen generate >/dev/null
cat > claim.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>get-task-allow</key>
    <true/>
</dict>
</plist>
PLIST

require_platform() {
    binary=$1
    expected=$2
    report=$(xcrun vtool -show-build "$binary")
    platform=$(printf '%s\n' "$report" | awk '$1 == "platform" { print $2 }')
    minos=$(printf '%s\n' "$report" | awk '$1 == "minos" { print $2 }')
    sdk=$(printf '%s\n' "$report" | awk '$1 == "sdk" { print $2 }')
    architecture=$(xcrun lipo -archs "$binary")
    test "$platform" = "$expected"
    test "$architecture" = arm64
    printf '%s platform=%s arch=%s minos=%s sdk=%s\n' "${binary##*/}" "$platform" "$architecture" "$minos" "$sdk"
}

verify() {
    bundle=$1
    codesign --verify --deep --strict "$bundle"
    printf '%s offline_verify=valid\n' "${bundle##*/}"
}

signature() {
    bundle=$1
    codesign --display --verbose=4 "$bundle" > /dev/null 2> signature.txt
    rg -qx 'Signature=adhoc' signature.txt
    rg -qx 'TeamIdentifier=not set' signature.txt
    printf '%s ' "${bundle##*/}"
    sed -n '/^CDHash=/p' signature.txt | tr '\n' ' '
    printf 'Signature=adhoc TeamIdentifier=not_set\n'
}

reject_changed_plist() {
    bundle=$1
    if codesign --verify --deep --strict "$bundle" > verify.txt 2>&1; then
        printf 'Unexpected verification success after changing fixture metadata\n' >&2
        return 1
    fi
    rg -q 'Info.plist|sealed resource' verify.txt
    printf '%s changed_nested_plist=detected\n' "${bundle##*/}"
    sed "s|$scratch/||g" verify.txt
}

for sdk in iphoneos iphonesimulator; do
    case "$sdk" in
        iphoneos) destination='generic/platform=iOS'; platform=IOS ;;
        iphonesimulator) destination='generic/platform=iOS Simulator'; platform=IOSSIMULATOR ;;
    esac
    printf '\nbuild_sdk=%s\n' "$sdk"
    if ! xcodebuild build -project HookBookExtension.xcodeproj -scheme HookBookExtension \
        -configuration Debug -sdk "$sdk" -destination "$destination" -derivedDataPath "$sdk" \
        ARCHS=arm64 ENABLE_DEBUG_DYLIB=NO CODE_SIGNING_ALLOWED=NO > build.txt 2>&1; then
        tail -50 build.txt >&2
        exit 1
    fi
    mkdir "$sdk-fixtures"
    (
        cd "$sdk-fixtures"
        ditto "../$sdk/Build/Products/Debug-$sdk/Host.app" Baseline.app
        action=Baseline.app/PlugIns/Action.appex
        require_platform Baseline.app/Host "$platform"
        require_platform "$action/Action" "$platform"
        test ! -e Baseline.app/embedded.mobileprovision
        test ! -e "$action/embedded.mobileprovision"
        printf 'host_profile=absent extension_profile=absent\n'

        codesign --force --sign - "$action"
        codesign --force --sign - Baseline.app
        verify "$action"
        verify Baseline.app
        signature Baseline.app
        baseline_hash=$(sed -n 's/^CDHash=//p' signature.txt)
        codesign --display --entitlements - --xml Baseline.app > baseline-claim.plist 2> /dev/null
        test ! -s baseline-claim.plist
        printf 'Baseline.app signed_get_task_allow=absent\n'

        ditto Baseline.app Claimed.app
        codesign --force --sign - --entitlements ../claim.plist Claimed.app
        verify Claimed.app
        signature Claimed.app
        claimed_hash=$(sed -n 's/^CDHash=//p' signature.txt)
        test -n "$baseline_hash" && test -n "$claimed_hash" && test "$baseline_hash" != "$claimed_hash"
        codesign --display --entitlements - --xml Claimed.app > signed-claim.plist 2> /dev/null
        test "$(plutil -extract get-task-allow raw -o - signed-claim.plist)" = true
        cmp Baseline.app/Info.plist Claimed.app/Info.plist
        for variant in Baseline Claimed; do
            xcrun otool -s __TEXT __text "$variant.app/Host" > "$variant.section.txt"
            tail -n +2 "$variant.section.txt" > "$variant.text.txt"
            rg -q '^[0-9a-fA-F]+[[:space:]]+[0-9a-fA-F]{8}' "$variant.text.txt"
        done
        cmp Baseline.text.txt Claimed.text.txt
        require_platform Claimed.app/Host "$platform"
        printf 'Claimed.app signed_get_task_allow=true same_info_plist=1 same_text=1 different_cdhash=1\n'

        ditto Baseline.app Changed.app
        changed_action=Changed.app/PlugIns/Action.appex
        plutil -replace CFBundleDisplayName -string 'Changed Fixture Label' "$changed_action/Info.plist"
        reject_changed_plist "$changed_action"
        reject_changed_plist Changed.app
        cp "$action/Info.plist" "$changed_action/Info.plist"
        verify "$changed_action"
        verify Changed.app
        printf 'original_nested_plist_restored=1\n'
    )
done
