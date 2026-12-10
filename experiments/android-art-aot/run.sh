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
package=org.hookbook.artprofile
guest=
installed=false
cleanup() {
    if "$installed"; then
        "$adb" uninstall "$package" >/dev/null 2>&1 || :
    fi
    if test -n "$guest"; then
        "$adb" shell rm -f "$guest/perf.data" >/dev/null 2>&1 || :
        "$adb" shell rmdir "$guest" >/dev/null 2>&1 || :
    fi
    rm -rf "$scratch"
}
trap cleanup EXIT
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
test "$("$adb" shell id -u)" = 2000
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | grep '\.art versionCode:'
"$adb" shell uname -srm
printf 'adb_shell_uid=2000 selinux=%s\n' "$("$adb" shell getenforce)"
"$adb" shell simpleperf --version 2>&1 | sed -n '/Simpleperf version/p'
"$ANDROID_HOME/emulator/emulator" -version 2>/dev/null | head -1
printf 'SDK=35 build-tools=35.0.1 profileable_shell=true\n'
"$JAVA_HOME/bin/javac" -version

cd "$scratch"
mkdir classes dex
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes "$fixture/SampleActivity.java"
"$JAVA_HOME/bin/jar" --create --file app.jar -C classes .
"$build/d8" --min-api 29 --lib "$android" --output dex app.jar
cp dex/classes.dex .
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
zip -q base.apk classes.dex
"$build/zipalign" -f 4 base.apk aligned.apk
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookARTProfile -validity 30
"$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest --out lab.apk aligned.apk
"$build/apksigner" verify lab.apk
shasum -a 256 lab.apk
"$adb" install --no-incremental lab.apk
installed=true
directory=$("$adb" shell mktemp -d /data/local/tmp/hookbook-aot.XXXXXX)
case "$directory" in /data/local/tmp/hookbook-aot.??????) guest=$directory ;; *) exit 2 ;; esac

for filter in speed verify; do
    "$adb" shell am force-stop "$package"
    "$adb" shell pm compile -m "$filter" -f -v "$package" > "$filter.compile"
    grep -Eq "actualCompilerFilter=$filter, status=PERFORMED" "$filter.compile"
    printf 'effective_filter=%s\n' "$filter"
    tag="HookBookAot$(date +%s)$$$filter"
    "$adb" shell am start -W -n "$package/.SampleActivity" --es tag "$tag" >/dev/null
    for _attempt in 1 2 3 4 5 6 7 8 9 10; do
        "$adb" logcat -d -s "$tag:I" > "$filter.log"
        if grep -q "$tag: ready " "$filter.log"; then break; fi
        sleep 1
    done
    tid=$(sed -n "s/^.*$tag: ready pid=[0-9][0-9]* tid=\([0-9][0-9]*\) debuggable=false$/\1/p" "$filter.log")
    test -n "$tid"
    "$adb" shell simpleperf record --app "$package" -e cpu-clock:u -f 500 --duration 2 \
        --no-inherit -o "$guest/perf.data" 2>&1
    "$adb" shell simpleperf report -i "$guest/perf.data" --tids "$tid" --raw-period -n \
        --sort tid,dso,symbol > "$filter.report"
    awk -v tid="$tid" '
        /^Samples: [1-9][0-9]*$/ { print "worker_samples=" $2 }
        $3 == tid && $2 > 0 && /org[.]hookbook[.]artprofile[.]SampleActivity[.]sampleScore$/ {
            count = $2
            sub(/^[[:space:]]*[0-9]+[[:space:]]+[0-9]+[[:space:]]+[0-9]+[[:space:]]+/, "")
            sub(/\/data\/app\/[^[:space:]]+\/oat\/arm64\/base[.]odex/, "<fixture>/oat/arm64/base.odex")
            print "method_samples=" count " tid=" tid " " $0
            found++
        }
        END { if (!found) exit 1 }
    ' "$filter.report"
    for _attempt in 1 2 3 4 5 6 7 8 9 10; do
        "$adb" logcat -d -s "$tag:I" > "$filter.log"
        if grep -q "$tag: complete score=8355840 exercised=true" "$filter.log"; then break; fi
        sleep 1
    done
    grep -q "$tag: complete score=8355840 exercised=true" "$filter.log"
    grep "$tag:" "$filter.log" | sed "s/$tag/HookBookAotLab/g"
    case "$filter" in
        speed) grep -Eq 'base\.odex.*SampleActivity.*sampleScore' "$filter.report" ;;
        verify)
            grep -Eq '\[JIT app cache\].*SampleActivity.*sampleScore' "$filter.report"
            if grep -Eq 'base\.odex.*SampleActivity.*sampleScore' "$filter.report"; then
                printf 'Unexpected AOT samples for the verify case\n' >&2
                exit 1
            fi
            ;;
    esac
done

"$adb" uninstall "$package" >/dev/null
test -z "$("$adb" shell pm list packages "$package")"
installed=false
"$adb" shell rm -f "$guest/perf.data"
"$adb" shell rmdir "$guest"
guest=
printf 'Fixture package and sampling file removed\n'
