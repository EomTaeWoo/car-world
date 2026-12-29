extends RefCounted
## 차고 마당 꾸미기: 코인으로 사는 장식과 놓을 자리.

const DECOR: Array[Dictionary] = [
	{"id": "planter", "price": 3, "wide": 250.0},
	{"id": "flag", "price": 3, "wide": 190.0},
	{"id": "mailbox", "price": 4, "wide": 150.0},
	{"id": "lamp", "price": 4, "wide": 125.0},
	{"id": "bench", "price": 5, "wide": 300.0},
	{"id": "tree", "price": 5, "wide": 290.0},
	{"id": "balloons", "price": 6, "wide": 190.0},
	{"id": "fountain", "price": 8, "wide": 330.0},
]
## 놓을 자리(바닥 가운데). 앞줄이 뒷줄을 가리지 않게 엇갈려 둔다
const SPOTS: Array[Vector2] = [Vector2(170, 720), Vector2(1010, 720), Vector2(330, 985), Vector2(880, 985), Vector2(610, 1045), Vector2(1110, 960)]


static func find(id: String) -> Dictionary:
	for d in DECOR:
		if d.id == id:
			return d
	return {}


static func picture(id: String) -> Texture2D:
	return load("res://assets/sprites/prop_%s.webp" % id)
