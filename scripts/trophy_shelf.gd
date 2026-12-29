extends Control
## 트로피 진열장: 모은 트로피와 아직 받지 못한 자리(그림자). 아무 데나 누르거나 Enter를 누르면 닫힌다.

const World := preload("res://data/world_data.gd")
const Missions := preload("res://data/mission_data.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const SLOT := 360.0
const OUTSIDE := 3000.0

var _open := 0.0
var _pictures := {}                      # 그리는 동안 그림이 해제되지 않게 들고 있는다


func _ready() -> void:
	z_index = 30
	for t in Missions.trophies():
		_pictures[t.id] = load("res://assets/sprites/%s.webp" % t.id)
	size = World.SIZE
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	# 화면비가 달라도 바깥까지 막는다
	var cover := Button.new()
	cover.flat = true
	cover.focus_mode = Control.FOCUS_NONE
	cover.position = Vector2(-OUTSIDE, -OUTSIDE)
	cover.size = World.SIZE + Vector2(OUTSIDE, OUTSIDE) * 2.0
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		cover.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	cover.pressed.connect(close)
	add_child(cover)
	create_tween().tween_property(self, "_open", 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		accept_event()                   # 뒤에 있는 카드로 넘어가지 않게
		if event.pressed and not event.echo:
			close()


func close() -> void:
	Sound.play("tap")
	var next := find_next_valid_focus()
	if next:
		next.grab_focus()
	queue_free()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-OUTSIDE, -OUTSIDE, World.SIZE.x + OUTSIDE * 2.0, World.SIZE.y + OUTSIDE * 2.0), Color(0.15, 0.12, 0.2, 0.5 * minf(1.0, _open)))
	var all := Missions.trophies()
	var wide := maxf(900.0, all.size() * SLOT + 120.0)
	var rect := Rect2(-wide / 2.0, -330, wide, 660)
	draw_set_transform(World.SIZE / 2.0 + Vector2(0, 40), 0.0, Vector2(_open, _open))
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fff3dc")
	box.border_color = Color("c98b4e")
	box.set_border_width_all(22)
	box.set_corner_radius_all(60)
	box.corner_detail = 16
	draw_style_box(box, rect)
	draw_string(FONT, Vector2(rect.position.x, -215), "내 트로피", HORIZONTAL_ALIGNMENT_CENTER, wide, 64, World.INK)
	draw_rect(Rect2(rect.position.x + 60, 180, wide - 120, 26), Color("c98b4e"))
	for i in all.size():
		var x := (i - (all.size() - 1) / 2.0) * SLOT
		var got: bool = all[i].id in GameState.trophies
		var picture: Texture2D = _pictures[all[i].id]
		var shown := Vector2(316, 342)
		draw_texture_rect(picture, Rect2(Vector2(x - shown.x / 2.0, 194 - shown.y * 0.985), shown), false, Color.WHITE if got else Color(0.25, 0.2, 0.2, 0.28))
		draw_string(FONT, Vector2(x - SLOT / 2.0, 262), all[i].name, HORIZONTAL_ALIGNMENT_CENTER, SLOT, 42, World.INK if got else Color("b0a698"))
