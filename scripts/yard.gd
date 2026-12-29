extends "res://scripts/shop_room.gd"
## 차고 마당 꾸미기: 코인으로 장식을 사서 차고 둘레에 놓는다. 차고·자동차·장식은 무대에서 앞뒤 순서대로 보인다. 산 장식은 카드를 누르고 자리를 눌러 옮긴다.

const Yards := preload("res://data/yard_data.gd")
const Streets := preload("res://data/street_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Iso := preload("res://scripts/iso.gd")
const Stage := preload("res://scripts/iso_stage.gd")
const Village := preload("res://scripts/village.gd")
const HOME := preload("res://assets/sprites/home.webp")
const CARD := Vector2(196, 216)
const SHELF_AT := Vector2(1262, 175)

var trying := ""                         # 놓아 보는 중인(사지 않은) 장식
var holding := ""                        # 옮기려고 집은 장식
var spots: Array[Button] = []

var _stage := Stage.new()
var _marks := Node2D.new()               # 바닥의 자리 표시
var _placed := {}                        # 자리 → 거기 서 있는 장식 {"id", "node"}
var _time := 0.0


func _backdrop() -> void:
	add_child(Scenery.new("plain"))


func _behind_car() -> void:
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	add_child(_stage)
	_stage.add_child(Scenery._stand(HOME, Iso.to_screen(Yards.HOUSE, "village"), HOME.get_width() / 4.9, 1.2, 1.3))
	for i in Yards.SPOTS.size():
		spots.append(Village._add_touch(self, Rect2(Yards.spot(i) - Vector2(110, 150), Vector2(220, 200)), tap_spot.bind(i)))


func _build() -> void:
	super()
	car.reparent(_stage, false)
	car.position = Iso.to_screen(Yards.CAR, "village")
	car.scale = Vector2(0.62, 0.62)
	_furnish()
	guide.position = Vector2(1195, 1000)
	guide.scale = Vector2(0.4, 0.4)
	say_at = Vector2(1080, 420)
	say_lean = -60.0
	buy_button.position = Vector2(1262, 890)
	buy_button.size = Vector2(300, 150)
	earn_button.position = Vector2(1580, 890)
	earn_button.size = Vector2(300, 150)
	var wall := StyleBoxFlat.new()       # 카드 뒤의 판
	wall.bg_color = Color(1, 0.97, 0.88, 0.9)
	wall.set_corner_radius_all(50)
	wall.corner_detail = 14
	var board := Panel.new()
	board.add_theme_stylebox_override("panel", wall)
	board.position = SHELF_AT - Vector2(22, 22)
	board.size = Vector2(676, 906)
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	move_child(board, buy_button.get_index())


func _start() -> void:
	for i in Yards.DECOR.size():
		var d := Yards.DECOR[i]
		var card := ShopCard.new(Yards.picture(d.id), SHELF_AT + Vector2(i % 3 * (CARD.x + 16.0), i / 3 * (CARD.y + 16.0)), CARD)
		card.pressed.connect(choose.bind(d.id))
		add_child(card)
		cards[d.id] = card
	_refresh()
	cards[Yards.DECOR[0].id].grab_focus()
	_hint(HOME, "차고를 꾸며 봐요!")


func _process(delta: float) -> void:
	_time += delta
	_furnish()
	_marks.queue_redraw()


func _hint(picture: Texture2D, words: String) -> void:
	bubble.popup(say_at, [picture], words, 2.6, say_lean)


func choose(id: String) -> void:
	trying = ""
	holding = ""
	offer(0)
	if id not in GameState.decor:
		trying = id
		offer(Yards.find(id).price)
		_hint(COIN, "마음에 들어요?")
	elif GameState.yard.find_key(id) == null:
		GameState.place_decor(id, free_spot())
		_plop(GameState.yard.find_key(id))
	else:
		holding = id
		_hint(Yards.picture(id), "어디에 놓을까요?")
	_refresh()


## 자리를 눌렀다: 집은 것이 있으면 놓고, 없으면 거기 있는 것을 집는다
func tap_spot(i: int) -> void:
	if trying != "":
		return
	if holding != "":
		GameState.place_decor(holding, i)
		holding = ""
		bubble.dismiss()
		_plop(i)
	elif GameState.yard.has(i):
		Sound.play("tap")
		holding = GameState.yard[i]
		_hint(Yards.picture(holding), "어디에 놓을까요?")
	_refresh()


## 빈자리. 없으면 마지막 자리(있던 것은 상자로 돌아간다)
func free_spot() -> int:
	for i in Yards.SPOTS.size():
		if not GameState.yard.has(i):
			return i
	return Yards.SPOTS.size() - 1


func _plop(i: int) -> void:
	Sound.play("fit")
	Burst.fire(self, Yards.spot(i) - Vector2(0, 70), 12, 480.0)
	car.cheer()


func _buy() -> void:
	if trying == "":
		return
	var d := Yards.find(trying)
	var spot := free_spot()
	if not GameState.buy_decor(trying, spot):
		too_short()
		return
	trying = ""
	offer(0)
	paid.emit(d.price, Yards.spot(spot) - Vector2(0, 70))
	_refresh()
	_hint(preload("res://assets/sprites/heart.svg"), "정말 멋져요!")
	await wait(0.7)
	_plop(spot)


func _refresh() -> void:
	for id: String in cards:
		var card: ShopCard = cards[id]
		var mine := id in GameState.decor
		card.price = 0 if mine else Yards.find(id).price
		card.room_below = 0.0 if mine else 48.0
		card.margin = 22.0
		card.badge = ShopCard.CHECK if mine else null
		card.fill = Color("fff0b8") if id in [trying, holding] else Color.WHITE


## 놓인 장식을 무대에 맞춘다. 놓아 보는 것은 반쯤 비치고, 집은 것은 들썩인다
func _furnish() -> void:
	var shown: Dictionary = GameState.yard.duplicate()
	if trying != "":
		shown[free_spot()] = trying
	for i: int in _placed.keys():
		if shown.get(i, "") != _placed[i].id:
			_placed[i].node.queue_free()
			_placed.erase(i)
	for i: int in shown:
		var d := Yards.find(shown[i])
		if not _placed.has(i):
			var shape: Dictionary = Streets.SHAPES.data[d.id]
			var node := Scenery._stand(Yards.picture(d.id), Yards.spot(i), shape.size[0] / shape.view, shape.lift, d.big)
			_stage.add_child(node)
			_placed[i] = {"id": d.id, "node": node}
		var one: Node2D = _placed[i].node
		one.modulate.a = 0.6 + 0.2 * sin(_time * 5.0) if d.id == trying else 1.0
		(one.get_child(0) as Sprite2D).position.y = -absf(sin(_time * 5.0)) * 22.0 if d.id == holding else 0.0


## 비어 있는 자리는 바닥에 타일 모양으로 표시한다
func _draw_marks() -> void:
	var half := Iso.tile() * (0.95 + (0.06 * sin(_time * 5.0) if holding != "" else 0.0))
	for i in Yards.SPOTS.size():
		if holding == "" and (GameState.yard.has(i) or trying != ""):
			continue
		var at := Yards.spot(i)
		var line := PackedVector2Array([at - Vector2(half.x / 2.0, 0), at - Vector2(0, half.y / 2.0), at + Vector2(half.x / 2.0, 0), at + Vector2(0, half.y / 2.0), at - Vector2(half.x / 2.0, 0)])
		_marks.draw_colored_polygon(line.slice(0, 4), Color(1, 1, 1, 0.3))
		_marks.draw_polyline(line, Color(1, 1, 1, 0.95 if holding != "" else 0.6), 8.0, true)
