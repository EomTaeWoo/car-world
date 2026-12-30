extends Node2D
## 시상대: 결승선을 지난 모두가 함께 올라선다. 순위 없이 별만 있고, 뒤에서 체커 깃발이 펄럭인다.

const PODIUM := preload("res://assets/sprites/podium.webp")
const SIZE := 1.1
const UNIT := 150.0 * SIZE               # 그림의 1단위(px)
## 자리: 가운데, 왼쪽, 오른쪽의 윗면 가운데(원점은 가운데 바닥)
const TOPS: Array[Vector2] = [Vector2(0, -0.95), Vector2(-2.5, -0.64), Vector2(2.5, -0.64)]

var _time := 0.0


func _ready() -> void:
	var s := Sprite2D.new()
	s.texture = PODIUM
	s.offset = Vector2(0, -65)
	s.scale = Vector2(SIZE, SIZE)
	s.show_behind_parent = true
	add_child(s)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


static func top(i: int) -> Vector2:
	return TOPS[i] * UNIT + Vector2(0, 18)


func _draw() -> void:
	for side: float in [-1.0, 1.0]:
		wave(self, Vector2(side * 655.0, 40.0), 330.0, _time, side)


## 펄럭이는 체커 깃발. foot은 깃대 밑동
static func wave(on: CanvasItem, foot: Vector2, tall: float, time: float, side := 1.0) -> void:
	on.draw_line(foot, foot - Vector2(0, tall), Color("8f8a9e"), 11.0, true)
	on.draw_circle(foot - Vector2(0, tall + 6.0), 11.0, Color("ffc93d"), true, -1.0, true)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for x in 6:
		for y in 4:
			var first := points.size()
			for c: Vector2 in [Vector2(x, y), Vector2(x + 1, y), Vector2(x + 1, y + 1), Vector2(x, y + 1)]:
				points.append(foot + Vector2(side * c.x * 25.0, -tall + 8.0 + c.y * 25.0 + sin(time * 6.0 - c.x * 0.9) * c.x * 3.4))
				colors.append((Color("2f2d38") if (x + y) % 2 else Color.WHITE).darkened(0.1 * maxf(0.0, cos(time * 6.0 - c.x * 0.9))))
			order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), order, points, colors)
