#!/bin/sh
set -eu
: "${ANDROID_HOME:?Set ANDROID_HOME}"
: "${JAVA_HOME:?Set JAVA_HOME to JDK 25 or a compatible JDK with the Class-File API}"
: "${ANDROID_SERIAL:?Set ANDROID_SERIAL to a dedicated API 35 arm64 emulator}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
scratch=$(mktemp -d)
adb=$ANDROID_HOME/platform-tools/adb
package=org.hookbook.dexbuild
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
"$adb" shell getprop ro.build.fingerprint
"$adb" shell pm list packages --apex-only --show-versioncode | grep '\.art versionCode:'
printf 'ABI=arm64-v8a targetSdk=35 dexMinimum=28 build-tools=35.0.1\n'
"$JAVA_HOME/bin/javac" -version
build=$ANDROID_HOME/build-tools/35.0.1
android=$ANDROID_HOME/platforms/android-35/android.jar
cd "$scratch"
mkdir -p original host dex-original dex-transformed
"$JAVA_HOME/bin/javac" --release 8 -Xlint:-options -cp "$android" -d original \
    "$fixture/MainActivity.java" "$fixture/Score.java"
cp -R original transformed
"$JAVA_HOME/bin/javac" -d host "$fixture/Rewrite.java"
relative=org/hookbook/dexbuild/Score.class
"$JAVA_HOME/bin/java" -cp host Rewrite "original/$relative" "transformed/$relative"
cmp original/org/hookbook/dexbuild/MainActivity.class transformed/org/hookbook/dexbuild/MainActivity.class
shasum -a 256 "original/$relative" "transformed/$relative"
for variant in original transformed; do
    "$JAVA_HOME/bin/jar" --create --file "$variant.jar" -C "$variant" .
    "$build/d8" --min-api 28 --lib "$android" --output "dex-$variant" "$variant.jar"
    "$build/dexdump" -d "dex-$variant/classes.dex" > "$variant.dexdump"
    printf '\nDEX variant=%s\n' "$variant"
    awk '
        /Class descriptor/ { score = /Lorg\/hookbook\/dexbuild\/Score;/; selected = 0 }
        score && /^[[:space:]]+name[[:space:]]*:/ {
            selected = /\047(sibling|value)\047/
            if (selected) print
        }
        selected && /[[:space:]](add-int|mul-int|shl-int|return)[^[:space:]]*/ {
            sub(/[[:blank:]]+$/, ""); print
        }
    ' "$variant.dexdump" > "$variant.methods"
    cat "$variant.methods"
done
for variant in original transformed; do
    sed -n '/name.*value/,$p' "$variant.methods" > "$variant.value"
done
if grep -q 'add-int' original.value; then exit 1; fi
grep -q 'add-int/lit8.*#int 1 ' transformed.value
shasum -a 256 dex-original/classes.dex dex-transformed/classes.dex
"$build/aapt2" link -o base.apk -I "$android" --manifest "$fixture/AndroidManifest.xml"
"$JAVA_HOME/bin/keytool" -genkeypair -keystore fixture.jks -storepass hookbooktest \
    -keypass hookbooktest -alias fixture -keyalg RSA -dname CN=HookBookDexFixture -validity 30
for variant in original transformed; do
    cp "dex-$variant/classes.dex" .
    cp base.apk candidate.apk
    zip -q candidate.apk classes.dex
    "$build/zipalign" -f 4 candidate.apk aligned.apk
    "$build/apksigner" sign --ks fixture.jks --ks-pass pass:hookbooktest \
        --out "$variant.apk" aligned.apk
    "$build/apksigner" verify --print-certs "$variant.apk" > "$variant.cert"
    printf 'APK variant=%s ' "$variant"
    grep 'certificate SHA-256 digest:' "$variant.cert"
done
cmp original.cert transformed.cert

run_case() {
    phase=$1
    variant=$2
    expected=$3
    printf '\nphase=%s\n' "$phase"
    "$adb" install --no-incremental "$variant.apk"
    installed=true
    tag="BookDex$phase$$"
    "$adb" shell am start -W -n "$package/.MainActivity" --ei input 3 --es tag "$tag" >/dev/null
    for attempt in 1 2 3 4 5 6 7 8; do
        "$adb" logcat -d -s "$tag:I" AndroidRuntime:E > log.txt
        if grep -q "$tag: input=" log.txt; then break; fi
        sleep 1
    done
    grep "$tag:" log.txt | sed "s/$tag/HookBookStaticDex/g"
    grep -q "$tag: input=3 score=$expected sibling=13" log.txt
    "$adb" uninstall "$package" >/dev/null
    test -z "$("$adb" shell pm list packages "$package")"
    installed=false
}
run_case baseline original 6
run_case changed transformed 7
run_case restored original 6
printf 'Fixture package removed after all three runs\n'
