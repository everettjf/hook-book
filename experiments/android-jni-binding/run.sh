#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a JDK with Java 8 cross-compilation support}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
cd "$scratch"
bin=$(find "$ANDROID_HOME/ndk/29.0.14206865/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
bin=$(dirname "$bin")
clang=$bin/aarch64-linux-android28-clang
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.jnilab
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
guest=
installed=false
cleanup() {
    if "$installed"; then
        "$adb" uninstall "$package" >/dev/null 2>&1 || :
    fi
    if test -n "$guest"; then
        "$adb" shell rm -f "$guest/classes.dex" "$guest/libBookName.so" "$guest/libBookRegister.so" >/dev/null
        "$adb" shell rmdir "$guest"
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | grep '\.art versionCode:'
"$ANDROID_HOME/emulator/emulator" -version 2>/dev/null | head -1
printf 'Target: aarch64-linux-android28; NDK 29.0.14206865; build-tools 35.0.1\n'
"$clang" --version
"$JAVA_HOME/bin/javac" -version

"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -d . "$fixture/Score.java"
"$build/d8" --min-api 28 --lib "$android" org/hookbook/jnilab/Score.class
"$clang" -O1 -fPIC -shared -Wall -Wextra -Werror "$fixture/score.c" -o libBookName.so
"$clang" -O1 -fPIC -shared -Wall -Wextra -Werror -DBOOK_REGISTER "$fixture/score.c" -o libBookRegister.so
for library in libBookName.so libBookRegister.so; do
    printf '%s defined symbols\n' "$library"
    "$bin/llvm-nm" --dynamic --defined-only "$library" | grep -E 'JNI_OnLoad|Java_org_hookbook'
done

directory=$("$adb" shell mktemp -d /data/local/tmp/hookbook-jni.XXXXXX)
case "$directory" in /data/local/tmp/hookbook-jni.??????) guest=$directory ;; *) exit 2 ;; esac
shell_uid=$("$adb" shell id -u)
printf 'Shell ART uid=%s\n' "$shell_uid"
shasum -a 256 libBookName.so libBookRegister.so
"$adb" push classes.dex libBookName.so libBookRegister.so "$guest/" >/dev/null
run_case() {
    output=$("$adb" shell dalvikvm -cp "$guest/classes.dex" org.hookbook.jnilab.Score "$guest/$1" 3)
    printf '%s %s\n' "$2" "$output"
    test "$output" = "score=$3 control=13"
}
run_case libBookName.so baseline 6
run_case libBookRegister.so registered 7
run_case libBookName.so restored 6

if test "${BOOK_JNI_APK:-0}" != 1 && test "${BOOK_JNI_LOADERS:-0}" != 1; then
    exit 0
fi

test -z "$("$adb" shell pm list packages "$package")"
mkdir -p app-classes app-dex lib/arm64-v8a assets
cp classes.dex assets/score.dex
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d app-classes \
    "$fixture/Score.java" "$fixture/MainActivity.java" "$fixture/DefiningLoaders.java"
cmp org/hookbook/jnilab/Score.class app-classes/org/hookbook/jnilab/Score.class
printf 'APK and separate DEX builds used byte-identical Score class inputs\n'
"$JAVA_HOME/bin/jar" --create --file app.jar -C app-classes .
"$build/d8" --min-api 28 --lib "$android" --output app-dex app.jar
cp app-dex/classes.dex classes.dex
cp libBookName.so libBookRegister.so lib/arm64-v8a/
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
zip -q base.apk classes.dex lib/arm64-v8a/*.so assets/score.dex
"$build/zipalign" -f 4 base.apk aligned.apk
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookJNIFixture -validity 30
"$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk
"$build/apksigner" verify lab.apk
for library in libBookName.so libBookRegister.so; do
    unzip -p lab.apk "lib/arm64-v8a/$library" > packaged.so
    cmp "$library" packaged.so
done
printf '\nAPK ART: signed fixture contains byte-identical native libraries\n'
"$adb" shell getenforce
"$adb" install --no-incremental lab.apk
installed=true

run_app() {
    printf 'phase=%s\n' "$1"
    "$adb" shell am force-stop "$package"
    tag="HookBookJni$(date +%s)$$$1"
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" \
        --ez registration "$2" --ez defining_loaders "${5:-false}" >/dev/null
    for _attempt in 1 2 3 4 5 6 7 8 9 10; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if grep -q "$tag: complete" log.txt; then break; fi
        sleep 1
    done
    if ! grep -q "$tag: complete" log.txt; then
        cat log.txt >&2
        exit 1
    fi
    grep "$tag:" log.txt | sed "s/$tag/HookBookJniLab/g"
    if test "${5:-false}" = true; then
        app_uid=$(sed -n "s/^.*$tag: same_binary_name=true distinct_classes=true app_definer=PathClassLoader second_definer=InMemoryDexClassLoader managed_controls=13,13 uid=\([0-9][0-9]*\)$/\1/p" log.txt)
        test -n "$app_uid"
        test "$app_uid" != "$shell_uid"
        grep -q "$tag: baseline app=6 second=6" log.txt
        grep -q "$tag: wrapped app=6 second=7" log.txt
        grep -q "$tag: restored app=6 second=6" log.txt
        grep -q "$tag: unregistered app=6 second=UnsatisfiedLinkError named_calls=7 wrapper_calls=1" log.txt
        return
    fi
    grep -q "$tag: score=$3 control=13 named_calls=1 wrapper_calls=$4" log.txt
    app_uid=$(sed -n "s/^.*$tag: score=.* uid=\([0-9][0-9]*\) class_loader=.*$/\1/p" log.txt)
    test -n "$app_uid"
    test "$app_uid" != "$shell_uid"
    grep -q "$tag: java_frame_lookup=app_class native_thread_lookup=app_class_missing bootstrap_control=found global_ref_call=13" log.txt
}
run_app baseline false 6 0
run_app registered true 7 1
run_app restored false 6 0
if test "${BOOK_JNI_LOADERS:-0}" = 1; then
    unzip -p lab.apk assets/score.dex > packaged-score.dex
    cmp assets/score.dex packaged-score.dex
    printf 'APK asset contains the same DEX used in shell ART\n'
    run_app defining_loaders false 0 0 true
fi
"$adb" uninstall "$package" >/dev/null
test -z "$("$adb" shell pm list packages "$package")"
installed=false
printf 'Fixture package removed\n'
