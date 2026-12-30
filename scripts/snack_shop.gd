extends "res://scripts/shop_room.gd"
## 간식 가게: 카드를 누르면 간식이 자동차 앞에 나오고, 값을 누르면 사서 냠냠 먹는다. 처음 먹은 간식은 도감에 붙는다.

const Snacks := preload("res://data/snack_data.gd")
const ALBUM := preload("res://assets/sprites/icon_album.svg")
const CARD := Vector2(255, 375)
const TRAY := Vector2(700, 800)          # 고른 간식이 놓이는 곳
const POPCORN := Vector2(690, 330)        # 배경의 팝콘 기계

var chosen := ""
var snack := Sprite2D.new()
var bites := 0                           # 지금 간식을 먹은 입 수(테스트가 본다)


func _backdrop() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/snackbar.webp")
	room.position = World.SIZE / 2.0
	add_child(room)


func _behind_car() -> void:
	snack.z_index = 3                    # 자동차보다 앞
	add_child(snack)


func _start() -> void:
	for i in Snacks.SNACKS.size():
		var entry := Snacks.SNACKS[i]
		var card := ShopCard.new(Snacks.picture(entry.id), spot(i, 4, CARD, 16.0), CARD)
		card.price = entry.price
		card.price_size = 52
		card.room_below = 62.0
		card.pressed.connect(choose.bind(entry.id))
		add_child(card)
		cards[entry.id] = card
	_refresh()
	var first := Snacks.SNACKS[0].id as String
	for entry in Snacks.SNACKS:          # 아직 안 먹어 본 것부터
		if not GameState.snacks.has(entry.id):
			first = entry.id
			break
	_show(first)
	cards[first].grab_focus()
	say(Snacks.picture(first), "무엇을 먹을까요?")


func choose(id: String) -> void:
	if busy:
		return
	_show(id)
	say(Snacks.picture(id), "%s!" % Snacks.find(id).name)


func _show(id: String) -> void:
	chosen = id
	snack.texture = Snacks.picture(id)
	snack.position = TRAY
	snack.modulate.a = 1.0
	snack.scale = Vector2(0.2, 0.2)
	create_tween().tween_property(snack, "scale", Vector2(0.5, 0.5), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if id == "popcorn":                  # 팝콘이 통에서 톡톡 튄다
		Sound.layer("pop")
		sparks.spray("popcorn", TRAY - Vector2(0, 70), 7, 30.0)
		sparks.spray("popcorn", POPCORN, 6, 40.0)      # 팝콘 기계에서도
	offer(Snacks.find(id).price)
	for other: String in cards:
		cards[other].fill = Color("fff0b8") if other == id else Color.WHITE


func _buy() -> void:
	if busy:
		return
	var price: int = Snacks.find(chosen).price
	var result := GameState.eat_snack(chosen)    # 저장부터 한다. 먹다가 나가도 도감에 남는다
	if not result.ok:
		too_short()
		return
	busy = true
	offer(0)
	bubble.dismiss()
	paid.emit(price, TRAY)
	await wait(0.8)
	var bring := create_tween().set_parallel()
	bring.tween_property(snack, "position", car.mouth(), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	bring.tween_property(snack, "scale", Vector2(0.38, 0.38), 0.5)
	await bring.finished
	bites = 0
	for i in Snacks.BITES:
		bites += 1
		Sound.layer("crunch")
		car.smile(0.44)
		car.puff_cheeks(0.42)            # 볼이 볼록
		car.wobble(0.07)
		sparks.spray("popcorn" if chosen == "popcorn" else "crumb", car.mouth(), 5 if chosen == "popcorn" else 9, 26.0)
		var bite := create_tween()
		bite.tween_property(snack, "scale", Vector2.ONE * 0.38 * (1.0 - float(i + 1) / Snacks.BITES), 0.16)
		await wait(0.48)
	Sound.play("yum")
	car.cheer()
	car.smile(1.8)
	car.puff_cheeks(0.7)
	sparks.spray("heart", car.mouth() + Vector2(-20, -40), 12, 110.0, Vector2(60, 0))      # 입가에서 하트가 떠오른다
	Burst.fire(self, STAND - Vector2(0, 260), 16)
	_refresh()
	say(ALBUM if result.first else preload("res://assets/sprites/heart.svg"), "도감에 붙였어요!" if result.first else "냠냠, 맛있어요!")
	await wait(2.0)
	if result.opened != "":
		village_opened.emit()
		return
	busy = false
	_show(chosen)


func _refresh() -> void:
	for id: String in cards:
		cards[id].badge = ShopCard.CHECK if GameState.snacks.has(id) else null
