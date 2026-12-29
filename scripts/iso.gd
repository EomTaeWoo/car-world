extends RefCounted
## 아이소메트릭(2:1 마름모) 좌표. 타일 (i, j)에서 i가 늘면 화면 오른쪽 아래로, j가 늘면 왼쪽 아래로 간다.
## 타일 크기와 원점은 data/map_layout.json의 scene에 있고, 바닥 그림(tools/art/build_3d.py)과 함께 쓴다.

const LAYOUT := preload("res://data/map_layout.json")
const DEPTH := 0.5                       # 땅의 깊이가 화면에서 눌리는 정도(30도로 내려다보면 절반)
const UNIT := 100.0                      # 마을·산책길에서 3D 모델 1단위(px). 자동차 크기도 여기에 맞춘다


static func tile() -> Vector2:
	return Vector2(LAYOUT.data.scene.tile[0], LAYOUT.data.scene.tile[1])


static func origin(scene: String) -> Vector2:
	var at: Array = LAYOUT.data.scene[scene].origin
	return Vector2(at[0], at[1])


## 타일 → 화면(타일 가운데)
static func to_screen(at: Vector2, scene := "lane") -> Vector2:
	return origin(scene) + Vector2(at.x - at.y, at.x + at.y) * tile() / 2.0


## 화면 → 타일(소수). 반올림하면 눌린 타일이 된다
static func to_tile(at: Vector2, scene := "lane") -> Vector2:
	var p := (at - origin(scene)) / tile() * 2.0
	return Vector2(p.x + p.y, p.y - p.x) / 2.0


static func tile_at(at: Vector2, scene := "lane") -> Vector2i:
	return Vector2i(to_tile(at, scene).round())


## 눌린 깊이를 편 땅 위의 거리(화면 가로 px 기준)
static func distance(a: Vector2, b: Vector2) -> float:
	return ((b - a) / Vector2(1.0, DEPTH)).length()


## 화면 방향 → 여덟 방향 번호. 0은 앞(화면 아래), 2는 오른쪽, 4는 뒤, 6은 왼쪽
static func facing(direction: Vector2, ways := 8) -> int:
	return posmod(roundi(atan2(direction.x, direction.y / DEPTH) / (TAU / ways)), ways)


## 방향 번호 → 화면 방향
static func toward(way: int) -> Vector2:
	var turn := way * TAU / 8.0
	return Vector2(sin(turn), cos(turn) * DEPTH).normalized()
