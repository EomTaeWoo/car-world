extends Node2D
## 폭죽: 번쩍하고 고리가 퍼지며, 별과 색종이·리본이 터져 나와 팔랑팔랑 떨어진다. 다 떨어지면 스스로 사라진다.
## 화면에 떠 있는 조각은 미션의 조각(sparks.gd)까지 모두 합쳐 MOST개를 넘지 않고, 그림 한 장으로 한 번에 그린다(폰에서 끊기지 않게).

const Data := preload("res://data/juice_data.gd")
const Glow := preload("res://scripts/glow.gd")
const SHEET := preload("res://assets/sprites/sparks.svg")
const CELLS := [0, 7, 7, 6]              # 조각 종류마다 그림 칸: 별, 색종이 둘, 동그라미
const COLORS: Array[Color] = [Color("ffd93d"), Color("ff7fa6"), Color("5cb8ff"), Color("7ed957"), Color("b98af7"), Color("ff9f45")]
const LIFE := 2.4
const MOST := Data.BITS_MOST

static var alive := 0

var _bits: Array[Dictionary] = []
var _time := 0.0
var _ring := 0.0                         # 고리가 퍼지는 크기


static func fire(parent: Node, at: Vector2, count := 36, power := 900.0) -> void:
	var burst := new()
	burst.position = at
	burst.z_index = 15
	burst._ring = power * 0.28
	count = maxi(0, mini(count, MOST - alive))
	for i in count:
		var angle := randf_range(-PI, 0.0)
		burst._bits.append({"v": Vector2.from_angle(angle) * randf_range(0.45, 1.25) * power, "kind": i % 4,
			"color": COLORS[i % COLORS.size()], "spin": randf_range(-6.0, 6.0), "size": randf_range(22.0, 46.0), "sway": randf_range(0.0, TAU)})
	alive += burst._bits.size()
	parent.add_child(burst)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		alive -= _bits.size()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _time > LIFE:
		queue_free()


func _draw() -> void:
	if _time < 0.35:
		var t := _time / 0.35
		Glow.dot(self, Vector2.ZERO, _ring * 0.55 * (1.0 - t), Color(1.0, 0.97, 0.75, 0.7 * (1.0 - t)))
		draw_arc(Vector2.ZERO, _ring * (0.3 + t), 0.0, TAU, 40, Color(1.0, 0.93, 0.6, 1.0 - t), 14.0 * (1.0 - t) + 1.0, true)
	var fade := clampf((LIFE - _time) * 2.0, 0.0, 1.0)
	var slow := (1.0 - exp(-2.2 * _time)) / 2.2          # 공기에 걸려 빨리 느려진다
	for b in _bits:
		var at: Vector2 = b.v * slow * 1.35 + Vector2(sin(_time * 4.0 + b.sway) * 26.0 * _time, 300.0 * _time * _time)
		var half: float = b.size / 2.0
		var cell := Rect2((CELLS[b.kind] % 4) * 100.0, (CELLS[b.kind] / 4) * 100.0, 100.0, 100.0)
		if b.kind == 0:
			draw_set_transform(at, b.spin * _time, Vector2.ONE * (0.8 + 0.25 * sin(_time * 12.0 + b.sway)))
			half *= 1.6
		else:
			draw_set_transform(at, b.spin * _time, Vector2(1.0, cos(_time * 9.0 + b.sway)))      # 뒤집히며 떨어진다
			half *= 0.5 if b.kind == 3 else 0.8
		draw_texture_rect_region(SHEET, Rect2(-half, -half, half * 2.0, half * 2.0), cell, Color(Color.WHITE if b.kind == 0 else b.color, fade))
