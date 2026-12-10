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
package=org.hookbook.tracelab
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
cd "$scratch"
printf 'SDK=35 ABI=arm64-v8a build-tools=35.0.1\n'
"$adb" shell getprop ro.build.fingerprint
"$JAVA_HOME/bin/javac" -version

mkdir -p classes dex
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes "$fixture/MainActivity.java"
"$build/d8" --min-api 29 --lib "$android" --output dex classes/org/hookbook/tracelab/MainActivity.class
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
cp dex/classes.dex .
zip -q base.apk classes.dex
"$build/zipalign" -f 4 base.apk aligned.apk
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookTraceFixture -validity 30
"$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk

"$adb" install --no-incremental lab.apk
tracing=false
cleanup() {
    if "$tracing"; then
        "$adb" shell atrace --async_stop >/dev/null 2>&1 || :
    fi
    "$adb" uninstall "$package" >/dev/null 2>&1 || :
    rm -rf "$scratch"
}
trap cleanup EXIT
run_case() {
    tag="HookBookTrace$(date +%s)$$$1"
    "$adb" shell am force-stop "$package"
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" >/dev/null
    for attempt in 1 2 3 4 5; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if grep -q "$tag: enabled=" log.txt; then break; fi
        sleep 1
    done
    grep "$tag: enabled=" log.txt | sed "s/$tag/$1/g"
    grep -q "$tag: enabled=$2 result=6 control=8" log.txt
}
run_case baseline false
set --
if test "${BOOK_TRACE_SCHED:-0}" = 1; then
    "$adb" shell uname -srm
    "$adb" shell getenforce
    "$adb" shell atrace --list_categories | grep -F 'sched -'
    set -- sched
fi
"$adb" shell atrace --async_start -a "$package" "$@" > start.txt
tracing=true
run_case traced true
traced_pid=$(awk -v tag="$tag:" '$6 == tag { print $3; exit }' log.txt)
case "$traced_pid" in ''|*[!0-9]*) exit 3 ;; esac
"$adb" shell atrace --async_stop > trace.txt
tracing=false
grep -F "tracing_mark_write: B|$traced_pid|HookBookOwnedMarker" trace.txt
if test "${BOOK_TRACE_SCHED:-0}" = 1; then
    awk -v pid="$traced_pid" '
        /sched_switch:/ && $0 ~ ("(prev|next)_pid=" pid "([[:space:]]|$)") {
            print
            found=1
            exit
        }
        END { if (!found) exit 1 }
    ' trace.txt
fi
run_case restored false
