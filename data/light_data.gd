extends RefCounted
## 빛과 날씨: 마을마다 다른 시간대의 빛, 창문·가로등의 번짐, 전조등, 햇살 줄기, 웅덩이, 풀밭의 꽃.
## 3세 기준: 너무 어둡지 않게(tint는 DARKEST 아래로 내려가지 않는다), 번쩍이지 않게(밝기는 BREATH만큼만 천천히 변한다).

const DARKEST := 0.8                     # 자동차와 건물에 곱하는 색에서 가장 어두운 값
const BREATH := 0.12                     # 불빛이 숨 쉬듯 변하는 정도(비율)
## time은 하루 중 언제인지, tint는 땅과 서 있는 것에 곱하는 색, sun은 화면 위쪽에서 번지는 빛, lamps는 켜진 불의 세기(0이면 꺼짐),
## rays는 햇살 줄기 수, beams는 전조등을 켜는지, puddles는 맑은 날에도 웅덩이가 있는지
const AIR := {
	"plain": {"time": "day", "tint": "ffffff", "sun": "fff3c430", "lamps": 0.0, "rays": 0, "beams": false, "puddles": false},
	"garage": {"time": "sunset", "tint": "fff0dc", "sun": "ff9a4034", "lamps": 0.55, "rays": 3, "beams": false, "puddles": false},
	"racing": {"time": "noon", "tint": "ffffff", "sun": "fff6c026", "lamps": 0.0, "rays": 0, "beams": false, "puddles": false},
	"tuning": {"time": "dusk", "tint": "f3e4ff", "sun": "d878ff30", "lamps": 0.7, "rays": 0, "beams": false, "puddles": false},
	"cinema": {"time": "night", "tint": "dcdcff", "sun": "5a6cff24", "lamps": 1.0, "rays": 0, "beams": true, "puddles": true},
	"night": {"time": "night", "tint": "ffffff", "sun": "5a6cff24", "lamps": 1.0, "rays": 0, "beams": false, "puddles": false},
	"study": {"time": "morning", "tint": "fffff0", "sun": "ffe98a28", "lamps": 0.0, "rays": 5, "beams": false, "puddles": false},
}
const RAY := "fff0b0"                    # 햇살 줄기의 색
const RAY_ALPHA := 0.14

## 집 한 채의 불빛: [모델 좌표 x, y, z, 반지름(px), 색, 세기]. 창문 둘과 벽등 둘(tools/art/build_3d.py의 house)
const HOUSE_LIGHTS := [
	[-0.75, -0.9, 1.0, 84, "ffd27a", 0.62], [0.75, -0.9, 1.0, 84, "ffd27a", 0.62],
	[-0.4, -0.95, 0.92, 46, "ffe6a8", 0.8], [0.4, -0.95, 0.92, 46, "ffe6a8", 0.8],
]
const HOUSE_SCALE := 1.18
const LAMP_LIGHT := [0.0, 0.0, 2.86, 120, "ffe39a", 0.85]      # 가로등 머리
## 가로등이 서는 타일. 영화마을 산책길은 이야기에서 불을 켜 준 뒤에 켜진다
const LAMPS := {"lane": [Vector2(-2, -5), Vector2(-5, -2)], "street": [Vector2(-7, 3), Vector2(3, -7)]}

## 비: 계절마다 며칠에 한 번(0이면 안 온다). 잠깐 내리고 그치면 길에 웅덩이가 남는다
const RAIN_EVERY := {"spring": 4, "summer": 3, "autumn": 5, "winter": 0}
const DRY := ["garage", "cinema"]        # 맑은 날씨와 별을 이야기하는 마을에는 오지 않는다(data/street_data.gd의 TALKS)
const RAIN_SECONDS := 16.0
const RAIN_DROPS := 34
## 웅덩이: [타일 i, j, 가로 반지름(px)]. 자동차가 다니는 길 위에 있다
const PUDDLES := {
	"lane": [[-2.6, 0.5, 150], [1.1, -2.6, 120], [3.1, 0.9, 135], [-0.6, 3.0, 125]],
	"street": [[-2.6, 4.6, 140], [4.6, -2.6, 140], [4.5, 4.4, 120], [-7.6, 4.7, 110]],
}

## 풀밭: 꽃과 풀 수백 포기를 한 번에 그린다(MultiMesh). each는 풀밭 타일 한 장에 심는 수. 겨울에는 눈 위로 풀만 조금 보인다
const MEADOW_MOST := 280
const MEADOW_EACH := 2
const MEADOW_WINTER := 70
const MEADOW := {
	"garage": [0, 1, 2, 2, 2], "racing": [0, 2, 2, 3, 2], "tuning": [1, 3, 2, 3, 2], "cinema": [2, 3, 2, 0, 2], "study": [0, 1, 3, 2, 2],
}

## 바퀴 자국: STEP(px)만큼 움직일 때마다 두 개씩 남고 LIFE초 동안 옅어진다. 화면에 MOST개까지만 있다
const TRACK_MOST := 160
const TRACK_STEP := 34.0
const TRACK_LIFE := 6.0
const TRACK := {"snow": "8aa3d2b0", "road": "a8763f8c", "grass": "4f8f2e80"}
const SPLASH_MOST := 18                  # 웅덩이와 빗길에서 튀는 물방울

const BLUR_MOST := 0.9                   # 달리기에서 흐린 배경이 섞이는 정도(1이면 다 흐리다)
const BLUR_FROM := 160.0                 # 이보다 느리면 또렷하다(px/초)
const BLUR_FULL := 1100.0


static func air(place: String) -> Dictionary:
	return AIR.get(place, AIR.plain)
