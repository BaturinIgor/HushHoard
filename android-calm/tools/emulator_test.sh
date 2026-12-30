#!/bin/bash
# On a running emulator: install, play level 1, close, update to v2, check that progress stayed.
set -euE
REAL=$(command -v adb); adb(){ timeout 100 "$REAL" "$@"; }; PS4='+$(date +%T) '; set -x
mkdir -p shots; P=com.dawnwell.hushhoard.calm
shot(){ adb exec-out screencap -p > shots/$1.png; }
saved(){ adb shell "su 0 cat /data/data/$P/shared_prefs/calm.xml" 2>/dev/null || true; }
trap 'echo "failed at line $LINENO"; shot fail; adb logcat -d > shots/logcat.txt; saved | head -c 1500; grep -iE "chromium|AndroidRuntime|dawnwell|webview" shots/logcat.txt | tail -90' ERR
adb root || true; sleep 3; adb wait-for-device
adb shell svc wifi disable; adb shell svc data disable
adb logcat -c || true; adb install --no-streaming v1.apk || adb install v1.apk
adb shell am start -W -n $P/.MainActivity; sleep 12; shot 1_start
saved | tee shots/save1.txt | grep -q 'lvl&quot;:1'
python3 android-calm/tools/emulator_play.py; sleep 4; shot 2_win
saved | tee shots/save2.txt | grep -q 'lvl&quot;:2'
adb shell dumpsys media.audio_flinger > shots/audio.txt || true
adb shell dumpsys audio | grep -A3 "$P" > shots/players.txt || true
adb shell input keyevent 4; sleep 2; shot 3_after_back
adb shell am force-stop $P; adb install --no-streaming -r v2.apk || adb install -r v2.apk
adb shell am start -W -n $P/.MainActivity; sleep 8; shot 4_after_update
saved | grep -q 'lvl&quot;:2'
adb shell dumpsys package $P | grep -q versionName=1.1
adb shell pidof $P
adb logcat -d > shots/logcat.txt
if grep -E "FATAL EXCEPTION|Uncaught" shots/logcat.txt; then exit 1; fi
echo EMULATOR OK
