extends Control
## 시간 랭킹: 무지개 레이싱을 빨리 달린 차례로 다섯 줄. 메달, 자동차, 시간(초)이 보인다. 내 줄은 노란색이다.
## 달린 뒤에 저절로 떴다가 닫히고, 레이싱마을의 시계 그림을 눌러도 볼 수 있다. 아무 데나 누르거나 뒤로 가기로 닫는다(main.gd의 go_back).

signal closed

const World := preload("res://data/world_data.gd")
const Rush := preload("res://data/rush_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const CLOCK := preload("res://assets/sprites/icon_clock.svg")
const STAR := preload("res://assets/sprites/star.svg")
const OUTSIDE := 3000.0
const BOX := Rect2(430, 150, 1060, 880)
const ROW := Vector2(940, 128)
const ROW_GAP := 12.0
const ROWS_AT := Vector2(490, 308)
const MEDALS: Array[Color] = [Color("ffc62e"), Color("c3cbd9"), Color("e09a5b"), Color("b9a8d8"), Color("b9a8d8")]

var rows: Array[Dictionary] = []
var fresh := 0                           # 방금 세운 기록의 등수(1부터). 0이면 없음
var last := 0.0                          # 방금 달린 시간. 0이면 보이지 않는다
var _time := 0.0
var _glow := Node2D.new()                # 새 기록의 별. 이것만 움직인다


func _init(new_rank := 0, just_now := 0.0) -> void:
	fresh = new_rank
	last = just_now


func _ready() -> void:
	z_index = 30
	size = World.SIZE
	rows = Rush.ranking(GameState.run_times)
	var cover := Button.new()            # 화면비가 달라도 바깥까지 막고, 누르면 닫힌다
	cover.flat = true
	cover.position = Vector2(-OUTSIDE, -OUTSIDE)
	cover.size = World.SIZE + Vector2(OUTSIDE, OUTSIDE) * 2.0
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		cover.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	cover.pressed.connect(close)
	add_child(cover)
	cover.grab_focus()
	for i in rows.size():
		var stand := row_at(i) + Vector2(330, ROW.y - 22.0)
		var one: Node2D
		if rows[i].who == "me":
			one = Car.new(true)
			one.look = rows[i].look
			one.position = stand
			one.scale = Vector2(0.4, 0.4)
		else:
			one = NpcCar.new(rows[i].who, stand, 0.4)
			one.look_right()
		add_child(one)
		_deaf(one)
	add_child(_glow)
	_glow.draw.connect(_draw_glow)
	set_process(fresh > 0)
	Sound.speak("새 기록이에요!" if fresh > 0 else "누가 가장 빠를까요?")
	if fresh > 0:
		Sound.layer("fanfare")
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


## 표의 자동차는 그림일 뿐이다: 눌러도 표가 닫히게 한다
func _deaf(one: Node) -> void:
	for part in one.get_children():
		if part is Button:
			part.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func row_at(i: int) -> Vector2:
	return ROWS_AT + Vector2(0, i * (ROW.y + ROW_GAP))


func close() -> void:
	closed.emit()
	queue_free()


func _process(delta: float) -> void:
	_time += delta
	_glow.queue_redraw()


func _draw_glow() -> void:
	if fresh == 0:
		return
	var at := row_at(fresh - 1) + Vector2(ROW.x - 8.0, 8.0)
	var big := 92.0 * (1.0 + 0.12 * sin(_time * 6.0))
	_glow.draw_set_transform(at, sin(_time * 3.0) * 0.2)
	_glow.draw_texture_rect(STAR, Rect2(-Vector2(big, big) / 2.0, Vector2(big, big)), false)


func _draw() -> void:
	draw_rect(Rect2(-OUTSIDE, -OUTSIDE, World.SIZE.x + OUTSIDE * 2.0, World.SIZE.y + OUTSIDE * 2.0), Color(0.16, 0.13, 0.28, 0.6))
	_round(BOX, Color("fff6e0"), 64, Color("ff8a3d"), 18)
	draw_texture_rect(CLOCK, Rect2(BOX.get_center().x - (190.0 if last > 0.0 else 62.0), 172, 124, 124), false)
	if last > 0.0:                       # 방금 달린 시간
		draw_string(FONT, Vector2(BOX.get_center().x - 44.0, 266), spell(last), HORIZONTAL_ALIGNMENT_LEFT, -1, 92, World.INK)
	for i in Rush.TOP:
		var at := row_at(i)
		var there := i < rows.size()
		var mine: bool = there and rows[i].who == "me"
		_round(Rect2(at, ROW), Color("ffe487") if mine else Color.WHITE if there else Color("f1e8d6"), 40, Color("ffb31f") if i == fresh - 1 else Color.TRANSPARENT, 8 if i == fresh - 1 else 0)
		var middle := at + Vector2(84, ROW.y / 2.0)
		draw_circle(middle, 49.0, Color.WHITE, true, -1.0, true)
		draw_circle(middle, 42.0, MEDALS[i] if there else Color("ddd3c4"), true, -1.0, true)
		draw_string(FONT, middle + Vector2(-50, 21), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 100, 60, Color.WHITE)
		if there:
			draw_string(FONT, at + Vector2(480, 90), spell(rows[i].time), HORIZONTAL_ALIGNMENT_RIGHT, 390, 76, World.INK)


static func spell(seconds: float) -> String:
	return "%.1f초" % seconds


func _round(rect: Rect2, color: Color, corner: int, edge: Color, wide: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(wide)
	box.set_corner_radius_all(corner)
	box.corner_detail = 16
	draw_style_box(box, rect)
