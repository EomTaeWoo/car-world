extends Button
## 꾹 누르고 있어야 되는 버튼(부모용). 누르는 동안 테두리가 차오르고, 다 차면 `held`. 톡 누르면 아무 일도 없다.

signal held

const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")

var picture: Texture2D
var words := ""
var seconds := 2.0
var fill := Color(1, 1, 1, 0.8)
var ink := Color("4a4458")
var ring := Color("ff9f45")
var progress := 0.0                      # 0~1


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _process(delta: float) -> void:
	var before := progress
	if button_pressed and is_visible_in_tree():
		if progress < 1.0:
			progress = minf(1.0, progress + delta / seconds)
			if progress == 1.0:
				Sound.play("fit")
				held.emit()
	else:
		progress = 0.0
	if before != progress:
		queue_redraw()


func _draw() -> void:
	var round := int(size.y / 2.0)
	_box(Rect2(Vector2.ZERO, size), fill, round)
	if progress > 0.0:                   # 왼쪽부터 차오른다
		var wide := maxf(size.y, size.x * progress)
		if size.x == size.y:
			draw_arc(size / 2.0, size.x / 2.0 - 5.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 48, ring, 10.0, true)
		else:
			_box(Rect2(0, 0, wide, size.y), ring, round)
	if picture:
		var room := size.y - 36.0
		draw_texture_rect(picture, Rect2((size - Vector2(room, room)) / 2.0, Vector2(room, room)), false)
	if words != "":
		draw_string(FONT, Vector2(0, size.y / 2.0 + 15), words, HORIZONTAL_ALIGNMENT_CENTER, size.x, 42, ink)


func _box(rect: Rect2, color: Color, corner: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(corner)
	box.corner_detail = 16
	draw_style_box(box, rect)
