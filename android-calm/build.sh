#!/bin/bash
# Builds the APK without Gradle, from Ubuntu packages only:
#   apt-get install -y aapt apksigner zipalign libandroid-23-java dalvik-exchange default-jdk-headless
# Usage: KEYSTORE=file KEYPASS=password ./build.sh out.apk [versionCode] [versionName]
# The real key is NOT in this public repo. Updates install over the old game only with the same key.
set -euo pipefail
OUT=$(realpath -m "${1:?out.apk}"); cd "$(dirname "$0")"
CODE=${2:-1}; NAME=${3:-1.0}
JAR=/usr/lib/android-sdk/platforms/android-23/android.jar
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; mkdir -p "$W/gen" "$W/cls"
aapt package -f -m -M AndroidManifest.xml -S res -A web -I $JAR -J "$W/gen" -F "$W/a.apk" -0 ogg -0 arsc -0 png -0 jpg \
  --min-sdk-version 23 --target-sdk-version 35 --version-code "$CODE" --version-name "$NAME"
javac -nowarn -source 8 -target 8 -bootclasspath $JAR -d "$W/cls" $(find java "$W/gen" -name '*.java') 2>&1 | grep -v "warning\|Picked up\|Note:" || true
[ -f "$W/cls/com/dawnwell/hushhoard/calm/MainActivity.class" ]
dalvik-exchange --dex --min-sdk-version=23 --output="$W/classes.dex" "$W/cls"
(cd "$W" && aapt add a.apk classes.dex >/dev/null)
zipalign -f -p 4 "$W/a.apk" "$W/b.apk"
apksigner sign --ks "${KEYSTORE:?}" --ks-pass "env:KEYPASS" --min-sdk-version 23 --out "$OUT" "$W/b.apk"
rm -f "$OUT.idsig"; apksigner verify --min-sdk-version 23 "$OUT"; ls -la "$OUT"
