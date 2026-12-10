#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a JDK with Java 8 cross-compilation support}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.ptracelab
installed=false
cleanup() {
    if "$installed"; then
        "$adb" uninstall "$package" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
test "$("$adb" shell id -u)" = 2000
"$adb" shell getprop ro.build.fingerprint
"$adb" shell uname -srm
printf 'adb_shell_uid=2000 selinux=%s\n' "$("$adb" shell getenforce)"
"$ANDROID_HOME/emulator/emulator" -version 2>/dev/null | head -1
printf 'SDK=35 build-tools=35.0.1 NDK=29.0.14206865 target=aarch64-linux-android28\n'
"$JAVA_HOME/bin/javac" -version
clang=$(find "$ANDROID_HOME/ndk/29.0.14206865/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
"$clang" --version | head -1

cd "$scratch"
mkdir -p classes dex lib/arm64-v8a
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes "$fixture/ProbeActivity.java"
"$JAVA_HOME/bin/jar" --create --file app.jar -C classes .
"$build/d8" --min-api 28 --lib "$android" --output dex app.jar
cp dex/classes.dex .
"$clang" -std=c11 -O1 -Wall -Wextra -Werror "$fixture/../android-ptrace-signals/main.c" \
    -o lib/arm64-v8a/libownedprobe.so
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookPtraceFixture -validity 30
for debug in false true; do
    sed "s/android:debuggable=\"false\"/android:debuggable=\"$debug\"/" "$fixture/AndroidManifest.xml" > Manifest.xml
    "$build/aapt2" link -o base.apk -I "$android" --manifest Manifest.xml
    zip -q base.apk classes.dex lib/arm64-v8a/libownedprobe.so
    "$build/zipalign" -f 4 base.apk aligned.apk
    "$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk
    "$build/apksigner" verify lab.apk
    unzip -p lab.apk classes.dex > packaged.dex
    unzip -p lab.apk lib/arm64-v8a/libownedprobe.so > packaged.so
    cmp classes.dex packaged.dex
    cmp lib/arm64-v8a/libownedprobe.so packaged.so

    printf 'manifest_debuggable=%s\n' "$debug"
    "$adb" install --no-incremental lab.apk >/dev/null
    installed=true
    tag="HookBookPtrace$(date +%s)$$$debug"
    "$adb" shell am start -W -n "$package/.ProbeActivity" --es tag "$tag" >/dev/null
    for _attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if grep -q "$tag: complete" log.txt; then break; fi
        sleep 1
    done
    grep "$tag:" log.txt | sed "s/$tag/HookBookPtraceLab/g"
    if ! grep -q "$tag: complete" log.txt; then
        cat log.txt >&2
        exit 1
    fi
    identity=$(sed -n "s/^.*$tag: app_debuggable=$debug uid=\([0-9][0-9]*\) context=\(u:r:untrusted_app:s0[^ ]*\)$/\1 \2/p" log.txt)
    test -n "$identity"
    app_uid=${identity%% *}
    app_context=${identity#* }
    test "$app_uid" != 2000
    grep -Fq "$tag: native_uid=$app_uid dumpable=1 sigusr1_blocked=1 context=$app_context" log.txt
    test "$(grep -Fc "$tag: tracee mode=plain tracer_before=none tracer_after=none signal_counts=1,2,3" log.txt)" = 2
    grep -Fq "$tag: tracee mode=traced tracer_before=parent tracer_after=none signal_counts=0,1,2" log.txt
    grep -Fq "$tag: native_exit=0" log.txt
    "$adb" uninstall "$package" >/dev/null
    test -z "$("$adb" shell pm list packages "$package")"
    installed=false
done
printf 'Both APKs contained the same DEX and native executable\nFixture package removed\n'
