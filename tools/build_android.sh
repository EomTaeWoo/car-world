#!/usr/bin/env bash
# 안드로이드 앱을 만든다. 결과는 build/android/.
#   tools/build_android.sh debug     시험 설치용 APK(디버그 서명, 키가 없어도 된다)
#   tools/build_android.sh emulator  컴퓨터의 가상 기기에서 켜 보는 APK(디버그 서명, x86_64)
#   tools/build_android.sh release   서명한 AAB(플레이 스토어 업로드용)와 APK(직접 설치용)
# 필요한 것: Godot 4.7.2와 안드로이드 내보내기 템플릿, JDK 17 이상, 안드로이드 SDK(platforms;android-36, build-tools;36.1.0)
#   GODOT=<godot 실행 파일>  ANDROID_HOME=<SDK 폴더>  JAVA_HOME=<JDK 폴더>
# release에는 서명 정보도 환경 변수로 준다. 저장소의 파일에는 적지 않는다(docs/06-play-store.md):
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH, GODOT_ANDROID_KEYSTORE_RELEASE_USER, GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
# 웹 빌드는 Godot 4.3을 쓴다. 4.7.2가 프로젝트 파일을 고쳐 쓰지 않게, 사본에서 빌드한다.
set -euo pipefail
kind=${1:-debug}
root=$(cd "$(dirname "$0")/.." && pwd)
: "${GODOT:?Godot 4.7.2 실행 파일 경로를 GODOT에 넣어 주세요}" "${ANDROID_HOME:?}" "${JAVA_HOME:?}"
case "$("$GODOT" --version)" in 4.7.2.stable*) ;; *) echo "Godot 4.7.2가 필요합니다: $("$GODOT" --version)" >&2; exit 1 ;; esac
if [ "$kind" = release ]; then
	for name in PATH USER PASSWORD; do
		key=GODOT_ANDROID_KEYSTORE_RELEASE_$name
		[ -n "${!key:-}" ] || { echo "서명 정보가 없습니다: $key (docs/06-play-store.md의 '서명 키')" >&2; exit 1; }
	done
elif [ "$kind" != debug ] && [ "$kind" != emulator ]; then
	echo "debug, emulator, release 가운데 하나를 적어 주세요" >&2; exit 1
fi

# 버전 코드는 버전 이름에서 나온다: 1.12.0 → 11200. 두 프리셋이 같아야 한다
python3 - "$root/export_presets.cfg" <<'EOF'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
names, codes = set(re.findall(r'version/name="([\d.]+)"', text)), set(re.findall(r"version/code=(\d+)", text))
want = {str(int(a) * 10000 + int(b) * 100 + int(c)) for a, b, c in (n.split(".") for n in names)}
if len(names) != 1 or codes != want:
    sys.exit(f"export_presets.cfg의 버전이 맞지 않습니다: 이름 {names}, 코드 {codes}, 코드는 {want}이어야 합니다")
print("버전", *names, *codes)
EOF

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tar -C "$root" --exclude=./.git --exclude=./.godot --exclude=./build --exclude=./android -cf - . | tar -C "$work" -xf -
# 엔진이 SDK와 JDK를 찾는 편집기 설정. 쓰던 설정을 건드리지 않게 따로 둔다. 템플릿은 원래 자리의 것을 쓴다
export XDG_CONFIG_HOME="$work/.config"
mkdir -p "$XDG_CONFIG_HOME/godot" "$root/build/android"
cat > "$XDG_CONFIG_HOME/godot/editor_settings-4.7.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
EOF

if [ "$kind" = emulator ]; then
	sed -i 's/^\(architectures\/arm.*\)=true/\1=false/; s/^architectures\/x86_64=false/architectures\/x86_64=true/' "$work/export_presets.cfg"
fi

"$GODOT" --headless --path "$work" --import > "$work/import.log" 2>&1 || { cat "$work/import.log"; exit 1; }
template=--install-android-build-template
build() {                               # 프리셋, 파일, debug/release
	local out="$root/build/android/$2"
	rm -f "$out"
	"$GODOT" --headless --path "$work" $template "--export-$3" "$1" "$out" 2>&1 | tee "$work/export.log" | grep -E "ERROR|WARNING|BUILD|FAILURE|error:" || true
	template=
	[ -s "$out" ] || { echo "내보내기에 실패했습니다: $2" >&2; tail -60 "$work/export.log" >&2; exit 1; }
}
if [ "$kind" = debug ]; then
	build "Android APK" car-world-debug.apk debug
elif [ "$kind" = emulator ]; then
	build "Android APK" car-world-emulator.apk debug
else
	build "Android AAB" car-world.aab release
	build "Android APK" car-world.apk release
fi
ls -l "$root/build/android"
