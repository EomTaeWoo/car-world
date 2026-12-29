extends Node2D
## 폭죽: 별과 색종이가 터져 나와 떨어진다. 다 떨어지면 스스로 사라진다.

const STAR := preload("res://assets/sprites/star.svg")
const COLORS: Array[Color] = [Color("ffd93d"), Color("ff7fa6"), Color("5cb8ff"), Color("7ed957"), Color("b98af7"), Color("ff9f45")]
const LIFE := 2.2

var _bits: Array[Dictionary] = []
var _time := 0.0


static func fire(parent: Node, at: Vector2, count := 36, power := 900.0) -> void:
	var burst := new()
	burst.position = at
	burst.z_index = 15
	for i in count:
		var angle := randf_range(-PI, 0.0)
		burst._bits.append({"v": Vector2.from_angle(angle) * randf_range(0.35, 1.0) * power, "star": i % 3 == 0,
			"color": COLORS[i % COLORS.size()], "spin": randf_range(-6.0, 6.0), "size": randf_range(22.0, 44.0)})
	parent.add_child(burst)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	if _time > LIFE:
		queue_free()


func _draw() -> void:
	var fade := clampf((LIFE - _time) * 2.0, 0.0, 1.0)
	for b in _bits:
		var at: Vector2 = b.v * _time + Vector2(0, 620.0) * _time * _time
		draw_set_transform(at, b.spin * _time, Vector2.ONE)
		var half: float = b.size / 2.0
		if b.star:
			draw_texture_rect(STAR, Rect2(-half * 1.5, -half * 1.5, half * 3.0, half * 3.0), false, Color(1, 1, 1, fade))
		else:
			draw_rect(Rect2(-half * 0.5, -half * 0.3, half, half * 0.6), Color(b.color, fade))
