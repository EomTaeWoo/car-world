extends "res://scripts/shop_room.gd"
## 꾸미기 가게: 지금 타는 자동차의 색, 스티커, 바퀴를 바꾼다. 아직 사지 않은 것은 먼저 입혀 보고 값을 누르면 산다.

const TAB := Vector2(340, 190)
const CARD := Vector2(200, 225)

var kind := ""
var trying := ""                         # 입혀 보는 중인(사지 않은) 것
var tabs := {}


func _start() -> void:
	var i := 0
	for k in Cars.KINDS:
		var tab := ShopCard.new(Cars.picture(k), spot(i, 3, TAB, 23.0), TAB)
		tab.caption = k.name
		tab.pressed.connect(open.bind(k.id))
		add_child(tab)
		tabs[k.id] = tab
		i += 1
	open("color")
	tabs.color.grab_focus()
	say(Cars.picture(Cars.KINDS[0]), "예쁘게 꾸며 봐요!")


func open(id: String) -> void:
	kind = id
	for k: String in tabs:
		tabs[k].fill = Color("ffd93d") if k == id else Color.WHITE
	for card: Button in cards.values():
		card.queue_free()
	cards.clear()
	var i := 0
	for entry: Dictionary in Cars.ITEMS[kind]:
		var card := ShopCard.new(null, spot(i, 5, CARD, 17.0, SHELF.position.y + 230.0), CARD)
		if kind == "color":
			card.swatch = Cars.paint(entry.id)
		else:
			card.picture = Cars.picture(entry)
		card.pressed.connect(choose.bind(entry.id))
		add_child(card)
		cards[entry.id] = card
		i += 1
	_stop_trying()


func choose(id: String) -> void:
	var new: bool = kind == "sticker" and id != "none" and car.shown().sticker != id
	if GameState.owns_item(kind, id):
		GameState.dress(kind, id)
		_stop_trying()
		bubble.dismiss()
	else:
		trying = id
		car.wear(GameState.look().merged({kind: id}, true))
		offer(Cars.item(kind, id).price)
		say(COIN, "마음에 들어요?")
		_refresh()
	if new:
		_stick()
	else:
		table.spin(car)                  # 바뀐 모습을 한 바퀴 돌려 보인다
	car.cheer()


## 스티커를 척 붙인 자리가 반짝인다
func _stick() -> void:
	car.face_us()
	var at := car.position + car.slap_sticker() * car.scale
	Sound.layer("stick")
	car.wobble(0.1)
	sparks.spray("shine", at, 6, 60.0)


func _stop_trying() -> void:
	trying = ""
	car.wear({})
	offer(0)
	_refresh()


func _buy() -> void:
	var price: int = Cars.item(kind, trying).price
	if not GameState.buy_item(kind, trying):
		too_short()
		return
	paid.emit(price, STAND - Vector2(0, 160))
	_stop_trying()
	say(preload("res://assets/sprites/heart.svg"), "정말 멋져요!")
	await wait(0.8)
	Sound.layer("fanfare")
	car.launch()
	if kind == "sticker":
		_stick()
	sparks.spray("shine", STAND - Vector2(0, 150), 10, 220.0)
	Burst.fire(self, STAND - Vector2(0, 260), 36)
	car.cheer()


func _refresh() -> void:
	for id: String in cards:
		var card: ShopCard = cards[id]
		var worn: bool = GameState.look()[kind] == id
		card.price = 0 if GameState.owns_item(kind, id) else Cars.item(kind, id).price
		card.margin = 26.0
		card.room_below = 48.0 if card.price > 0 else 0.0
		card.badge = ShopCard.CHECK if worn else null
		card.fill = Color("fff0b8") if id == trying or (trying == "" and worn) else Color.WHITE
