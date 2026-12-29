extends RefCounted
## 튜닝마을: 파는 자동차와 가격, 꾸미기(색·스티커·바퀴), 가게 세 곳.
## 가격 기준: 정비소·레이싱 미션을 처음 한 번씩 깨면 코인 25개(5개씩), 다시 하면 3개씩이다.
## 그래서 튜닝마을에 처음 온 아이는 첫 자동차를 바로 살 수 있다.

const World := preload("res://data/world_data.gd")

## 렌더링 카메라와 바퀴·스티커 자리. tools/art/build_3d.py와 함께 쓰는 파일이라, 바꾸면 그림도 다시 만든다.
const SHAPES := preload("res://data/car_shapes.json")

const FIRST_CAR := "basic"               # 처음부터 가진 자동차
const CARS: Array[Dictionary] = [
	{"id": "basic", "name": "승용차", "price": 0, "grade": 1, "color": "yellow"},
	{"id": "truck", "name": "트럭", "price": 10, "grade": 1, "color": "yellow"},
	{"id": "bus", "name": "버스", "price": 12, "grade": 1, "color": "green"},
	{"id": "police", "name": "경찰차", "price": 18, "grade": 2, "color": "blue"},
	{"id": "fire", "name": "소방차", "price": 20, "grade": 2, "color": "red"},
	{"id": "sports", "name": "스포츠카", "price": 30, "grade": 3, "color": "purple"},
	{"id": "camper", "name": "캠핑카", "price": 35, "grade": 3, "color": "pink"},
]
const OPENS := "cinema"                  # 자동차를 한 대 사면 열리는 마을

## 꾸미기. price가 0이면 처음부터 쓸 수 있다. 한 번 사면 모든 자동차에 쓴다.
const ITEMS := {
	"color": [
		{"id": "yellow", "price": 0}, {"id": "red", "price": 0}, {"id": "blue", "price": 0},
		{"id": "green", "price": 0}, {"id": "pink", "price": 0}, {"id": "purple", "price": 0},
		{"id": "orange", "price": 3}, {"id": "mint", "price": 3}, {"id": "white", "price": 3},
	],
	"sticker": [
		{"id": "none", "price": 0, "picture": "icon_none.svg"},
		{"id": "star", "price": 0, "picture": "star.svg"}, {"id": "heart", "price": 0, "picture": "heart.svg"},
		{"id": "flower", "price": 3, "picture": "sticker_flower.svg"}, {"id": "bolt", "price": 3, "picture": "sticker_bolt.svg"},
		{"id": "paw", "price": 3, "picture": "sticker_paw.svg"}, {"id": "crown", "price": 3, "picture": "sticker_crown.svg"},
		{"id": "rainbow", "price": 3, "picture": "sticker_rainbow.svg"},
	],
	"wheel": [
		{"id": "basic", "price": 0, "picture": "wheel_basic.svg"}, {"id": "circle", "price": 0, "picture": "tire_circle.webp"},
		{"id": "star", "price": 4, "picture": "tire_star.webp"}, {"id": "heart", "price": 4, "picture": "tire_heart.webp"},
		{"id": "flower", "price": 4, "picture": "tire_flower.webp"}, {"id": "square", "price": 4, "picture": "tire_square.webp"},
		{"id": "triangle", "price": 4, "picture": "tire_triangle.webp"},
	],
}
const KINDS: Array[Dictionary] = [
	{"id": "color", "name": "색", "picture": "icon_paint.svg"},
	{"id": "sticker", "name": "스티커", "picture": "sticker_flower.svg"},
	{"id": "wheel", "name": "바퀴", "picture": "tire_star.webp"},
]
const PLAIN := {"color": World.DEFAULT_CAR_COLOR, "sticker": "none", "wheel": "basic"}
const MORE_COLORS := {"orange": Color("ff9f45"), "mint": Color("5fdcc4"), "white": Color("f4f2ee")}

## 내 차고에서 들어가는 마당 꾸미기
const YARD := {"id": "yard", "script": "res://scripts/yard.gd"}
const PLACES: Array[Dictionary] = [
	{"id": "shop", "name": "자동차 상점", "guide": "새 자동차를 사 봐요!", "picture": "icon_shop.svg", "script": "res://scripts/car_shop.gd"},
	{"id": "dress", "name": "꾸미기", "guide": "자동차를 꾸며 봐요!", "picture": "icon_paint.svg", "script": "res://scripts/dress_shop.gd"},
	{"id": "mine", "name": "내 차고", "guide": "자동차를 골라 타요!", "picture": "home.webp", "script": "res://scripts/my_garage.gd"},
]


static func find(id: String) -> Dictionary:
	return _pick(CARS, id)


static func item(kind: String, id: String) -> Dictionary:
	return _pick(ITEMS.get(kind, []), id)


static func place(id: String) -> Dictionary:
	return _pick(PLACES, id)


static func paint(color: String) -> Color:
	return World.CAR_COLORS.get(color, MORE_COLORS.get(color, Color.WHITE))


static func picture(entry: Dictionary) -> Texture2D:
	return load("res://assets/sprites/%s" % entry.picture)


static func _pick(from: Array, id: String) -> Dictionary:
	for entry: Dictionary in from:
		if entry.id == id:
			return entry
	return {}
