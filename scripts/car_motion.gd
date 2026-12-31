extends RefCounted
## 자동차의 무게감과 탄성: 출발하면 뒤로 젖혀지고 멈추면 앞으로 쏠렸다가 출렁이며 돌아온다. 돌 때는 바깥으로 기울고,
## 달리는 동안과 멈춘 뒤에 말랑하게 눌렸다 펴진다. 바퀴는 땅에 붙은 채 몸만 움직인다. 달리면 뒤로 먼지가 인다.
## 내 자동차와 친구 자동차가 함께 쓴다.

const Glow := preload("res://scripts/glow.gd")
const PUFFS := 9                         # 자동차 한 대의 먼지 상한
const LIFE := 0.55
const MOST_LEAN := 0.12                  # 기울기의 상한. 얼굴이 또렷이 보이는 만큼만 기운다
const MOST_SQUASH := 0.09

var body := 1.0                          # 몸을 쓰는 성격. 듬직한 트럭은 작고 씩씩한 소방차는 크다
var lean := 0.0                          # 차체 기울기(라디안). 앞이 들리면 양수
var roll := 0.0                          # 돌 때 옆으로 쏠린 정도(라디안). 화면 오른쪽이 양수
var squash := 0.0                        # 눌림(음수)과 펴짐(양수)의 비율
var puffs: Array[Dictionary] = []

var _swing := 0.0
var _roll_swing := 0.0
var _squash_swing := 0.0
var _bump := 0.0
var _way := Vector2.ZERO
var _speed := 0.0
var _last := Vector2.INF
var _next := 0.0


## 매 프레임 부른다. rolling은 자리가 그대로여도 달리는 빠르기(경주에서는 배경이 움직인다).
func update(at: Vector2, rolling: float, delta: float, heading := Vector2.ZERO) -> void:
	if delta <= 0.0:
		return
	var moved := at.distance_to(_last) / delta if _last != Vector2.INF else 0.0
	var staying := moved < 1.0
	_last = at
	var now := minf(1600.0, rolling if staying else moved) if rolling > 0.0 else 0.0
	var push := now - _speed             # 빨라진 만큼(px/초)
	_speed = now
	var tick := minf(delta, 0.033)
	_swing += push * 0.0024 - (lean * 190.0 + _swing * 9.0) * tick        # 용수철
	lean = clampf(lean + _swing * tick, -MOST_LEAN, MOST_LEAN)
	var way := heading.normalized()
	var turned := (_way - way) if _way != Vector2.ZERO else Vector2.ZERO      # 몸은 도는 쪽의 바깥으로 쏠린다
	_way = way
	_roll_swing += clampf(turned.x, -0.5, 0.5) * 2.4 * clampf(now / 300.0, 0.3, 1.0) + (-roll * 210.0 - _roll_swing * 9.0) * tick
	roll = clampf(roll + _roll_swing * tick, -MOST_LEAN, MOST_LEAN)
	_bump -= delta
	if now > 60.0 and _bump <= 0.0:      # 길의 작은 굴곡
		_bump = randf_range(0.16, 0.3)
		_squash_swing -= randf_range(0.5, 1.0)
	_squash_swing -= absf(push) * 0.0012 + (squash * 420.0 + _squash_swing * 9.0) * tick + turned.length() * 0.5
	squash = clampf(squash + _squash_swing * tick, -MOST_SQUASH, MOST_SQUASH)
	_next -= delta
	if now > 260.0 and _next <= 0.0 and puffs.size() < PUFFS:
		_next = randf_range(0.035, 0.07)
		var side := signf(snappedf(way.x, 0.01))      # 앞뒤를 보고 달리면 먼지는 두 바퀴 뒤에서 제자리에 인다
		puffs.append({"age": 0.0, "x": at.x + (0.0 if side != 0.0 else [-110.0, 110.0].pick_random()), "y": at.y + randf_range(-10.0, 6.0), "size": randf_range(16.0, 30.0), "drift": -now * 0.42 * absf(side) if staying else 0.0})
	for p in puffs:
		p.age += delta
		p.x += p.drift * delta
	while not puffs.is_empty() and puffs[0].age > LIFE:
		puffs.pop_front()


## 뛰어올랐다가 내려앉을 때처럼 툭 눌러 준다
func press(how_hard: float) -> void:
	_squash_swing -= how_hard


## 그림에 몸의 움직임을 입힌다. side는 앞이 화면 오른쪽이면 1, 왼쪽이면 -1, 앞뒤를 보면 0. 발밑은 그대로 있다
func pose(sprite: Node2D, side: float) -> void:
	sprite.rotation += -lean * 0.35 * side * body
	sprite.skew = -lean * 1.1 * side * minf(body, 1.1) + roll * minf(body, 1.1)
	sprite.scale *= Vector2(1.0 - squash * 0.55, 1.0 + squash)


## 자동차가 선 자리(원점) 기준으로 그린다. facing은 달리는 방향, how_big은 자동차 노드의 크기
func draw(on: CanvasItem, at: Vector2, facing: Vector2, how_big: float) -> void:
	for p in puffs:
		var t: float = p.age / LIFE
		var from := (Vector2(p.x, p.y) - at) / how_big - facing * 150.0
		var at_now := from - Vector2(0, 12.0 + t * 34.0)
		var fade := (1.0 - t) * (1.0 - t * 0.3)      # 아래는 흙빛, 위는 햇빛을 받아 밝은 두 겹 먼지
		Glow.dot(on, at_now + Vector2(3, 5), p.size * (0.8 + t), Color(0.93, 0.83, 0.66, 0.35 * fade))
		Glow.dot(on, at_now, p.size * (0.7 + t), Color(1.0, 0.97, 0.9, 0.6 * fade))
