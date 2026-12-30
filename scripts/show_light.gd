extends Node2D
## 새 자동차가 나올 때 뒤에서 천천히 도는 무대 조명. 부드럽게 밝아졌다 사라지고, 번쩍이지 않는다.

const Glow := preload("res://scripts/glow.gd")
const RAYS := 9
const LONG := 620.0
const TURN := 0.35                       # 1초에 도는 각도(라디안)

var _time := 0.0
var _life := 1.0


func _init(at: Vector2, seconds: float) -> void:
	position = at
	_life = seconds
	material = Glow.adding()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _time > _life:
		queue_free()


## 0에서 시작해 부드럽게 1이 되었다가 0으로 돌아간다
func strength() -> float:
	return smoothstep(0.0, 0.35, _time) * (1.0 - smoothstep(_life - 0.6, _life, _time))


func _draw() -> void:
	var now := strength()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for i in RAYS:
		var angle := TAU * i / RAYS + _time * TURN
		for corner: Array in [[Vector2.ZERO, 0.42], [Vector2.from_angle(angle - 0.17) * LONG, 0.0], [Vector2.from_angle(angle + 0.17) * LONG, 0.0]]:
			order.append(points.size())
			points.append(corner[0])
			colors.append(Color(1.0, 0.86, 0.45, corner[1] * now))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), order, points, colors)
	draw_texture_rect(Glow.soft(), Rect2(-420, -420, 840, 840), false, Color(1.0, 0.9, 0.6, 0.5 * now))
