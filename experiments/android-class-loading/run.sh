#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to a JDK 21 installation}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
cd "$scratch"
adb=$ANDROID_HOME/platform-tools/adb
sdk=$ANDROID_HOME/platforms/android-35/android.jar
d8=$ANDROID_HOME/build-tools/35.0.1/d8
case "$ANDROID_SERIAL" in emulator-*) ;; *) exit 2 ;; esac
test "$("$adb" shell getprop ro.build.version.sdk)" = 35
test "$("$adb" shell getprop ro.product.cpu.abi)" = arm64-v8a
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | grep '\.art versionCode:'
"$JAVA_HOME/bin/javac" -version
printf 'Build tools 35.0.1; DEX minimum API 28\n'

mkdir -p main
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$sdk" -d main \
    "$fixture/Score.java" "$fixture/Main.java"
"$JAVA_HOME/bin/jar" --create --file main.jar -C main .
"$d8" --min-api 28 --lib "$sdk" --output main main.jar
cp main/classes.dex main.dex
for offset in 0 2; do
    mkdir "provider-$offset"
    cat > Provider.java <<JAVA
package org.hookbook.loaderlab;
public final class Provider implements Score {
    public int score(int input) { return input * 2 + $offset; }
}
JAVA
    "$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp main -d "provider-$offset" Provider.java
    "$d8" --min-api 28 --lib "$sdk" --classpath main.jar --output "provider-$offset" \
        "provider-$offset/org/hookbook/loaderlab/Provider.class"
    cp "provider-$offset/classes.dex" "provider-$offset.dex"
done
test "$(shasum -a 256 < provider-0.dex)" != "$(shasum -a 256 < provider-2.dex)"
shasum -a 256 provider-0.dex provider-2.dex

guest=$("$adb" shell mktemp -d /data/local/tmp/hookbook-loader.XXXXXX)
case "$guest" in /data/local/tmp/hookbook-loader.??????) ;; *) exit 2 ;; esac
cleanup() {
    "$adb" shell rm -f "$guest/main.dex" "$guest/provider-0.dex" "$guest/provider-2.dex" >/dev/null 2>&1 || :
    "$adb" shell rmdir "$guest" >/dev/null 2>&1 || :
    rm -rf "$scratch"
}
trap cleanup EXIT
"$adb" push main.dex provider-0.dex provider-2.dex "$guest/" >/dev/null
"$adb" shell dalvikvm -cp "$guest/main.dex" org.hookbook.loaderlab.Main \
    "$guest/provider-0.dex" "$guest/provider-2.dex"
