extends "res://scripts/shop_room.gd"
## 차고 마당 꾸미기: 코인으로 장식을 사서 차고 둘레에 놓는다. 산 장식은 카드를 누르고 자리를 눌러 옮긴다.

const Yards := preload("res://data/yard_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Village := preload("res://scripts/village.gd")
const HOME := preload("res://assets/sprites/home.webp")
const CARD := Vector2(196, 216)
const SHELF_AT := Vector2(1262, 175)

var trying := ""                         # 놓아 보는 중인(사지 않은) 장식
var holding := ""                        # 옮기려고 집은 장식
var spots: Array[Button] = []

var _yard := Node2D.new()
var _pictures := {}                      # 그리는 동안 그림이 해제되지 않게 들고 있는다
var _time := 0.0


func _backdrop() -> void:
	add_child(Scenery.new("plain"))


func _behind_car() -> void:
	for d in Yards.DECOR:
		_pictures[d.id] = Yards.picture(d.id)
	var house := Sprite2D.new()
	house.texture = HOME
	house.scale = Vector2(0.78, 0.78)
	house.position = Vector2(600, 520)
	add_child(house)
	_yard.draw.connect(_draw_yard)
	add_child(_yard)
	for i in Yards.SPOTS.size():
		spots.append(Village._add_touch(self, Rect2(Yards.SPOTS[i] - Vector2(110, 190), Vector2(220, 220)), tap_spot.bind(i)))


func _build() -> void:
	super()
	car.position = Vector2(610, 850)
	car.scale = Vector2(0.62, 0.62)
	guide.position = Vector2(1195, 1050)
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
	_yard.queue_redraw()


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
	Burst.fire(self, Yards.SPOTS[i] - Vector2(0, 90), 12, 480.0)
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
	paid.emit(d.price, Yards.SPOTS[spot] - Vector2(0, 90))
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


## 뒷줄부터 그린다. 놓아 보는 것은 반쯤 비치고, 집은 것은 들썩인다
func _draw_yard() -> void:
	var shown: Dictionary = GameState.yard.duplicate()
	if trying != "":
		shown[free_spot()] = trying
	var order := range(Yards.SPOTS.size())
	order.sort_custom(func(a: int, b: int) -> bool: return Yards.SPOTS[a].y < Yards.SPOTS[b].y)
	for i: int in order:
		var at := Yards.SPOTS[i]
		if holding != "" or (not shown.has(i) and trying == ""):
			_yard.draw_set_transform(at, 0.0, Vector2(1.0, 0.3))
			_yard.draw_arc(Vector2.ZERO, 92.0 + (8.0 * sin(_time * 5.0) if holding != "" else 0.0), 0.0, TAU, 40, Color(1, 1, 1, 0.9 if holding != "" else 0.45), 10.0, true)
			_yard.draw_set_transform(Vector2.ZERO)
		if not shown.has(i):
			continue
		var d := Yards.find(shown[i])
		var picture: Texture2D = _pictures[d.id]
		var size := Vector2(d.wide, d.wide * picture.get_height() / picture.get_width())
		var lift := absf(sin(_time * 5.0)) * 22.0 if d.id == holding else 0.0
		_yard.draw_texture_rect(picture, Rect2(at - Vector2(size.x / 2.0, size.y - 14.0 + lift), size), false, Color(1, 1, 1, 0.6 + 0.2 * sin(_time * 5.0)) if d.id == trying else Color.WHITE)
