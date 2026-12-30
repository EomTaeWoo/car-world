extends RefCounted
## 자동차의 무게감: 출발하면 앞이 들리고 멈추면 앞으로 숙였다가 출렁이며 돌아온다. 달리면 뒤로 먼지가 인다.
## 내 자동차와 친구 자동차가 함께 쓴다.

const Glow := preload("res://scripts/glow.gd")
const PUFFS := 9                         # 자동차 한 대의 먼지 상한
const LIFE := 0.55

var lean := 0.0                          # 차체 기울기(라디안). 앞이 들리면 양수
var puffs: Array[Dictionary] = []

var _swing := 0.0
var _speed := 0.0
var _last := Vector2.INF
var _next := 0.0


## 매 프레임 부른다. rolling은 자리가 그대로여도 달리는 빠르기(경주에서는 배경이 움직인다).
func update(at: Vector2, rolling: float, delta: float) -> void:
	if delta <= 0.0:
		return
	var moved := at.distance_to(_last) / delta if _last != Vector2.INF else 0.0
	var staying := moved < 1.0
	_last = at
	var now := minf(1600.0, rolling if staying else moved) if rolling > 0.0 else 0.0
	var push := clampf((now - _speed) / delta / 2600.0, -1.0, 1.0)
	_speed = now
	var pull := push * 13.0 - lean * 170.0 - _swing * 11.0        # 용수철
	_swing += pull * minf(delta, 0.033)
	lean = clampf(lean + _swing * minf(delta, 0.033), -0.09, 0.09)
	_next -= delta
	if now > 260.0 and _next <= 0.0 and puffs.size() < PUFFS:
		_next = randf_range(0.035, 0.07)
		puffs.append({"age": 0.0, "x": at.x, "y": at.y + randf_range(-10.0, 6.0), "size": randf_range(16.0, 30.0), "drift": -now * 0.42 if staying else 0.0})
	for p in puffs:
		p.age += delta
		p.x += p.drift * delta
	while not puffs.is_empty() and puffs[0].age > LIFE:
		puffs.pop_front()


## 자동차가 선 자리(원점) 기준으로 그린다. facing은 달리는 방향, how_big은 자동차 노드의 크기
func draw(on: CanvasItem, at: Vector2, facing: Vector2, how_big: float) -> void:
	for p in puffs:
		var t: float = p.age / LIFE
		var from := (Vector2(p.x, p.y) - at) / how_big - facing * 150.0
		var at_now := from - Vector2(0, 12.0 + t * 34.0)
		var fade := (1.0 - t) * (1.0 - t * 0.3)      # 아래는 흙빛, 위는 햇빛을 받아 밝은 두 겹 먼지
		Glow.dot(on, at_now + Vector2(3, 5), p.size * (0.8 + t), Color(0.93, 0.83, 0.66, 0.35 * fade))
		Glow.dot(on, at_now, p.size * (0.7 + t), Color(1.0, 0.97, 0.9, 0.6 * fade))
