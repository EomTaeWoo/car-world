extends RefCounted
## 차고 마당 꾸미기: 코인으로 사는 장식과 놓을 자리.

const DECOR: Array[Dictionary] = [
	{"id": "planter", "price": 3, "big": 1.45},
	{"id": "flag", "price": 3, "big": 0.95},
	{"id": "mailbox", "price": 4, "big": 1.05},
	{"id": "lamp", "price": 4, "big": 0.95},
	{"id": "bench", "price": 5, "big": 1.3},
	{"id": "tree", "price": 5, "big": 1.1},
	{"id": "balloons", "price": 6, "big": 1.0},
	{"id": "fountain", "price": 8, "big": 1.0},
]
## 차고, 자동차, 장식을 놓을 자리(타일 번호, scripts/iso.gd의 "village"). 서로 가리지 않게 차고 둘레에 엇갈려 둔다
const HOUSE := Vector2(-2.5, 3)
const CAR := Vector2(0.6, 3)
const SPOTS: Array[Vector2] = [Vector2(-2.6, 7), Vector2(1.9, 0.4), Vector2(-0.2, 6.6), Vector2(3.6, 2.8), Vector2(2.4, 5.8), Vector2(-0.6, -0.9)]


## 자리의 화면 좌표(바닥 가운데)
static func spot(i: int) -> Vector2:
	return preload("res://scripts/iso.gd").to_screen(SPOTS[i], "village")


static func find(id: String) -> Dictionary:
	for d in DECOR:
		if d.id == id:
			return d
	return {}


static func picture(id: String) -> Texture2D:
	return load("res://assets/sprites/prop_%s.webp" % id)
