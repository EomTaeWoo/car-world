#!/usr/bin/env bash
# 가상 기기(또는 USB로 연결한 폰)에서 앱을 켜 보고 기본 동작을 확인한다.
#   tools/check_android.sh <APK> <화면을 담을 폴더>
# 보는 것: 설치와 시작, 시작 의식에서 고른 색의 저장, 강제로 끈 뒤 다시 켜기, 화면 꺼짐 방지, 소리, 뒤로 가기, 홈으로 나갔다 오기
# 디버그 APK만 된다(앱 안의 저장 파일을 읽는다). 앱의 저장을 지우고 시작한다.
set -uo pipefail
apk=$1 out=$2 app=com.eomtaewoo.carworld bad=0
mkdir -p "$out"
ok() { if [ "$1" = 0 ]; then echo "PASS $2"; else echo "FAIL $2"; bad=$((bad + 1)); fi; }
shot() { adb exec-out screencap -p > "$out/$1.png"; }
alive() { [ -n "$(adb shell pidof $app)" ]; }
front() { adb shell dumpsys activity activities | grep -E "(topResumedActivity|mResumedActivity|ResumedActivity).*$app" > /dev/null; }
save() { adb shell run-as $app cat files/car-world.save.json 2> /dev/null; }
start() { adb shell am start -W -n $app/com.godot.game.GodotAppLauncher | grep -E "TotalTime|Error"; }
playing() { adb shell dumpsys audio | grep -E "u/pid:[0-9]+/$(adb shell pidof $app) .*state:started" > /dev/null; }
# 게임 안의 자리(1920x1080)를 누른다
size=$(adb shell wm size | tail -1 | grep -oE "[0-9]+x[0-9]+")
short=$(echo "$size" | tr x '\n' | sort -n | head -1) long=$(echo "$size" | tr x '\n' | sort -n | tail -1)
tap() { adb shell input tap $((long / 2 + ($1 - 960) * short / 1080)) $(($2 * short / 1080)); sleep "$3"; }
# 화면 왼쪽(또는 오른쪽, 음수) 끝에서 잰 자리
edge() { local x=$(($1 * short / 1080)); [ "$x" -lt 0 ] && x=$((long + x)); adb shell input tap $x $(($2 * short / 1080)); sleep "$3"; }

echo "기기: $(adb shell getprop ro.build.version.release) (API $(adb shell getprop ro.build.version.sdk)), 메모리 페이지 $(adb shell getconf PAGE_SIZE), 화면 $size"
adb uninstall $app > /dev/null 2>&1
adb install -r "$apk" > /dev/null; ok $? "설치된다"
adb logcat -c
start
sleep "${WAIT:-25}"
shot 1_start
front; ok $? "켜진다"
adb shell dumpsys window | grep -E "KEEP_SCREEN_ON" > /dev/null; ok $? "켜 두면 화면이 꺼지지 않는다"
adb shell dumpsys window displays | grep -E "mCurrentRotation=ROTATION_(90|270)|cur=${long}x${short}" > /dev/null; ok $? "가로 화면이다"
playing; ok $? "소리가 나온다"

tap 845 280 3                            # 색 고르기
chosen=$(save | grep -oE '"car_color":"[a-z]+"')
echo "고른 색: $chosen"
[ -n "$chosen" ]; ok $? "고른 색이 바로 저장된다"
shot 2_color
tap 1725 585 12; tap 1765 265 9; tap 1765 265 6     # 친구와 인사하고 차고를 받는다
shot 3_map
save | grep '"intro_done":true' > /dev/null; ok $? "시작 의식을 마친 것이 저장된다"
before=$(save)

adb shell am force-stop $app; sleep 2
start; sleep "${WAIT:-25}"
shot 4_again
[ "$(save | grep -oE '"car_color":"[a-z]+"')" = "$chosen" ] && [ -n "$before" ]; ok $? "강제로 끄고 다시 켜도 저장이 남는다"

edge -105 90 2                           # 소리 끄기 단추
adb shell run-as $app ls files | tr '\n' ' '; echo
shot 5_muted
edge -105 90 1
adb shell input keyevent KEYCODE_HOME; sleep 3
if playing; then ok 1 "홈으로 나가면 소리가 멈춘다"; else ok 0 "홈으로 나가면 소리가 멈춘다"; fi
start; sleep 4
front && playing; ok $? "돌아오면 이어서 소리가 난다"
shot 6_back_from_home

tap 360 400 6                            # 정비소마을
shot 7_village
adb shell input keyevent KEYCODE_BACK; sleep 5
front; ok $? "마을에서 뒤로 가면 앱이 꺼지지 않는다"
shot 8_back_to_map
adb shell input keyevent KEYCODE_BACK; sleep 5
if front; then ok 1 "월드맵에서 뒤로 가면 앱을 나간다"; else ok 0 "월드맵에서 뒤로 가면 앱을 나간다"; fi

adb logcat -d > "$out/logcat.txt"
grep -E "SCRIPT ERROR|FATAL EXCEPTION|signal 11|ANR in $app|USER ERROR" "$out/logcat.txt" | head -20
! grep -qE "SCRIPT ERROR|FATAL EXCEPTION|ANR in $app|Fatal signal.*(carworld|Godot|GLThread)" "$out/logcat.txt"; ok $? "오류 기록이 없다"
echo "FAIL $bad"
exit $((bad > 0))
