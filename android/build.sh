#!/usr/bin/env bash
# Text While You Drive Legally — Android build (command-line, no Gradle).
#
# The toolchain lives OUTSIDE the repo so the repo stays clean:
#   JDK 17            (java/javac/keytool on PATH, or $JAVA_HOME)
#   Android SDK       $ANDROID_SDK_ROOT (default ~/tools/android-sdk)
#                     with platforms;android-34 and build-tools;34.0.0
# The engine asset is copied FRESH from the iOS bundle on every build
# and hash-checked against it — the Android app can never ship a
# drifted engine. The Node harness runs against that same file first;
# the build stops if either check fails.
#
# Output: dist/text-while-you-drive.apk (signed with the project's own
# key in signing/, generated on first build — see signing/README).
set -euo pipefail
cd "$(dirname "$0")"

SDK="${ANDROID_SDK_ROOT:-$HOME/tools/android-sdk}"
BT="$SDK/build-tools/34.0.0"
PLATFORM="$SDK/platforms/android-34/android.jar"
APP=app/src/main
OUT=build
DIST=dist
mkdir -p "$OUT/gen" "$OUT/classes" "$OUT/dex" "$DIST"

echo "== 1. Engine: copy the exact bundled file + harness it =="
cp ../ios/App/App/DrivingEngine.js "$APP/assets/DrivingEngine.js"
IOS_MD5=$(md5sum ../ios/App/App/DrivingEngine.js | awk '{print $1}')
AST_MD5=$(md5sum "$APP/assets/DrivingEngine.js" | awk '{print $1}')
[ "$IOS_MD5" = "$AST_MD5" ] || { echo "ENGINE DRIFT: asset != iOS bundle"; exit 1; }
(cd .. && node harness-driving.js)

echo "== 2. Rhino harness: the same engine under the Android JS runtime =="
mkdir -p "$OUT/tools-classes"
javac -encoding UTF-8 -cp libs/rhino-1.7.15.jar -d "$OUT/tools-classes" tools/RhinoHarness.java \
  "$APP/java/com/victoryontherock/textwhileyoudrive/EngineBridge.java"
java -cp "libs/rhino-1.7.15.jar:$OUT/tools-classes" RhinoHarness "$APP/assets/DrivingEngine.js"

echo "== 3. Resources + manifest =="
"$BT/aapt2" compile --dir "$APP/res" -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/app-unsigned.apk" \
  -I "$PLATFORM" \
  --manifest "$APP/AndroidManifest.xml" \
  --java "$OUT/gen" \
  --min-sdk-version 26 --target-sdk-version 34 \
  --version-code 2 --version-name 1.0 \
  "$OUT/res.zip" -A "$APP/assets"

echo "== 4. Compile =="
find "$APP/java" "$OUT/gen" -name '*.java' > "$OUT/sources.txt"
javac -encoding UTF-8 -source 8 -target 8 \
  -cp "$PLATFORM:libs/rhino-1.7.15.jar" -d "$OUT/classes" @"$OUT/sources.txt"

echo "== 5. Dex (app + Rhino) =="
"$BT/d8" --min-api 26 --output "$OUT/dex" \
  $(find "$OUT/classes" -name '*.class') libs/rhino-1.7.15.jar

echo "== 6. Package, align, sign =="
cp "$OUT/app-unsigned.apk" "$OUT/app-pkg.apk"
(cd "$OUT/dex" && zip -q "../app-pkg.apk" classes.dex)
"$BT/zipalign" -f 4 "$OUT/app-pkg.apk" "$OUT/app-aligned.apk"
if [ ! -f signing/twd.keystore ]; then
  mkdir -p signing
  PW=$(head -c 24 /dev/urandom | base64 | tr -d '/+=' | head -c 24)
  echo "$PW" > signing/keystore-password.txt
  keytool -J-Djava.security.egd=file:/dev/urandom -genkeypair -keystore signing/twd.keystore -alias twd \
    -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$PW" -keypass "$PW" \
    -dname "CN=Victory on the Rock, O=Victory on the Rock, C=CA" </dev/null
  echo "Generated signing/twd.keystore (password in signing/keystore-password.txt — NOT in git)."
fi
PW=$(cat signing/keystore-password.txt)
"$BT/apksigner" sign --ks signing/twd.keystore --ks-key-alias twd \
  --ks-pass "pass:$PW" --key-pass "pass:$PW" \
  --out "$DIST/text-while-you-drive.apk" "$OUT/app-aligned.apk"
"$BT/apksigner" verify --print-certs "$DIST/text-while-you-drive.apk" | head -3
echo "BUILT: $DIST/text-while-you-drive.apk"
