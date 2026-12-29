extends Control
## 부모님 설정: 소리 끄기(모두·음악·음성)와 처음부터 다시 하기. 월드맵의 톱니바퀴를 2초 꾹 눌러야 열리고,
## 기록을 지우는 버튼은 3초 꾹 눌러야 해서 아이가 실수로 누르기 어렵다.

signal reset_chosen

const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const HoldButton := preload("res://scripts/hold_button.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const INK := Color("4a4458")
const PANEL := Rect2(480, 130, 960, 880)
const ROWS := {"sound": "모든 소리", "music": "배경음악", "voice": "음성 안내"}

var switches := {}                       # 이름 → 스위치 버튼
var reset := HoldButton.new()
var close := PictureButton.new(preload("res://assets/sprites/icon_check.svg"), Vector2.ZERO, Vector2(150, 150))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP     # 뒤의 월드맵이 눌리지 않게
	var y := 300.0
	for id: String in ROWS:
		var b := Button.new()
		b.flat = true
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		b.size = Vector2(800, 104)
		b.set_meta("at", Vector2(560, y))
		b.draw.connect(_draw_switch.bind(b, id))
		b.pressed.connect(_flip.bind(id))
		add_child(b)
		switches[id] = b
		y += 124.0
	reset.words = "처음부터 다시 하기 (3초 꾹)"
	reset.seconds = 3.0
	reset.fill = Color("ffe1db")
	reset.ink = Color("c23b2c")
	reset.ring = Color("ffab9c")
	reset.size = Vector2(800, 104)
	reset.set_meta("at", Vector2(560, 700))
	reset.held.connect(func() -> void: reset_chosen.emit())
	add_child(reset)
	close.fill = Color("5cc94a")
	close.margin = 34.0
	close.set_meta("at", Vector2(1365, 60))
	close.pressed.connect(queue_free)
	add_child(close)
	resized.connect(_place)
	Sound.muted_changed.connect(_redraw)
	_place()
	switches.sound.grab_focus()


func _corner() -> Vector2:
	return (size - Vector2(1920, 1080)) / 2.0


func _place() -> void:
	for b: Control in get_children():
		b.position = _corner() + b.get_meta("at")
	queue_redraw()


func _flip(id: String) -> void:
	match id:
		"sound":
			Sound.toggle_mute()
		"music":
			Sound.set_music_on(not Sound.music_on)
		"voice":
			Sound.set_voice_on(not Sound.voice_on)
	Sound.play("tap")
	_redraw()


func _redraw() -> void:
	for b: Button in switches.values():
		b.queue_redraw()


static func _is_on(id: String) -> bool:
	return {"sound": not Sound.muted, "music": Sound.music_on, "voice": Sound.voice_on}[id]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.15, 0.13, 0.25, 0.55))
	var at := _corner()
	_box(self, Rect2(at + PANEL.position, PANEL.size), Color("fffaf0"), 60)
	draw_string(FONT, at + Vector2(480, 232), "부모님 설정", HORIZONTAL_ALIGNMENT_CENTER, 960, 64, INK)
	draw_string(FONT, at + Vector2(480, 860), "코인, 자동차, 도감이 모두 지워지고", HORIZONTAL_ALIGNMENT_CENTER, 960, 34, Color("857d93"))
	draw_string(FONT, at + Vector2(480, 906), "되돌릴 수 없어요.", HORIZONTAL_ALIGNMENT_CENTER, 960, 34, Color("857d93"))
	draw_string(FONT, at + Vector2(480, 974), "목소리는 컴퓨터가 만든 합성음이에요 (Supertonic 3)", HORIZONTAL_ALIGNMENT_CENTER, 960, 28, Color("857d93"))


func _draw_switch(b: Button, id: String) -> void:
	var on := _is_on(id)
	var usable := id == "sound" or not Sound.muted
	_box(b, Rect2(Vector2.ZERO, b.size), Color.WHITE, 40)
	if b.has_focus() and PictureButton.keys:
		b.draw_arc(Vector2(38, 52), 14.0, 0, TAU, 24, Color("ffd93d"), 8.0, true)
	b.draw_string(FONT, Vector2(76, 68), ROWS[id], HORIZONTAL_ALIGNMENT_LEFT, 480, 46, INK if usable else Color("b5aec0"))
	_box(b, Rect2(610, 20, 150, 64), (Color("5cc94a") if usable else Color("bfe3b8")) if on else Color("c9c3d3"), 32)
	b.draw_circle(Vector2(728 if on else 642, 52), 26.0, Color.WHITE, true, -1.0, true)


static func _box(on: CanvasItem, rect: Rect2, color: Color, corner: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(corner)
	box.corner_detail = 16
	on.draw_style_box(box, rect)
