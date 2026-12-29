extends RefCounted
## 월드맵 구성과 수치: 마을 순서·위치·대표색, 길, 장식, 자동차 색.
## 좌표는 1920x1080 기준. 마을은 배열 순서대로 열린다.

const SIZE := Vector2(1920, 1080)

## 마을 자리와 길. 지도 그림(tools/art/build_3d.py)과 함께 쓰는 파일이라, 바꾸면 그림도 다시 만든다.
const LAYOUT := preload("res://data/map_layout.json")

const VILLAGES: Array[Dictionary] = [
	{"id": "garage", "name": "정비소마을", "color": Color("ff8a2e")},
	{"id": "racing", "name": "레이싱마을", "color": Color("f04a3c")},
	{"id": "tuning", "name": "튜닝마을", "color": Color("9b4de0")},
	{"id": "cinema", "name": "자동차극장", "color": Color("2a3e9a")},
	{"id": "study", "name": "공부마을", "color": Color("2f9a45")},
]

const FIRST_VILLAGE := "garage"
const ROUTE_STEP := 8.0            # 길을 이만큼씩 잘라 부드럽게 다듬는다(px)
const ROUTE_SMOOTH := 7            # 갈림길에서 둥글게 도는 정도(앞뒤로 섞는 점의 수)
const INK := Color("4a4458")

const CAR_SPEED := 460.0          # 월드맵 이동 속도(px/초)
const CAR_MIN_TIME := 0.7

## 자동차 색(단계 1의 색 고르기에서 쓴다). 저장에는 이름이 들어간다.
const CAR_COLORS := {
	"yellow": Color("ffd93d"), "red": Color("ff7a6b"), "blue": Color("5cb8ff"),
	"green": Color("7ed957"), "pink": Color("ff9ec4"), "purple": Color("b98af7"),
}
const DEFAULT_CAR_COLOR := "yellow"


static func village(id: String) -> Dictionary:
	return VILLAGES[index_of(id)]


static func index_of(id: String) -> int:
	for i in VILLAGES.size():
		if VILLAGES[i].id == id:
			return i
	return -1


## 마당 가운데(월드맵 좌표)
static func plot(id: String) -> Vector2:
	return _point(LAYOUT.data.villages[id].at)


## 자동차가 서는 길 끝
static func stop(id: String) -> Vector2:
	return _point(LAYOUT.data.nodes[id])


## from 마을에서 to 마을까지 길을 따라가는 선. 갈림길에서는 둥글게 돈다.
static func route(from: String, to: String) -> Curve2D:
	var points := PackedVector2Array()
	for leg: Dictionary in _legs(from, to, ""):
		var curve := Curve2D.new()
		var bend: Array = leg.road.bend
		var a := _point(LAYOUT.data.nodes[leg.road.from])
		var b := _point(LAYOUT.data.nodes[leg.road.to])
		curve.add_point(a, Vector2.ZERO, _point(bend[0]) - a)
		curve.add_point(b, _point(bend[1]) - b, Vector2.ZERO)
		var length := curve.get_baked_length()
		var count := ceili(length / ROUTE_STEP)
		for i in count + 1:
			points.append(curve.sample_baked(length * (float(i) / count if leg.forward else 1.0 - float(i) / count)))
	var smooth := Curve2D.new()
	for i in points.size():
		var reach := mini(ROUTE_SMOOTH, mini(i, points.size() - 1 - i))     # 양 끝은 그대로
		var sum := Vector2.ZERO
		for k in range(i - reach, i + reach + 1):
			sum += points[k]
		smooth.add_point(sum / (reach * 2 + 1))
	return smooth


## 지나갈 길 조각들. 길은 나무처럼 이어져 있어(고리 없음) 가는 방법이 하나뿐이다.
static func _legs(from: String, to: String, came: String) -> Array:
	for road: Dictionary in LAYOUT.data.roads:
		for forward: bool in [true, false]:
			var start: String = road.from if forward else road.to
			var end: String = road.to if forward else road.from
			if start != from or end == came:
				continue
			var leg := {"road": road, "forward": forward}
			if end == to:
				return [leg]
			var rest := _legs(end, to, from)
			if not rest.is_empty():
				return [leg] + rest
	return []


static func _point(xy: Array) -> Vector2:
	return Vector2(xy[0], xy[1])
