extends RefCounted
## 자동차 얼굴(앞유리의 눈, 그릴의 입)의 수치. 길이의 단위는 3D 모델 단위이고, 자리는 data/car_shapes.json에 있다.

const BLINK := 0.16                      # 눈을 깜박이는 시간(초)
const BLINK_EVERY := Vector2(2.2, 5.0)
const LOOK_EVERY := Vector2(1.2, 3.2)    # 다른 곳을 보기까지(초)
const LOOK_FAR := 0.085                  # 눈동자가 가운데에서 움직이는 최대 거리
const WATCH := 2.0                       # 아이가 누른 곳을 바라보는 시간(초)
const MORPH := 9.0                       # 표정이 바뀌는 빠르기. 클수록 빠르다
const TALK := 7.5                        # 말할 때 입 모양이 1초에 바뀌는 횟수
## 말할 때의 입 모양: (너비, 벌림, 동그란 정도)
const MOUTHS: Array[Vector3] = [Vector3(0.9, 0.55, 0.3), Vector3(0.6, 0.8, 1.0), Vector3(1.0, 0.25, 0.0), Vector3(0.75, 0.95, 0.6), Vector3(0.5, 0.4, 1.0)]

## 표정: 윗꺼풀과 아랫꺼풀(0~1), 눈 크기, 눈동자 크기, 눈썹 높이, 눈썹 기울기(양수면 바깥이 내려간다),
## 입꼬리(양수면 웃는다), 벌림, 동그란 정도, 입 너비
const MOODS := {
	"": {"lid": 0.0, "cheek": 0.0, "eye": 1.0, "pupil": 1.0, "brow": 0.0, "slant": 0.0, "smile": 0.7, "open": 0.2, "round": 0.0, "wide": 0.9},
	"happy": {"lid": 0.0, "cheek": 0.56, "eye": 1.05, "pupil": 1.05, "brow": 0.05, "slant": 0.1, "smile": 1.0, "open": 0.8, "round": 0.0, "wide": 1.05},
	"wow": {"lid": -0.1, "cheek": -0.05, "eye": 1.12, "pupil": 0.78, "brow": 0.09, "slant": 0.12, "smile": 0.0, "open": 0.9, "round": 1.0, "wide": 0.5},
	"sleepy": {"lid": 0.9, "cheek": 0.12, "eye": 1.0, "pupil": 1.0, "brow": -0.03, "slant": 0.16, "smile": 0.1, "open": 0.32, "round": 1.0, "wide": 0.32},
}

## 종류마다의 성격. 표정에 더한다. raise는 한쪽 눈썹만 드는 정도, thick은 눈썹 굵기, teeth는 이가 보이는 정도,
## body는 몸이 기우는 정도(1이 보통), calm은 눈을 깜박이고 둘러보는 느긋함
const PLAIN := {"lid": 0.0, "slant": 0.0, "brow": 0.0, "raise": 0.0, "thick": 0.045, "smile": 0.0, "tilt": 0.0, "teeth": 0.35, "eye": 1.0, "body": 1.0, "calm": 1.0, "iris": Color("3f8fd6")}
const KINDS := {
	"basic": {"iris": Color("3f8fd6")},
	"truck": {"lid": 0.16, "thick": 0.075, "brow": -0.02, "body": 0.7, "calm": 1.3, "iris": Color("8a5a35")},                       # 듬직
	"bus": {"lid": 0.26, "slant": 0.1, "thick": 0.05, "body": 0.6, "calm": 1.8, "iris": Color("3f9a63")},                           # 느긋
	"police": {"eye": 1.05, "thick": 0.04, "brow": 0.02, "teeth": 0.7, "body": 0.9, "calm": 0.8, "iris": Color("2f6fd0")},          # 또렷
	"fire": {"slant": -0.16, "thick": 0.065, "smile": 0.15, "teeth": 0.8, "body": 1.25, "calm": 0.8, "iris": Color("b5552f")},      # 씩씩
	"sports": {"lid": 0.2, "slant": -0.1, "raise": 0.08, "tilt": 0.16, "teeth": 0.8, "body": 1.35, "iris": Color("8a4fd6")},        # 자신감
	"camper": {"lid": 0.08, "slant": 0.12, "calm": 1.4, "body": 0.7, "iris": Color("c77a2a")},
	"guide": {"lid": 0.08, "slant": 0.12, "thick": 0.08, "calm": 1.3, "body": 0.8, "iris": Color("6b4a2e")},                       # 다정
	"friend_bus": {"lid": 0.26, "slant": 0.1, "thick": 0.05, "body": 0.6, "calm": 1.8, "iris": Color("8a5a35")},
	"friend_fire": {"slant": -0.16, "thick": 0.065, "smile": 0.15, "teeth": 0.8, "body": 1.25, "calm": 0.8, "iris": Color("3f8fd6")},
	"friend_police": {"eye": 1.05, "thick": 0.04, "brow": 0.02, "teeth": 0.7, "body": 0.9, "calm": 0.8, "iris": Color("2f6fd0")},
	"friend_baby": {"eye": 1.08, "thick": 0.028, "brow": 0.03, "teeth": 0.0, "body": 1.3, "calm": 0.7, "iris": Color("5a3f8f")},
}
## 정해진 차체 색(눈꺼풀을 이 색으로 칠한다)
const SKIN := {"guide": Color("f58a2e"), "friend_bus": Color("35b57a"), "friend_fire": Color("f0453a"), "friend_police": Color("e9ecf6"), "friend_baby": Color("ff9ec4")}

## 몸짓: 안테나가 휘는 정도, 옆거울이 귀처럼 쫑긋하는 높이(모델 단위), 앞바퀴를 꺾고 있는 시간(초)
const ANTENNA := 0.16
const EARS := 0.05
const STEER_TIME := 0.7


static func kind(id: String) -> Dictionary:
	return PLAIN.merged(KINDS.get(id, {}), true)
