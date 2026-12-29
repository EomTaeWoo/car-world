extends Node2D
## 월드맵 위의 움직임: 바다 위 구름과 섬에 드리운 그림자, 새, 물결의 반짝임. 마을 그림을 가리지 않게 구름은 바다 쪽으로 지난다.

const Scenery := preload("res://scripts/scenery.gd")
const CLOUD := preload("res://assets/sprites/cloud.webp")
const STAR := preload("res://assets/sprites/star.svg")
const LANES: Array[Vector2] = [Vector2(-150, 1.0), Vector2(955, 0.85), Vector2(-100, 0.7), Vector2(990, 1.1)]      # 높이와 크기
const GLINTS: Array[Vector2] = [Vector2(60, 180), Vector2(30, 640), Vector2(1880, 560), Vector2(1840, 850), Vector2(1000, 25), Vector2(250, 60), Vector2(-120, 420), Vector2(2040, 300)]

var _time := randf() * 30.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func count() -> int:
	return LANES.size() * 2 + GLINTS.size() + 3


func _draw() -> void:
	for i in GLINTS.size():
		var a := maxf(0.0, sin(_time * 1.6 + i * 1.9))
		draw_line(GLINTS[i] - Vector2(26 * a, 0), GLINTS[i] + Vector2(26 * a, 0), Color(1, 1, 1, a * 0.8), 6.0, true)
	for shade in [true, false]:
		for i in LANES.size():
			var wide := 420.0 * LANES[i].y
			var at := Vector2(fposmod(i * 830.0 + _time * 24.0 * LANES[i].y, 3000.0) - 760.0, LANES[i].x)
			if shade:
				draw_texture_rect(CLOUD, Rect2(at + Vector2(60, 150), Vector2(wide, wide * 0.4)), false, Color(0.05, 0.2, 0.3, 0.13))
			else:
				draw_texture_rect(CLOUD, Rect2(at, Vector2(wide, wide * 0.5625)), false, Color(1, 1, 1, 0.94))
	Scenery.birds(self, 3, _time, 330.0, 66.0)
