#!/bin/bash
# Seed an EMULATOR's SMS store. usage: seed.sh [-s SERIAL] [--count N] [--clear]   (CORPUS=file overrides)
# --clear alone only empties the store; --clear --count N (or --clear --seed) empties then seeds.
set -euo pipefail
DIR=$(cd "$(dirname "$0")" && pwd)
SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}
BT=$SDK/build-tools/36.1.0
JAR=$SDK/platforms/android-36/android.jar
PKG=dev.study.seeder
CORPUS=${CORPUS:-$DIR/../../corpus/messages.json}
SERIAL=${ANDROID_SERIAL:-} COUNT=0 CLEAR=false SEED=false
while [ $# -gt 0 ]; do
  case $1 in
    -s) SERIAL=$2; shift 2 ;;
    --count) COUNT=$2; SEED=true; shift 2 ;;
    --clear) CLEAR=true; shift ;;
    --seed) SEED=true; shift ;;
    *) sed -n '2,3p' "$0"; exit 2 ;;
  esac
done
$CLEAR || SEED=true

case $SERIAL in emulator-*) ;; *) echo "refusing: give -s emulator-NNNN (got '$SERIAL')" >&2; exit 1 ;; esac
adb() { "$SDK/platform-tools/adb" -s "$SERIAL" "$@"; }
qemu=$(adb shell 'getprop ro.kernel.qemu; getprop ro.boot.qemu' | tr -d '\r\n')
case $qemu in *1*) ;; *) echo "refusing: $SERIAL is not an emulator" >&2; exit 1 ;; esac
if $SEED; then [ -f "$CORPUS" ] || { echo "no corpus at $CORPUS" >&2; exit 1; }; fi

APK=$DIR/build/seeder.apk
if [ ! -f "$APK" ] || [ -n "$(find "$DIR/src" "$DIR/AndroidManifest.xml" -newer "$APK")" ]; then
  B=$DIR/build; rm -rf "$B/classes" "$B/dex"; mkdir -p "$B/classes" "$B/dex"
  javac -nowarn -source 8 -target 8 -classpath "$JAR" -d "$B/classes" "$DIR"/src/dev/study/seeder/*.java
  "$BT/d8" --min-api 24 --lib "$JAR" --output "$B/dex" "$B"/classes/dev/study/seeder/*.class
  "$BT/aapt2" link -I "$JAR" --manifest "$DIR/AndroidManifest.xml" -o "$B/unsigned.apk"
  (cd "$B/dex" && zip -q ../unsigned.apk classes.dex)
  "$BT/zipalign" -f 4 "$B/unsigned.apk" "$B/aligned.apk"
  [ -f "$B/test.keystore" ] || keytool -genkeypair -keystore "$B/test.keystore" -storepass android -keypass android \
    -alias t -keyalg RSA -validity 10000 -dname CN=test >/dev/null 2>&1
  "$BT/apksigner" sign --ks "$B/test.keystore" --ks-pass pass:android --out "$APK" "$B/aligned.apk"
fi
adb install -r -g "$APK" >/dev/null

# API 36 prints other lines (fallback_enabled=...) between name= and holders=, so scan the whole role block.
holder() { adb shell dumpsys role | tr -d '\r' | awk '/name=android.app.role.SMS$/{f=1;next} f&&/name=/{exit} f&&sub(/.*holders=/,""){print;exit}'; }
PREV=$(holder)
[ "$PREV" = "$PKG" ] && PREV=   # left over from an interrupted run
restore() {
  if [ -n "$PREV" ]; then adb shell cmd role add-role-holder android.app.role.SMS "$PREV"
  else adb shell cmd role remove-role-holder android.app.role.SMS $PKG; fi
  echo "SMS role restored to: $(holder)"
}
trap restore EXIT
adb shell cmd role add-role-holder android.app.role.SMS $PKG
[ "$(holder)" = "$PKG" ] || { echo "could not take the SMS role" >&2; exit 1; }

adb shell am force-stop $PKG
adb shell "run-as $PKG sh -c 'mkdir -p files; rm -f files/result.txt files/messages.json'"
if $SEED; then adb shell "run-as $PKG sh -c 'cat > files/messages.json'" < "$CORPUS"; fi
SECONDS=0
adb shell am start -n $PKG/.Main --ei count "$COUNT" --ez clear $CLEAR >/dev/null
until RESULT=$(adb shell "run-as $PKG cat files/result.txt 2>/dev/null" | tr -d '\r') && [ -n "$RESULT" ]; do
  [ $SECONDS -lt 3600 ] || { echo "timed out" >&2; exit 1; }
  sleep 1
done
echo "$RESULT (wall ${SECONDS}s)"
echo "rows in content://sms: $(adb shell content query --uri content://sms --projection _id | grep -c '^Row:' || true)"
case $RESULT in OK*) ;; *) exit 1 ;; esac
