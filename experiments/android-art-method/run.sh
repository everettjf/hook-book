#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a supported JDK installation}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
ndk=$ANDROID_HOME/ndk/29.0.14206865
clang=$(find "$ndk/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
adb=$ANDROID_HOME/platform-tools/adb
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
# Keep an existing package intact if this fixture was installed earlier.
test -z "$("$adb" shell pm list packages org.hookbook.artlab)"
trap '"$adb" uninstall org.hookbook.artlab >/dev/null 2>&1 || :; rm -rf "$scratch"' EXIT
cd "$scratch"
printf 'Android SDK=%s ABI=%s\n' "$("$adb" shell getprop ro.build.version.sdk)" "$("$adb" shell getprop ro.product.cpu.abi)"
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | rg '\.art versionCode:'
"$ANDROID_HOME/emulator/emulator" -version | sed -n '1p'
printf 'build-tools=35.0.1 ndk=29.0.14206865\n'
"$JAVA_HOME/bin/javac" -version
"$clang" --version

mkdir -p classes dex include lib/arm64-v8a
# Use the JDK's JVMTI interface with the Android NDK's JNI types.
cp "$JAVA_HOME/include/jvmti.h" include/
"$clang" -std=c11 -O2 -shared -fPIC -Wall -Wextra -Werror -Iinclude \
    "$fixture/agent.c" -o lib/arm64-v8a/libbookagent.so
"$JAVA_HOME/bin/javac" --release 8 -cp "$android" -d classes "$fixture/MainActivity.java"
"$build/d8" --min-api 28 --lib "$android" --output dex classes/org/hookbook/artlab/MainActivity.class
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookFixture -validity 30
for debug in true false; do
    printf '\ndebuggable=%s\n' "$debug"
    tag="HookBookLab$(date +%s)$$$debug"
    cat > AndroidManifest.xml <<MANIFEST
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="org.hookbook.artlab">
  <uses-sdk android:minSdkVersion="28" android:targetSdkVersion="35" />
  <application android:label="Hook Book ART Lab" android:debuggable="$debug" android:extractNativeLibs="true">
    <activity android:name=".MainActivity" android:exported="true" />
  </application>
</manifest>
MANIFEST
    "$build/aapt2" link -o base.apk -I "$android" --manifest AndroidManifest.xml
    cp dex/classes.dex .
    zip -q base.apk classes.dex lib/arm64-v8a/libbookagent.so
    "$build/zipalign" -f 4 base.apk aligned.apk
    "$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk
    "$adb" install --no-incremental lab.apk
    "$adb" shell am start -W -n org.hookbook.artlab/.MainActivity --es tag "$tag"
    for attempt in 1 2 3 4 5; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if rg -q "$tag: (complete|attachment denied)" log.txt; then break; fi
        sleep 1
    done
    rg "$tag:" log.txt | sed "s/$tag/HookBookArtLab/g"
    rg -q 'baseline result=6 events=0' log.txt
    rg -q 'baseline original_exception=true events=0' log.txt
    if test "$debug" = true; then
        rg -q 'observed-target result=6 events=1' log.txt
        rg -q 'observed-sibling result=13 events=1' log.txt
        rg -q 'event-restored result=6 events=1' log.txt
        rg -q 'scoped-normal normal_exits=1 exceptional_exits=0 last_normal_return=6' log.txt
        rg -q 'scoped-original-exception original_exception=true events=3' log.txt
        rg -q 'scoped-exception normal_exits=1 exceptional_exits=1 last_normal_return=6' log.txt
        rg -q 'unsubscribed-worker result=6 events=3' log.txt
        rg -q 'unsubscribed-worker normal_exits=1 exceptional_exits=1 last_normal_return=6' log.txt
        rg -q 'scoped-restored result=6 events=3' log.txt
        rg -q 'scoped-restored original_exception=true events=3' log.txt
        rg -q 'scoped-restored normal_exits=1 exceptional_exits=1 last_normal_return=6' log.txt
        rg -q "$tag: complete" log.txt
    else
        rg -q 'attachment denied for non-debuggable control' log.txt
    fi
    "$adb" uninstall org.hookbook.artlab
done
test -z "$("$adb" shell pm list packages org.hookbook.artlab)"
printf 'Fixture package absent after both runs\n'
