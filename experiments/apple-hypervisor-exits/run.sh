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
test "$(uname -m)" = arm64
test "$(sysctl -n kern.hv_support)" = 1
sysctl kern.hv_support hw.model machdep.cpu.brand_string

xcrun clang -std=c11 -D_DARWIN_C_SOURCE -Wall -Wextra -Werror \
    "$fixture/main.c" "$fixture/guest.s" -framework Hypervisor -o no-claim
cp no-claim entitled
codesign --force --sign - no-claim
codesign --force --sign - --entitlements "$fixture/entitlements.plist" entitled
codesign --verify --strict no-claim
codesign --verify --strict entitled
codesign --display --entitlements - --xml no-claim > control.plist 2> /dev/null
test ! -s control.plist
codesign --display --entitlements - --xml entitled > signed.plist 2> /dev/null
python3 -c 'import plistlib; assert plistlib.load(open("signed.plist", "rb")) == {"com.apple.security.hypervisor": True}'
printf 'signed_entitlement control=absent test=true\n'
xcrun otool -tv entitled > text.txt
awk '/^_guest_begin:$/ { show = 1 } show { print } /^_guest_end:$/ { exit }' text.txt

python3 - <<'PY'
import subprocess
subprocess.run(["./no-claim", "--entitlement-control"], check=True, timeout=10)
subprocess.run(["./entitled"], check=True, timeout=10)
PY
