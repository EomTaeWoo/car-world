extends Node2D
## 날아가는 코인·별: 휘어진 길을 부드럽게 날며 반짝이는 꼬리를 남긴다. 다 가면 landed를 보내고 사라진다.

signal landed

const Glow := preload("res://scripts/glow.gd")
const TAIL := 7
const GHOSTS := 3                        # 지나온 자리에 옅게 남는 같은 그림

var _picture: Texture2D
var _from: Vector2
var _bend: Vector2
var _to: Vector2
var _size: float
var _t := 0.0


static func send(parent: Node, picture: Texture2D, from: Vector2, to: Vector2, how_big: float, seconds := 0.65) -> Node2D:
	var f := new()
	f._picture = picture
	f._from = from
	f._to = to
	f._size = how_big
	f._bend = (from + to) / 2.0 + Vector2(randf_range(-120.0, 120.0), -absf(from.x - to.x) * 0.22 - 90.0)
	f.z_index = 40
	parent.add_child(f)
	var go := f.create_tween()
	go.tween_method(f._place, 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	go.tween_callback(func() -> void:
		f.landed.emit()
		f.queue_free())
	return f


func _place(t: float) -> void:
	_t = t
	queue_redraw()


func _at(t: float) -> Vector2:
	return _from.lerp(_bend, t).lerp(_bend.lerp(_to, t), t)


func _draw() -> void:
	for i in range(TAIL, 0, -1):
		var back := _t - i * 0.035
		if back > 0.0:
			Glow.dot(self, _at(back), 20.0 * (1.0 - float(i) / (TAIL + 1)), Color(1.0, 0.9, 0.45, 0.5 * (1.0 - float(i) / (TAIL + 1))))
	var half := _picture.get_size() * lerpf(_size, 0.42, _t) / 2.0
	for i in range(GHOSTS, 0, -1):
		var back := _t - i * 0.05
		if back > 0.0:
			draw_set_transform(_at(back), sin(back * TAU) * 0.25, Vector2.ONE * (1.0 - i * 0.12))
			draw_texture_rect(_picture, Rect2(-half, half * 2.0), false, Color(1, 1, 1, 0.42 - i * 0.11))
	draw_set_transform(_at(_t), sin(_t * TAU) * 0.25, Vector2.ONE)
	draw_texture_rect(_picture, Rect2(-half, half * 2.0), false)
