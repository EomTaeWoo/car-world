extends Node2D
## 비스듬히 내려오는 햇살 줄기. 천천히 밝아졌다 옅어진다. 줄기 모두를 한 번에 그린다.

const Data := preload("res://data/light_data.gd")
const Glow := preload("res://scripts/glow.gd")

var color := Color(Data.RAY)
var beams: Array = []                    # [위쪽 가운데, 아래쪽 가운데, 위쪽 폭, 아래쪽 폭]

var _time := randf() * 20.0


func _init(list: Array, tint := Data.RAY) -> void:
	beams = list
	color = Color(tint)
	material = Glow.adding()


## 화면 오른쪽 위에서 쏟아지는 줄기 many개
static func sky(many: int, tint := Data.RAY) -> Node2D:
	var list := []
	for i in many:
		var x := 2050.0 - i * 330.0
		list.append([Vector2(x, -200), Vector2(x - 760.0, 1080.0 - i * 60.0), 70.0 + i % 3 * 34.0, 230.0 + i % 2 * 90.0])
	return new(list, tint)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var faces := PackedInt32Array()
	for i in beams.size():
		var b: Array = beams[i]
		var power := Data.RAY_ALPHA * (0.72 + 0.28 * sin(_time * 0.45 + i * 1.9))
		for row in 3:
			var t := row / 2.0
			for side: float in [-1.0, 0.0, 1.0]:
				if row < 2 and side < 1.0:
					var n := points.size()
					faces.append_array([n, n + 1, n + 3, n + 1, n + 4, n + 3])
				points.append((b[0] as Vector2).lerp(b[1], t) + Vector2(side * lerpf(b[2], b[3], t), 0))
				colors.append(Color(color, 0.0 if side != 0.0 else power * [1.0, 0.75, 0.0][row]))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), faces, points, colors)
