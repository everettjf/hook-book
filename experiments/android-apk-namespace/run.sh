#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to an installation supporting Java 8 cross-compilation}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.namespacelab
installed=false
cleanup() {
    if "$installed"; then
        "$adb" uninstall "$package" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT

case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
"$adb" shell test -f /system/lib64/libgui.so
"$adb" shell getprop ro.build.fingerprint
"$adb" shell getenforce
printf 'shell_control=/system/lib64/libgui.so present\n'
"$adb" shell pm list packages --apex-only --show-versioncode | grep '\.art versionCode:'
printf 'ABI=arm64-v8a targetSdk=35 NDK=29.0.14206865 build-tools=35.0.1\n'
"$JAVA_HOME/bin/javac" -version
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
ndk=$ANDROID_HOME/ndk/29.0.14206865
clang=$(find "$ndk/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
readelf=${clang%/*}/llvm-readelf
"$clang" --version

cd "$scratch"
mkdir -p lib/arm64-v8a classes dex
for variant in 0 1; do
    "$clang" -O1 -fPIC -shared -Wall -Wextra -Werror "-DBOOK_OFFSET=$variant" \
        "$fixture/provider.c" -Wl,-soname,libBookNamespaceProvider.so -o "provider-$variant.so"
done
caller=lib/arm64-v8a/libBookNamespaceCaller.so
"$clang" -O1 -fPIC -shared -Wall -Wextra -Werror "$fixture/caller.c" ./provider-0.so \
    -ldl -Wl,-z,now,-z,relro -o "$caller"
"$readelf" --dynamic "$caller" > dynamic.txt
grep 'NEEDED.*libBookNamespaceProvider.so' dynamic.txt
grep 'BIND_NOW' dynamic.txt | sed 's/[[:blank:]]*$//'
"$readelf" --program-headers --wide "$caller" > segments.txt
grep 'GNU_RELRO' segments.txt
"$readelf" --relocations --wide "$caller" > relocs.txt
grep 'R_AARCH64_JUMP_SLOT.*book_namespace_score' relocs.txt > selected.txt
test "$(wc -l < selected.txt)" -eq 1
cat selected.txt
offset=$(awk '{print $1}' selected.txt)
printf 'package org.hookbook.namespacelab; final class BuildProbe { static final long IMPORT_OFFSET = 0x%sL; }\n' \
    "$offset" > BuildProbe.java
shasum -a 256 "$caller" provider-0.so provider-1.so

"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes \
    "$fixture/MainActivity.java" BuildProbe.java
"$JAVA_HOME/bin/jar" --create --file classes.jar -C classes .
"$build/d8" --min-api 28 --lib "$android" --output dex classes.jar
cp dex/classes.dex .
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookNamespaceFixture -validity 30

for variant in 0 1; do
    cp "provider-$variant.so" lib/arm64-v8a/libBookNamespaceProvider.so
    cp base.apk candidate.apk
    zip -q candidate.apk classes.dex "$caller" lib/arm64-v8a/libBookNamespaceProvider.so
    "$build/zipalign" -f 4 candidate.apk aligned.apk
    "$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out "lab-$variant.apk" aligned.apk
done

run_case() {
    phase=$1
    variant=$2
    expected=$3
    printf '\nphase=%s\n' "$phase"
    "$adb" install --no-incremental "lab-$variant.apk"
    installed=true
    tag="BookNamespace$phase$$"
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" >/dev/null
    for attempt in 1 2 3 4 5 6 7 8 9 10; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if grep -q "$tag: complete" log.txt; then break; fi
        sleep 1
    done
    grep "$tag:" log.txt | sed -E -e "s/$tag/HookBookNamespaceLab/g" \
        -e 's|/data/app/[^"[:space:]]+/lib/|<app-install>/lib/|g'
    grep -q "$tag: imported=$expected control=13 resolved_lookup_matches_slot=1 slot_permissions=r--p" log.txt
    grep -q "$tag: provider=.*libBookNamespaceProvider.so" log.txt
    grep -q "$tag: public=admitted" log.txt
    grep -q "$tag: private=.*not accessible for the namespace" log.txt
    grep -q "$tag: missing=.*not found" log.txt
    grep -q "$tag: complete" log.txt
    "$adb" uninstall "$package" >/dev/null
    test -z "$("$adb" shell pm list packages "$package")"
    installed=false
}

run_case baseline 0 6
run_case alternate 1 7
run_case restored 0 6
printf 'Fixture package removed after all three runs\n'
