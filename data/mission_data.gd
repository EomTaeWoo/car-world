extends RefCounted
## 마을별 미션과 보상, 미션마다의 수치. 마을의 미션을 모두 깨면 다음 마을이 열린다.

const MISSIONS := {
	"garage": [
		{"id": "tire", "name": "타이어 끼우기", "guide": "타이어를 끼워 줘요!", "picture": "tire_star",
			"script": "res://scripts/mission_tire.gd"},
		{"id": "fuel", "name": "기름 넣기", "guide": "기름을 넣어 줘요!", "picture": "pump",
			"script": "res://scripts/mission_fuel.gd"},
		{"id": "wash", "name": "세차하기", "guide": "깨끗이 씻겨 줘요!", "picture": "sponge",
			"script": "res://scripts/mission_wash.gd"},
	],
	"racing": [
		{"id": "run", "name": "달리기", "guide": "친구들과 달려 봐요!", "picture": "gate", "trophy": "trophy_run",
			"script": "res://scripts/mission_run.gd"},
		{"id": "signal", "name": "신호등 출발", "guide": "초록불에 출발해요!", "picture": "signal", "trophy": "trophy_signal",
			"script": "res://scripts/mission_signal.gd"},
	],
	"study": [
		{"id": "count", "name": "숫자 세기", "guide": "몇 개인지 세어 봐요!", "picture": "icon_count.svg",
			"script": "res://scripts/mission_count.gd"},
		{"id": "shape", "name": "색깔과 모양", "guide": "똑같은 모양을 찾아요!", "picture": "icon_shape.svg",
			"script": "res://scripts/mission_shape.gd"},
		{"id": "sign", "name": "표지판", "guide": "똑같은 표지판을 찾아요!", "picture": "sign_stop.svg",
			"script": "res://scripts/mission_sign.gd"},
	],
}

const FIRST_COINS := 5              # 처음 깼을 때
const FIRST_STICKERS := 1           # 별 스티커는 업적이라 미션마다 한 번만
const AGAIN_COINS := 3              # 다시 했을 때
const PARTY_TIME := 3.0             # 축하 연출을 보여 주는 시간(초)

## 정비소마을 미션은 실제 순서대로 한 단계씩 진행한다(scripts/mission_steps.gd).
## 누른 곳이 할 일 자리에서 이만큼 안이면 맞게 누른 것(px), 가만히 있으면 다시 알려 주는 시간(초), 같은 안내를 되풀이하지 않는 시간(초)
const STEP_REACH := 190.0
const STEP_REMIND := 7.0
const STEP_QUIET := 1.2

## 타이어: 볼트를 조이는 순서(십자, 위에서부터 시계 방향으로 0~3), 새 타이어 보기 개수
const BOLT_CROSS: Array[int] = [0, 2, 1, 3]
const TIRE_CHOICES := 3
const TIRES: Array[String] = ["star", "heart", "circle", "square", "triangle", "flower"]
const LIFT_HEIGHT := 130.0          # 리프트가 올라가는 높이(px)
const LIFT_TIME := 1.1

## 기름: 가득까지 누르고 있는 시간(초), 한 번 톡 눌렀을 때 최소로 차는 양(0~1), 가득 찼을 때의 숫자
const FUEL_TIME := 3.0
const FUEL_TAP := 0.12
const FUEL_LITERS := 20

## 세차: 때 하나를 지우는 데 문지를 거리(px), 스펀지가 닿는 거리(px), 톡 눌렀을 때 지워지는 양
const WASH_RUB := 260.0
const WASH_REACH := 105.0
const WASH_TAP := 0.35
const WASH_PASS := 2.2              # 세차기가 자동차를 한 번 훑는 시간(초)


## 달리기: 결승선까지 거리(px), 한 번 누를 때 붙는 속도, 최고 속도(px/초), 속도가 줄어드는 빠르기, 안내를 다시 띄우는 시간(초)
const RUN_LENGTH := 7000.0
const RUN_PUSH := 190.0
const RUN_MAX := 950.0
const RUN_SLOWDOWN := 0.55
const RUN_REMIND := 2.5

## 신호등: 신호등 개수, 신호등 사이 거리(px), 빨간불 시간(초, 최소·최대), 노란불 시간(초)
const SIGNAL_COUNT := 3
const SIGNAL_GAP := 1900.0
const SIGNAL_RED := Vector2(1.6, 2.8)
const SIGNAL_YELLOW := 0.7
## 빨간불에 누르면 적어도 이만큼은 다시 기다린다. 계속 눌러도 끝없이 늘지 않게 신호등마다 횟수를 정해 둔다.
const SIGNAL_WAIT_AGAIN := 1.4
const SIGNAL_WAIT_LIMIT := 2


## 공부마을 문제: 이만큼 틀리면 정답이 살짝 커졌다 작아지며 알려 준다
const QUIZ_HELP := 2

## 숫자 세기: 차례마다 셀 것과 개수의 범위, 보기 개수
const COUNT_ROUNDS: Array[Dictionary] = [
	{"thing": "car", "from": 1, "to": 3}, {"thing": "wheel", "from": 2, "to": 4},
	{"thing": "car", "from": 3, "to": 5}, {"thing": "wheel", "from": 3, "to": 5},
]
const COUNT_MAX := 5
const COUNT_CHOICES := 3

## 색깔·모양: 차례마다 무엇이 다른 보기를 섞는지(색만, 모양만, 둘 다)와 보기 개수
const SHAPE_ROUNDS: Array[Dictionary] = [
	{"by": "color", "choices": 3}, {"by": "shape", "choices": 3}, {"by": "both", "choices": 3}, {"by": "both", "choices": 4},
]
const SHAPES := {"circle": "동그라미", "square": "네모", "triangle": "세모", "star": "별", "heart": "하트", "flower": "꽃"}
const SHAPE_COLORS := {
	"red": ["빨간", Color("f04a3c")], "yellow": ["노란", Color("ffc92e")], "blue": ["파란", Color("3d9bf0")],
	"green": ["초록", Color("5cc94a")], "purple": ["보라", Color("a066ee")],
}

## 신호 표지판: 차례마다 보기 개수, 표지판과 뜻, 뜻 그림을 보여 주는 시간(초)
const SIGN_ROUNDS: Array[int] = [2, 3, 3, 4]
const SIGNS := {
	"stop": "멈춰요!", "cross": "손 들고 건너요!", "signal": "초록불에 가요!",
	"parking": "여기에 세워요!", "noentry": "들어가면 안 돼요!", "bike": "자전거가 다녀요!",
}
const SIGN_SHOW := 2.8


## 받을 수 있는 트로피 전부(진열장에 놓이는 순서)
static func trophies() -> Array[Dictionary]:
	var all: Array[Dictionary] = []
	for village: String in MISSIONS:
		for m: Dictionary in MISSIONS[village]:
			if m.has("trophy"):
				all.append({"id": m.trophy, "name": m.name})
	return all


static func of(village: String) -> Array:
	return MISSIONS.get(village, [])


static func find(village: String, id: String) -> Dictionary:
	for m: Dictionary in of(village):
		if m.id == id:
			return m
	return {}
