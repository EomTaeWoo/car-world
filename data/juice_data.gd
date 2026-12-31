extends RefCounted
## 손맛(juice)의 수치: 눌림과 펴짐, 조각의 모양과 움직임, 겹쳐 내는 소리, 달리기의 잔상과 느린 순간.
## 3세 기준: 번쩍임과 화면 흔들림은 없다. 눌림은 작고 부드럽게, 느린 순간은 짧게.

## 한꺼번에 떠 있는 조각의 상한. 폭죽(burst.gd)과 미션의 조각(sparks.gd)이 함께 나눠 쓴다
const BITS_MOST := 200
const SPARKS_MOST := 60                  # 그 가운데 미션의 조각은 여기까지. 폭죽 자리를 남긴다

## 눌림의 상한(비율)과 한 번 출렁이는 시간(초)
const SQUASH_MOST := 0.22
const SQUASH_TIME := 0.42

## 조각: 그림 칸(assets/sprites/sparks.svg), 크기(px), 처음 빠르기(px/초), 튀는 방향의 가운데와 벌어짐(라디안), 당기는 힘(px/초², 음수면 떠오른다),
## 사는 시간(초), 도는 빠르기, 좌우로 흔들리는 폭(px), 색
const SPARKS := {
	"star": {"cell": 0, "size": [34.0, 58.0], "speed": [260.0, 620.0], "aim": [-1.57, 1.3], "pull": 700.0, "life": 1.1, "spin": 5.0, "sway": 0.0},
	"heart": {"cell": 1, "size": [44.0, 76.0], "speed": [90.0, 230.0], "aim": [-1.57, 0.9], "pull": -60.0, "life": 1.8, "spin": 0.0, "sway": 26.0},
	"shine": {"cell": 2, "size": [40.0, 78.0], "speed": [0.0, 60.0], "aim": [0.0, 3.14], "pull": 0.0, "life": 0.75, "spin": 0.6, "sway": 0.0},
	"soap": {"cell": 3, "size": [26.0, 62.0], "speed": [70.0, 230.0], "aim": [-1.57, 1.2], "pull": -90.0, "life": 1.4, "spin": 0.0, "sway": 22.0},
	"drop": {"cell": 4, "size": [20.0, 34.0], "speed": [220.0, 520.0], "aim": [-1.57, 1.3], "pull": 1300.0, "life": 0.7, "spin": 0.0, "sway": 0.0},
	"popcorn": {"cell": 5, "size": [40.0, 62.0], "speed": [380.0, 760.0], "aim": [-1.57, 0.8], "pull": 1500.0, "life": 0.95, "spin": 7.0, "sway": 0.0},
	"crumb": {"cell": 6, "size": [10.0, 22.0], "speed": [160.0, 420.0], "aim": [-1.57, 1.4], "pull": 1300.0, "life": 0.6, "spin": 0.0, "sway": 0.0,
		"colors": ["e8b36b", "ffd58a", "c98a4b", "ffe9c2"]},
	"dust": {"cell": 6, "size": [30.0, 56.0], "speed": [60.0, 200.0], "aim": [-1.57, 1.5], "pull": -20.0, "life": 0.55, "spin": 0.0, "sway": 0.0,
		"colors": ["fff6e2b0", "f0dcb8a0"]},
}

## 겹쳐 내는 소리: [효과음, 늦게 시작하는 시간(초), 높낮이(배), 크기(dB)]
const LAYERS := {
	"bolts": [["plop", 0.0, 1.0, 0.0], ["bolt", 0.1, 1.0, -2.0], ["bolt", 0.22, 1.12, -2.0], ["bolt", 0.34, 1.26, -2.0], ["twinkle", 0.46, 1.0, -4.0]],
	"click": [["click", 0.0, 1.0, 0.0], ["plop", 0.05, 1.4, -8.0]],
	"key_off": [["click", 0.0, 0.8, -3.0], ["key_off", 0.05, 1.0, 0.0]],
	"cap": [["click", 0.0, 1.2, -2.0], ["plop", 0.12, 1.0, 0.0]],
	"lift_up": [["click", 0.0, 0.7, -3.0], ["motor", 0.05, 1.0, 0.0]],
	"lift_down": [["click", 0.0, 0.7, -3.0], ["motor_down", 0.05, 1.0, 0.0]],
	"land": [["thud", 0.0, 1.0, 0.0], ["boing", 0.12, 1.0, -2.0]],
	"spray": [["shower", 0.0, 1.3, -6.0], ["fizz", 0.1, 0.8, -3.0], ["fizz", 0.55, 1.0, -3.0]],
	"wind": [["wind", 0.0, 1.0, 0.0], ["whoosh", 0.4, 0.8, -6.0]],
	"curtain": [["whoosh", 0.0, 0.6, -2.0], ["twinkle", 0.7, 1.0, -3.0]],
	"full": [["plop", 0.0, 0.8, 0.0], ["fizz", 0.02, 1.0, -4.0], ["dingdong", 0.12, 1.0, -2.0]],
	"clean": [["twinkle", 0.0, 1.0, -3.0], ["bubble", 0.05, 1.3, -3.0]],
	"rinse": [["shower", 0.0, 1.0, -4.0], ["pour", 0.0, 1.0, -2.0], ["bubble", 0.3, 0.8, -4.0], ["bubble", 0.7, 1.1, -4.0]],
	"launch": [["go", 0.0, 1.0, 0.0], ["whoosh", 0.05, 1.0, -3.0]],
	"cross": [["arrive", 0.0, 1.0, 0.0], ["whoosh", 0.0, 0.7, -4.0], ["twinkle", 0.35, 1.0, -4.0]],
	"fanfare": [["fanfare", 0.0, 1.0, 0.0], ["success", 0.42, 1.0, -3.0], ["twinkle", 0.75, 1.0, -4.0]],
	"stick": [["plop", 0.0, 1.25, 0.0], ["twinkle", 0.1, 1.15, -4.0]],
	"crunch": [["munch", 0.0, 1.0, 0.0], ["crisp", 0.0, 1.0, -2.0], ["crisp", 0.09, 1.2, -5.0]],
	"pop": [["plop", 0.0, 1.5, -3.0], ["plop", 0.08, 1.9, -5.0], ["plop", 0.15, 1.7, -6.0]],
	"balloon": [["crisp", 0.0, 0.7, 2.0], ["plop", 0.0, 1.8, 0.0], ["twinkle", 0.07, 1.1, -4.0]],
	"bump": [["boing", 0.0, 1.0, 0.0], ["plop", 0.03, 0.8, -2.0]],
	"right": [["fit", 0.0, 1.0, -3.0], ["dingdong", 0.05, 1.0, 0.0], ["twinkle", 0.3, 1.0, -5.0]],
	"party": [["success", 0.0, 1.0, 0.0], ["fanfare", 0.1, 1.0, -5.0], ["twinkle", 0.6, 1.0, -5.0]],
}
const COIN_STEPS: Array[float] = [1.0, 1.12, 1.26, 1.34, 1.5]      # 코인이 잇달아 닿으면 한 음씩 올라간다
const COIN_REST := 0.6                   # 이만큼 쉬면 처음 음부터(초)

## 달리기: 이 빠르기(px/초)부터 잔상이 보이고, 여기서 가장 또렷하다. 잔상 하나의 거리(px)와 옅기
const TRAIL_FROM := 380.0
const TRAIL_FULL := 650.0
const TRAIL_STEP := 78.0
const TRAIL_FADE: Array[float] = [0.38, 0.2]
## 결승선 앞 이 거리(px)부터 시간을 SLOW배로 늦췄다가, 넘고 나서 SLOW_TIME초(진짜 시간) 안에 되돌린다
const SLOW_AHEAD := 170.0
const SLOW := 0.4
const SLOW_TIME := 0.5
## 출발을 기다리며 웅크리는 정도. 출발하면 LAUNCH만큼 쭉 펴진다
const CROUCH := 0.13
const LAUNCH := 0.16

## 간식: 한 입에 볼이 부푸는 정도(차체 그림을 볼 둘레에서 이만큼 넓힌다)
const CHEEK := 0.48
