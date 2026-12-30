extends Node2D
## 밤에 자동차가 켜는 불: 땅 위로 뻗는 전조등 빛줄기(차체 뒤에 그린다)와 후미등의 번짐(차체 앞에 그린다).
## 자동차(car.gd, npc_car.gd)의 자식으로 붙인다. 바라보는 방향을 따라 돈다.

const Glow := preload("res://scripts/glow.gd")
const Iso := preload("res://scripts/iso.gd")
const REACH := 5.2                       # 빛줄기의 길이(모델 단위)
const START := 1.15                      # 차체 앞 끝
const LAMP := Color(1.0, 0.93, 0.66, 0.5)
const TAIL := Color(1.0, 0.25, 0.2, 0.75)
const STEPS := 4                         # 빛줄기를 가로로 나눈 칸(가장자리가 부드럽다)
const UNIT := 159.0                      # 자동차 그림에서 모델 1단위(px)

var shapes := 0                          # 그린 빛줄기 수(테스트가 본다)

var _tails: Node2D
var _way := -1


func _init() -> void:
	material = Glow.adding()
	show_behind_parent = true


func _ready() -> void:
	_tails = Node2D.new()
	_tails.material = Glow.adding()
	_tails.draw.connect(_draw_tails)
	get_parent().add_child.call_deferred(_tails)


## 방향이 바뀔 때만 다시 그린다
func _process(_delta: float) -> void:
	var way := Iso.facing(get_parent().heading)
	if way != _way:
		_way = way
		queue_redraw()
		_tails.queue_redraw()


## 땅 위의 자리(앞으로 along, 옆으로 side, 높이 up. 모델 단위) → 화면
func _at(along: float, side: float, up := 0.0) -> Vector2:
	var turn := _way * TAU / 8.0
	var ahead := Vector2(sin(turn), cos(turn))
	var p := ahead * along + ahead.orthogonal() * side
	return Vector2(p.x, p.y * Iso.DEPTH - up * cos(deg_to_rad(30.0))) * UNIT


func _draw() -> void:
	shapes = 0
	if _way < 0:
		return
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var faces := PackedInt32Array()
	for lamp: float in [-0.5, 0.5]:
		shapes += 1
		for row in 3:                    # 앞쪽으로 갈수록 넓고 옅다
			var t: float = [0.0, 0.35, 1.0][row]
			var wide := lerpf(0.2, 1.25, t)
			for k in STEPS + 1:
				var across := k * 2.0 / STEPS - 1.0
				if row < 2 and k < STEPS:
					var n := points.size()
					faces.append_array([n, n + 1, n + STEPS + 1, n + 1, n + STEPS + 2, n + STEPS + 1])
				points.append(_at(lerpf(START, REACH, t), lamp * (1.0 + t * 0.5) + across * wide, lerpf(0.45, 0.0, minf(1.0, t * 2.0))))
				colors.append(Color(LAMP, LAMP.a * [1.0, 0.62, 0.0][row] * (1.0 - across * across)))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), faces, points, colors)


## 후미등은 뒤가 보일 때, 전조등의 심지는 앞이 보일 때
func _draw_tails() -> void:
	if _way < 0:
		return
	var back := _way in [3, 4, 5]
	if not back and _way in [2, 6]:
		return
	for side: float in [-0.62, 0.62]:
		var at := _at(-1.3, side, 0.8) if back else _at(1.35, side, 0.42)
		var r := 74.0 if back else 58.0
		_tails.draw_texture_rect(Glow.soft(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, TAIL if back else Color(LAMP, 0.7))
