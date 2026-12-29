extends Button
## 아이 손에 맞춘 큰 둥근 그림 버튼. 누르면 살짝 눌리고 소리가 난다.

@export var picture: Texture2D:
	set(value):
		picture = value
		queue_redraw()
@export var color := Color("5cb8ff")


func _ready() -> void:
	pivot_offset = size / 2.0
	focus_mode = Control.FOCUS_NONE      # 키보드는 Esc(뒤로)·M(소리)을 쓴다
	flat = true
	button_down.connect(func() -> void: _squash(0.88))
	button_up.connect(func() -> void: _squash(1.0))
	pressed.connect(func() -> void: Sound.play("tap"))


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(size.y / 2.0))
	box.corner_detail = 16
	box.border_color = Color.WHITE
	box.set_border_width_all(8)
	box.shadow_color = Color(0.2, 0.2, 0.3, 0.2)
	box.shadow_size = 6
	box.shadow_offset = Vector2(0, 5)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	if picture:
		var side := size.y * 0.62
		draw_texture_rect(picture, Rect2(size / 2.0 - Vector2(side, side) / 2.0, Vector2(side, side)), false)


func _squash(to: float) -> void:
	create_tween().tween_property(self, "scale", Vector2(to, to), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
