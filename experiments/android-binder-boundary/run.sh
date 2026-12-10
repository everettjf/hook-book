#!/bin/sh
set -eu
lifecycle=${BOOK_BINDER_LIFECYCLE:-0}
effects=${BOOK_BINDER_EFFECTS:-0}
case "$lifecycle:$effects:${BOOK_BINDER_TRACE:-0}" in
    0:0:0|0:0:1|1:0:0|0:1:0) ;;
    *) printf 'Select dispatch, dispatch with tracing, lifecycle, or side effects.\n' >&2; exit 2 ;;
esac
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a JDK installation with Java 8 cross-compilation support}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.binderlab
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
cd "$scratch"
printf 'SDK=35 ABI=arm64-v8a build-tools=35.0.1\n'
"$adb" shell getprop ro.build.fingerprint
"$JAVA_HOME/bin/javac" -version
"$ANDROID_HOME/emulator/emulator" -version 2>/dev/null | head -1
if test "$effects" = 1; then
    "$adb" shell uname -srm
    printf 'adb_shell_uid=%s selinux=%s\n' "$("$adb" shell id -u)" "$("$adb" shell getenforce)"
fi

mkdir -p generated/org/hookbook/binderlab classes dex
cp "$fixture/IScore.aidl" generated/org/hookbook/binderlab/
"$build/aidl" generated/org/hookbook/binderlab/IScore.aidl
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes \
    generated/org/hookbook/binderlab/IScore.java "$fixture/MainActivity.java" \
    "$fixture/ScoreService.java" "$fixture/BinderLifecycle.java"
"$JAVA_HOME/bin/jar" --create --file classes.jar -C classes .
"$build/d8" --min-api 28 --lib "$android" --output dex classes.jar
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
cp dex/classes.dex .
zip -q base.apk classes.dex
"$build/zipalign" -f 4 base.apk aligned.apk
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookBinderFixture -validity 30
"$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk

"$adb" install --no-incremental lab.apk
tracing=false
installed=true
cleanup() {
    if "$tracing"; then
        "$adb" shell atrace --async_stop >/dev/null 2>&1 || :
    fi
    if "$installed"; then
        "$adb" uninstall "$package" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
if test "${BOOK_BINDER_TRACE:-0}" = 1; then
    "$adb" shell uname -srm
    "$adb" shell getenforce
    "$adb" shell atrace --list_categories | grep -F 'binder_driver -'
    "$adb" shell atrace --async_start -b 4096 binder_driver > trace-start.txt
    tracing=true
fi
tag="HookBookBinder$(date +%s)$$"
if test "$effects" = 1; then
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" --ez effects true
    max_attempts=55
elif test "$lifecycle" = 1; then
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" --ez lifecycle true
    max_attempts=45
else
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag"
    max_attempts=12
fi
attempt=0
while test "$attempt" -lt "$max_attempts"; do
    attempt=$((attempt + 1))
    "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
    if grep -q "$tag: complete" log.txt; then break; fi
    sleep 1
done
grep "$tag:" log.txt | sed "s/$tag/HookBookBinderLab/g"
if ! grep -q "$tag: complete" log.txt; then
    cat log.txt >&2
    exit 1
fi
if test "$effects" = 1; then
    grep -Eq 'effects baseline request=101 reply=202 persisted=202 worker=[0-9]+' log.txt
    grep -Eq 'worker request=102 checkpoint=before_write pid=[0-9]+' log.txt
    grep -Eq 'worker request=103 checkpoint=write_confirmed pid=[0-9]+' log.txt
    grep -Eq 'effects request=102 reply=DeadObjectException worker=[0-9]+' log.txt
    grep -Eq 'effects request=103 reply=DeadObjectException worker=[0-9]+' log.txt
    grep -Eq 'effects request=102 persisted=0 replacementWorker=[0-9]+ deathRecipient=true' log.txt
    grep -Eq 'effects request=103 persisted=206 replacementWorker=[0-9]+ deathRecipient=true' log.txt
    grep -q 'effects recovery baseline=202 before_write=0 after_write=206 score=6' log.txt
    grep -q "$tag: complete after checking persisted effects and unbinding" log.txt
elif test "$lifecycle" = 1; then
    grep -Eq 'lifecycle baseline=6 control=13 .* removedRegistration=true' log.txt
    grep -q 'lifecycle deathRecipient=true serviceDisconnected=true originalPing=false originalCall=DeadObjectException' log.txt
    grep -Eq 'lifecycle recovered=6 control=13 .* distinctProxy=true staleCall=DeadObjectException removedCalls=0' log.txt
    grep -q "$tag: complete after unbinding replacement service" log.txt
else
    grep -Eq 'local result=6 control=13 .* localInterface=true methods=1 scoreTransactions=0' log.txt
    grep -Eq 'remote result=6 control=13 .* localInterface=false methods=1 scoreTransactions=1' log.txt
    grep -Eq 'local oneway .* returnedBeforeRelease=false completedBeforeRelease=false completedAfterRelease=true .* stubTransactions=0 oneWayFlag=0' log.txt
    grep -Eq 'remote oneway .* returnedBeforeRelease=true completedBeforeRelease=false completedAfterRelease=true .* stubTransactions=1 oneWayFlag=1' log.txt
    grep -q "$tag: complete after unbinding both services" log.txt
fi
if "$tracing"; then
    "$adb" shell atrace --async_stop > binder-trace.txt
    tracing=false
    python3 "$fixture/correlate.py" log.txt binder-trace.txt "$tag"
fi
"$adb" uninstall "$package" > cleanup.txt
test -z "$("$adb" shell pm list packages "$package")"
installed=false
printf 'Fixture package removed\n'
