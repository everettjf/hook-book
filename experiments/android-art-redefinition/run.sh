#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a JDK with Java 8 cross-compilation support}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
build=$ANDROID_HOME/build-tools/35.0.1
d8=$build/d8
android=$ANDROID_HOME/platforms/android-35/android.jar
ndk=$ANDROID_HOME/ndk/29.0.14206865
clang=$(find "$ndk/toolchains/llvm/prebuilt" -name aarch64-linux-android28-clang -print -quit)
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.redeflab
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
test -z "$("$adb" shell pm list packages "$package")"
cd "$scratch"
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | grep '\.art versionCode:'
"$ANDROID_HOME/emulator/emulator" -version 2>/dev/null | head -1
printf 'Build tools 35.0.1; NDK 29.0.14206865; DEX minimum API 28\n'
"$JAVA_HOME/bin/javac" -version
"$clang" --version
mkdir -p classes dex include assets lib/arm64-v8a
cp "$JAVA_HOME/include/jvmti.h" include/
"$clang" -std=c11 -O2 -shared -fPIC -Wall -Wextra -Werror -Iinclude \
    "$fixture/agent.c" -o lib/arm64-v8a/libbookredef.so

write_score() {
    cat > Score.java <<JAVA
package org.hookbook.redeflab;
final class Score {
    static int value(int input) { return input * 2 + $1; }
    static int sibling(int input) { return input + 10; }
    static int active(int input) {
        MainActivity.reachGate();
        return input * 2 + $1;
    }
}
JAVA
}
write_score 0
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d classes \
    "$fixture/MainActivity.java" Score.java
"$JAVA_HOME/bin/jar" --create --file app.jar -C classes .
"$d8" --min-api 28 --lib "$android" --output dex app.jar
mkdir original replacement
"$d8" --min-api 28 --lib "$android" --classpath app.jar --output original \
    classes/org/hookbook/redeflab/Score.class
write_score 1
mkdir updated
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android:classes" -d updated Score.java
"$d8" --min-api 28 --lib "$android" --classpath app.jar --output replacement \
    updated/org/hookbook/redeflab/Score.class
cp original/classes.dex assets/original.dex
cp replacement/classes.dex assets/replacement.dex
shasum -a 256 assets/original.dex assets/replacement.dex

cp dex/classes.dex .
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookRedefFixture -validity 30

build_apk() {
    "$build/aapt2" link -o "$1-base.apk" -I "$android" --manifest "$2"
    zip -q "$1-base.apk" classes.dex assets/original.dex assets/replacement.dex lib/arm64-v8a/libbookredef.so
    "$build/zipalign" -f 4 "$1-base.apk" "$1-aligned.apk"
    "$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest \
        --out "$1.apk" "$1-aligned.apk"
}

build_apk debug "$fixture/AndroidManifest.xml"
"$adb" install --no-incremental debug.apk
trap '"$adb" uninstall "$package" >/dev/null 2>&1 || :; rm -rf "$scratch"' EXIT
run_case() {
    tag="HookBookRedef$(date +%s)$$$1"
    "$adb" shell am start -W -n "$package/.MainActivity" --es tag "$tag" >/dev/null
    for attempt in 1 2 3 4 5 6 7 8 9 10 11 12; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if grep -q "$tag: complete" log.txt; then break; fi
        sleep 1
    done
    if ! grep -q "$tag: complete" log.txt; then
        cat log.txt >&2
        exit 1
    fi
    grep "$tag:" log.txt | sed "s/$tag/HookBookRedefLab/g"
    case "$1" in
        release) results="baseline=6 base_odex_executable_before_agent=true agent_attach=denied control_after_denial=6" ;;
        debug*) results="baseline=6 base_odex_executable_before_agent=false replacement=7 sibling=13 old_frame=6 new_frame=7 restored=6 restored_frame=6 same_class_and_loader=true" ;;
        *) results="baseline=6 replacement=7 sibling=13 old_frame=6 new_frame=7 restored=6 restored_frame=6 same_class_and_loader=true" ;;
    esac
    for result in $results; do
        grep -q "$tag: $result" log.txt
    done
}

compile_case() {
    "$adb" shell am force-stop "$package"
    printf '\n%s: requested compiler filter %s\n' "$1" "$2"
    "$adb" shell pm compile -m "$2" -f -v "$package" > compile.txt
    sed -E -e '/^Job running\./d' -e 's#dexContainerFile=[^,]+#dexContainerFile=<fixture-apk>#' compile.txt
    grep -Eq "abi=arm64-v8a, actualCompilerFilter=$3, status=PERFORMED" compile.txt
}

if test "${BOOK_ART_FILTERS:-0}" = 1; then
    compile_case "Debuggable APK" verify verify
    run_case debugverify
    compile_case "Debuggable APK" speed verify
    run_case debugspeed

    "$adb" uninstall "$package" >/dev/null
    sed 's/android:debuggable="true"/android:debuggable="false"/' \
        "$fixture/AndroidManifest.xml" > ReleaseManifest.xml
    build_apk release ReleaseManifest.xml
    unzip -p debug.apk classes.dex > debug.dex
    unzip -p release.apk classes.dex > release.dex
    cmp debug.dex release.dex
    printf 'Both APKs contain identical classes.dex: '
    shasum -a 256 classes.dex
    "$adb" install --no-incremental release.apk
    compile_case "Non-debuggable APK" speed speed
    apk_path=$("$adb" shell pm path "$package" | sed -n 's/^package://p')
    case "$apk_path" in /data/app/*/base.apk) ;; *) exit 1 ;; esac
    artifact="${apk_path%/base.apk}/oat/arm64/base.odex"
    "$adb" shell oatdump --oat-file="$artifact" --dex-file="$apk_path" \
        --no-disassemble --class-filter=Score > oat.txt
    awk '
        /int org\.hookbook\.redeflab\.Score\.(active|sibling|value)\(int\)/ {
            method = $0
        }
        method && /^[[:space:]]+CODE:/ {
            if ($0 ~ /size=[1-9][0-9]*/) {
                print method
                print
                compiled++
            }
            method = ""
        }
        END { if (compiled != 3) exit 1 }
    ' oat.txt
    run_case release
else
    run_case default
fi

"$adb" uninstall "$package" >/dev/null
test -z "$("$adb" shell pm list packages "$package")"
trap 'rm -rf "$scratch"' EXIT
printf 'Fixture package removed\n'
