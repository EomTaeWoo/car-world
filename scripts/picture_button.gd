extends Button
## 그림이 든 하얀 둥근 카드 버튼(미션 카드, 타이어 보기, 색 고르기). 누르면 눌리고, 틀리면 부드럽게 흔들린다.

static var keys := false                 # 마지막 입력이 키보드인지. 그때만 고른 곳에 테두리를 보인다

var picture: Texture2D
var fill := Color.WHITE
var margin := 22.0
var caption := ""
var room_below := 0.0                    # 그림 아래에 비워 둘 높이(값 자리)
var badge: Texture2D                     # 오른쪽 위에 붙는 작은 그림(깬 미션의 별)
var shadow := false                      # 그림을 그림자로 보인다(아직 없는 것)
var pulse := false                       # "이걸 눌러요" 하고 커졌다 작아진다
var silent := false

var _time := 0.0
var _press := 1.0
var form := Vector2.ONE                  # 눌렸다 펴지는 모양. boing()이 움직인다
var _even := 1.0
var _shake: Tween
var _drawn := []


func _init(with: Texture2D = null, at := Vector2.ZERO, how_big := Vector2(200, 200)) -> void:
	picture = with
	size = how_big
	position = at
	pivot_offset = how_big / 2.0
	flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())


func _ready() -> void:
	button_down.connect(func() -> void: _press = 0.9)
	button_up.connect(func() -> void: _press = 1.0)
	pressed.connect(func() -> void:
		if not silent:
			Sound.play("tap"))


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		keys = event is InputEventKey


func _process(delta: float) -> void:
	_time += delta
	var goal := _press * (1.0 + (sin(_time * 5.0) * 0.045 if pulse else 0.0))
	_even = lerpf(_even, goal, minf(1.0, delta * 18.0))
	scale = form * _even
	var now := _looks()
	if now != _drawn:                    # 바뀌었을 때만 다시 그린다
		_drawn = now
		queue_redraw()


## 그림이 달라지는 값들. 더 그리는 자식은 덧붙인다
func _looks() -> Array:
	return [picture, fill, size, margin, caption, room_below, badge, shadow, keys and has_focus()]


## 맞혔을 때: 말랑하게 눌렸다 늘어났다 돌아온다
func boing(how_much := 0.2) -> void:
	var tween := create_tween()
	for step: Array in [[how_much, 0.09], [-how_much * 0.6, 0.12], [how_much * 0.25, 0.1], [0.0, 0.1]]:
		tween.tween_property(self, "form", Vector2(1.0 + step[0], 1.0 - step[0]), step[1]).set_trans(Tween.TRANS_SINE)


func shake() -> void:
	if _shake:
		_shake.kill()
	_shake = create_tween()
	for angle: float in [0.07, -0.07, 0.035, 0.0]:
		_shake.tween_property(self, "rotation", angle, 0.11).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(int(minf(size.x, size.y) * 0.24))
	box.corner_detail = 14
	box.border_color = Color("ffd93d") if keys and has_focus() else Color.WHITE
	box.set_border_width_all(10)
	box.shadow_color = Color(0.25, 0.2, 0.15, 0.25)
	box.shadow_size = 8
	box.shadow_offset = Vector2(0, 5)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var room := size - Vector2(margin, margin) * 2.0 - Vector2(0, room_below + (52.0 if caption != "" else 0.0))
	if picture:
		var fit := minf(room.x / picture.get_width(), room.y / picture.get_height())
		var shown := picture.get_size() * fit
		draw_texture_rect(picture, Rect2(Vector2(margin, margin) + (room - shown) / 2.0, shown), false, Color(0, 0, 0, 0.35) if shadow else Color.WHITE)
	if caption != "":
		draw_string(get_theme_font("font"), Vector2(0, size.y - 32), caption, HORIZONTAL_ALIGNMENT_CENTER, size.x, 40, Color("4a4458"))
	if badge:
		draw_texture_rect(badge, Rect2(size.x - 74, -30, 104, 104), false)
