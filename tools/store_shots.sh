#!/usr/bin/env bash
# 플레이 스토어에 올릴 스크린샷(1920x1080)을 게임 테스트로 찍어 store/shots/에 담는다.
#   GODOT=<Godot 4.3 실행 파일> tools/store_shots.sh     화면이 없는 컴퓨터면 앞에 xvfb-run -a 를 붙인다. ffmpeg이 필요하다
set -euo pipefail
cd "$(dirname "$0")/.."
: "${GODOT:?}"
# 스토어에 보이는 차례: 테스트가 찍는 이름 → 파일 이름
shots=(st10_map:1_map st15_boost:2_rainbow_race st14_wash_foam:3_wash st3_dress_color:4_tuning st14_movie:5_cinema st5_shape_0:6_study)
export OUT_DIR XDG_DATA_HOME
OUT_DIR=$(mktemp -d); XDG_DATA_HOME=$(mktemp -d)      # 쓰던 저장을 건드리지 않는다
trap 'rm -rf "$OUT_DIR" "$XDG_DATA_HOME"' EXIT
for test in ${TESTS:-stage10_flow stage15_flow stage14_flow stage3_flow stage5_flow}; do
	"$GODOT" --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 60 "res://tests/$test.tscn" > /dev/null 2>&1 || echo "테스트가 실패했습니다: $test" >&2
done
mkdir -p store/shots
for pair in "${shots[@]}"; do
	[ -f "$OUT_DIR/${pair%%:*}.png" ] && ffmpeg -v error -y -i "$OUT_DIR/${pair%%:*}.png" -q:v 3 "store/shots/${pair##*:}.jpg"
done
ls -l store/shots
