extends Control
## 레이싱 스티커 도감: 완주하고 받은 스티커 여덟 장. 받은 것은 색과 이름으로, 아직인 것은 그림자로 보인다.
## 스티커를 누르면 이름을 말한다. 바깥이나 위쪽 화살표, 뒤로 가기로 닫는다(main.gd의 go_back).

const World := preload("res://data/world_data.gd")
const Races := preload("res://data/race_data.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const CARD := Vector2(300, 300)
const GAP := 26.0
const COLUMNS := 4
const OUTSIDE := 3000.0

var buttons := {}


func _ready() -> void:
	z_index = 30
	size = World.SIZE
	var cover := Button.new()                # 화면비가 달라도 바깥까지 막고, 누르면 닫힌다
	cover.flat = true
	cover.focus_mode = Control.FOCUS_NONE
	cover.position = Vector2(-OUTSIDE, -OUTSIDE)
	cover.size = World.SIZE + Vector2(OUTSIDE, OUTSIDE) * 2.0
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		cover.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	cover.pressed.connect(close)
	add_child(cover)
	var left := (World.SIZE.x - COLUMNS * CARD.x - (COLUMNS - 1) * GAP) / 2.0
	for i in Races.STICKERS.size():
		var s := Races.STICKERS[i]
		var many: int = GameState.race_stickers.get(s.id, 0)
		var b := PictureButton.new(Races.sticker(s.id), Vector2(left + i % COLUMNS * (CARD.x + GAP), 330 + i / COLUMNS * (CARD.y + GAP)), CARD)
		b.shadow = many == 0
		b.fill = Color("fff3c4") if many > 0 else Color("e6e0ee")
		b.pressed.connect(_tell.bind(s))
		if many > 1:                         # 여러 번 받은 수
			var badge := Control.new()
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.draw.connect(func() -> void:
				badge.draw_circle(Vector2(CARD.x - 44, 44), 36.0, Color("ff7a6a"), true, -1.0, true)
				badge.draw_string(FONT, Vector2(CARD.x - 84, 60), str(many), HORIZONTAL_ALIGNMENT_CENTER, 80, 44, Color.WHITE))
			b.add_child(badge)
		add_child(b)
		buttons[s.id] = b
	buttons.values()[0].grab_focus()
	Sound.speak("스티커를 다 모았어요!" if GameState.race_stickers.size() == Races.STICKERS.size() else "스티커를 모아 봐요!")
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


func _tell(s: Dictionary) -> void:
	if GameState.race_stickers.has(s.id):
		buttons[s.id].boing()
		Sound.speak(s.name + "!")
	else:
		buttons[s.id].shake()
		Sound.speak("달리면 받을 수 있어요!")


func close() -> void:
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(-OUTSIDE, -OUTSIDE, World.SIZE.x + OUTSIDE * 2.0, World.SIZE.y + OUTSIDE * 2.0), Color(0.16, 0.13, 0.28, 0.6))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fff6e0")
	box.border_color = Color("ff7a6a")
	box.set_border_width_all(18)
	box.set_corner_radius_all(64)
	box.corner_detail = 16
	draw_style_box(box, Rect2(220, 180, 1480, 830))
	draw_texture_rect(preload("res://assets/sprites/race_sticker_flag.svg"), Rect2(770, 200, 120, 120), false)
	draw_string(FONT, Vector2(904, 288), "%d / %d" % [GameState.race_stickers.size(), Races.STICKERS.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 76, World.INK)
