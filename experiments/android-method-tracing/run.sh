#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a JDK 21 installation}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.methodtrace
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
cd "$scratch"
printf 'SDK=35 ABI=arm64-v8a build-tools=35.0.1\n'
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | rg '\.art versionCode:'
"$ANDROID_HOME/emulator/emulator" -version | sed -n '1p'
"$JAVA_HOME/bin/javac" -version

mkdir -p classes dex
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes "$fixture/MainActivity.java"
"$build/d8" --min-api 29 --lib "$android" --output dex classes/org/hookbook/methodtrace/MainActivity.class
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
cp dex/classes.dex .
zip -q base.apk classes.dex
"$build/zipalign" -f 4 base.apk aligned.apk
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookMethodTrace -validity 30
"$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk

installed=false
cleanup() {
    if "$installed"; then
        "$adb" uninstall "$package" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
"$adb" install --no-incremental lab.apk
installed=true
tag="HookBookMethodTrace$(date +%s)$$"
"$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" >/dev/null
for attempt in 1 2 3 4 5; do
    "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
    if rg -q "$tag: pid=" log.txt; then break; fi
    sleep 1
done
line=$(rg "$tag: pid=[0-9]+ baseline=6 observed=6 original_exception=true restored=6" log.txt)
reported_pid=$(printf '%s\n' "$line" | sed -E 's/.* pid=([0-9]+) baseline=.*/\1/')
log_pid=$(printf '%s\n' "$line" | awk '{ print $3 }')
test "$log_pid" = "$reported_pid"
printf '%s\n' "$line" | sed "s/$tag/HookBookMethodTrace/"
"$adb" exec-out run-as "$package" cat files/book-method.trace > book-method.trace
python3 "$fixture/check.py" book-method.trace "$reported_pid"
"$adb" uninstall "$package"
test -z "$("$adb" shell pm list packages "$package")"
installed=false
printf 'Fixture package absent after run\n'
