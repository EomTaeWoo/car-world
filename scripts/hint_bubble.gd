extends Node2D
## 그림 말풍선 "🔒 → 이 마을 먼저!". 원점은 꼬리 끝. 잠시 뒤 저절로 사라진다.

const World := preload("res://data/world_data.gd")
const SIZE := Vector2(470, 190)
const SHOW_TIME := 2.8
const LOCK := preload("res://assets/sprites/lock.svg")

const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")

var village := {}                        # 먼저 가야 할 마을
var _tween: Tween


func _ready() -> void:
	hide()


## at: 꼬리 끝(월드맵 좌표), target: 안내할 마을
func popup(at: Vector2, target: Dictionary) -> void:
	position = at
	village = target
	show()
	queue_redraw()
	if _tween:
		_tween.kill()
	scale = Vector2(0.3, 0.3)
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(SHOW_TIME)
	_tween.tween_property(self, "modulate:a", 0.0, 0.3)
	_tween.tween_callback(hide)


func dismiss() -> void:
	if _tween:
		_tween.kill()
	hide()


func _draw() -> void:
	if village.is_empty():
		return
	# 화면 옆으로 나가지 않게 몸통만 안쪽으로 민다
	var left := clampf(position.x - SIZE.x / 2.0, 20.0, World.SIZE.x - SIZE.x - 20.0) - position.x
	var rect := Rect2(Vector2(left, -SIZE.y - 28), SIZE)
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE
	box.set_corner_radius_all(44)
	box.corner_detail = 16
	box.shadow_color = Color(0.2, 0.2, 0.3, 0.2)
	box.shadow_size = 8
	draw_colored_polygon(PackedVector2Array([Vector2(-24, -34), Vector2(24, -34), Vector2.ZERO]), Color.WHITE)
	draw_style_box(box, rect)
	var o := rect.position
	draw_texture_rect(LOCK, Rect2(o + Vector2(70, 14), Vector2(90, 105)), false)
	var arrow := o + Vector2(196, 70)
	draw_line(arrow, arrow + Vector2(52, 0), village.color, 14.0, true)
	draw_colored_polygon(PackedVector2Array([arrow + Vector2(46, -24), arrow + Vector2(82, 0), arrow + Vector2(46, 24)]), village.color)
	draw_texture_rect(load("res://assets/sprites/village_%s.webp" % village.id), Rect2(o + Vector2(284, 4), Vector2(150, 129)), false)
	draw_string(FONT, o + Vector2(0, 166), "%s 먼저 가요!" % village.name, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 38, World.INK)
