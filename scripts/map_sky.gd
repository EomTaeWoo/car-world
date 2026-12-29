extends Node2D
## 월드맵 위의 움직임: 바다 위 구름과 섬에 드리운 그림자, 새, 물결의 반짝임. 마을 그림을 가리지 않게 구름은 바다 쪽으로 지난다.

const Scenery := preload("res://scripts/scenery.gd")
const CLOUD := preload("res://assets/sprites/cloud.webp")
const Glow := preload("res://scripts/glow.gd")
const STAR := preload("res://assets/sprites/star.svg")
const LANES: Array[Vector2] = [Vector2(-150, 1.0), Vector2(985, 0.8), Vector2(-100, 0.7), Vector2(1010, 0.95)]      # 높이와 크기
const GLINTS: Array[Vector2] = [Vector2(120, 330), Vector2(40, 560), Vector2(1880, 560), Vector2(1840, 340), Vector2(960, 1010), Vector2(420, 130), Vector2(-120, 420), Vector2(2040, 300)]
const PONDS: Array[Vector2] = [Vector2(252, 636), Vector2(1668, 636)]      # 섬의 연못에 비친 햇빛

const WAVES: Array[Vector2] = [Vector2(-60, 250), Vector2(40, 990), Vector2(1900, 230), Vector2(1880, 1000), Vector2(620, 110), Vector2(1330, 130), Vector2(-180, 640), Vector2(2080, 620)]

var _drift: Array = Scenery.Data.SEASONS[Scenery.season()].map
var _time := randf() * 30.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func count() -> int:
	return LANES.size() * 2 + GLINTS.size() + PONDS.size() + WAVES.size() + 3 + _drift[1]


func _draw() -> void:
	for i in GLINTS.size():
		var a := maxf(0.0, sin(_time * 1.6 + i * 1.9))
		draw_line(GLINTS[i] - Vector2(26 * a, 0), GLINTS[i] + Vector2(26 * a, 0), Color(1, 1, 1, a * 0.8), 6.0, true)
	for i in PONDS.size():               # 물 위에 누운 빛줄기가 천천히 흔들린다
		var wide := 74.0 + sin(_time * 0.9 + i * 2.0) * 10.0
		for k in 3:
			var far := wide * (1.0 - k * 0.28)
			draw_texture_rect(Glow.soft(), Rect2(PONDS[i] + Vector2(sin(_time * 1.1 + k + i) * 7.0 - far, -16.0 + k * 13.0), Vector2(far * 2.0, 12.0)), false, Color(1.0, 0.99, 0.86, 0.6))
	for i in WAVES.size():               # 밀려왔다 사라지는 물결
		var t := fposmod(_time * 0.22 + i * 0.37, 1.0)
		var at := WAVES[i] + Vector2(sin(i * 2.0) * 20.0, -t * 26.0)
		for k in 2:
			draw_arc(at + Vector2(k * 46.0, 0), 25.0, PI * 1.15, PI * 1.85, 10, Color(1, 1, 1, 0.55 * sin(t * PI)), 6.0, true)
	for shade in [true, false]:
		for i in LANES.size():
			var wide := 420.0 * LANES[i].y
			var at := Vector2(fposmod(i * 830.0 + _time * 24.0 * LANES[i].y, 3000.0) - 760.0, LANES[i].x)
			if shade:
				draw_texture_rect(CLOUD, Rect2(at + Vector2(60, 150), Vector2(wide, wide * 0.4)), false, Color(0.05, 0.2, 0.3, 0.13))
			else:
				draw_texture_rect(CLOUD, Rect2(at, Vector2(wide, wide * 0.5625)), false, Color(1, 1, 1, 0.94))
	for i: int in _drift[1]:             # 계절마다 꽃잎, 잎, 단풍, 눈
		var t := fposmod(_time * (0.05 + i % 4 * 0.01) + i * 0.618, 1.0)
		var at := Vector2(fposmod(i * 283.0, 2300.0) - 300.0 + t * 420.0 + sin(_time * 1.3 + i) * 36.0, -60.0 + t * 1200.0)
		var color := Color(Color(_drift[2][i % _drift[2].size()]), 0.9 * minf(1.0, (1.0 - t) * 6.0))
		if _drift[0] == "snow":
			Glow.dot(self, at, 5.0 + i % 3 * 2.5, color)
		else:
			draw_set_transform(at, _time * 0.8 + i, Vector2(1.0, 0.3 + 0.7 * absf(cos(_time * 2.0 + i))))
			Glow.dot(self, Vector2.ZERO, 9.0, color)
	draw_set_transform(Vector2.ZERO)
	Scenery.birds(self, 3, _time, 330.0, 66.0)
