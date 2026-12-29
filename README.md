# car-world (자동차 월드)

3세 이상 아이가 자동차를 타고 마을 5개를 돌아다니는 놀이 게임입니다. Godot 4.3 / GDScript, 1920x1080, 터치 우선.

## 지금 되는 것 (단계 0)

- 바다 위 섬 월드맵: 정비소마을 → 레이싱마을 → 튜닝마을 → 자동차극장 → 공부마을
- 열린 마을을 누르면 자동차가 길을 따라 달려가 마을로 들어갑니다. 잠긴 마을은 흔들리며 그림 말풍선으로 안내합니다
- 코인·별 스티커·열린 마을·자동차 색을 브라우저(localStorage)에 저장합니다

마을 화면은 임시입니다. 미션은 단계 1부터 들어갑니다([개발 계획](docs/02-development-plan.md)).

## 조작

| 동작 | 터치·마우스 | 키보드 |
|---|---|---|
| 마을 가기 | 마을 누르기 | 화살표로 고르고 Enter |
| 뒤로 가기 | 왼쪽 위 화살표 | Esc / Backspace |
| 소리 끄기·켜기 | 오른쪽 위 스피커 | M |
| 빵빵 | 마을에서 자동차 누르기 | |

## 실행·테스트·빌드

```sh
godot --headless --path . --import                                            # 처음 한 번
godot --path .                                                                # 실행
godot --headless --fixed-fps 60 --path . res://tests/stage0_flow.tscn         # 확인(PASS/FAIL, 종료 코드)
OUT_DIR=/tmp xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 res://tests/stage0_screenshots.tscn
mkdir -p build/web && godot --headless --path . --export-release "Web" build/web/index.html
```

## 그림 만들기

월드맵·마을·자동차는 `tools/art/build_3d.py`가 Blender(bpy)로 모델을 만들어 렌더링한 오리지널 그림입니다.
마을 자리와 길은 `data/map_layout.json` 하나를 게임과 렌더러가 함께 쓰므로, 바꾸면 `map`을 다시 만듭니다.

```sh
pip install bpy==5.2.6 pillow                 # Python 3.13
python tools/art/build_3d.py villages --preview --out /tmp/preview   # 빠른 미리 보기
python tools/art/build_3d.py all              # assets/sprites에 저장
```

## 크레딧

- 글꼴: [Pretendard](https://github.com/orioncactus/pretendard) SemiBold, SIL Open Font License 1.1 ([전문](assets/fonts/Pretendard-LICENSE.txt))
- 그림: 이 저장소에서 직접 제작 (`tools/art/build_3d.py`, `assets/sprites/*.svg`)
- 효과음: 이 저장소에서 직접 합성 (`data/sound_data.gd`)
