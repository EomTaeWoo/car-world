extends "res://scripts/shop_room.gd"
## 자동차 상점: 카드를 누르면 자동차가 나와 보여 주고, 값을 누르면 산다. 산 자동차는 차고에 들어오고 바로 탄다.

const ShowLight := preload("res://scripts/show_light.gd")
const Iso := preload("res://scripts/iso.gd")
const HOME := preload("res://assets/sprites/home.webp")
const CARD := Vector2(342, 400)
const HOME_AT := Vector2(400, 700)       # 차고 바닥 가운데

var chosen := ""
var home := Sprite2D.new()


func _behind_car() -> void:
	home.texture = HOME
	home.offset = Vector2(0, -204)
	home.scale = Vector2(0.86, 0.86)
	home.position = HOME_AT - Vector2(0, 1100)
	add_child(home)


func _start() -> void:
	var i := 0
	for entry in Cars.CARS:
		if entry.id == Cars.FIRST_CAR:
			continue
		var card := ShopCard.new(null, spot(i, 3, CARD, 20.0), CARD)
		card.grade = entry.grade
		card.show_car(Cars.PLAIN.merged({"car": entry.id, "color": entry.color}, true), 0.5, 262.0)
		card.pressed.connect(choose.bind(entry.id))
		add_child(card)
		cards[entry.id] = card
		i += 1
	_refresh()
	for id: String in cards:
		if not GameState.owns_car(id):
			_show(id)
			cards[id].grab_focus()
			say(COIN, "갖고 싶은 자동차는?")
			return
	cards.values()[0].grab_focus()
	say(HOME, "자동차를 다 모았어요!")


func choose(id: String) -> void:
	if busy:
		return
	_show(id)
	car.cheer()
	if GameState.owns_car(id):
		say(HOME, "내 차고에 있어요!")
	else:
		bubble.dismiss()


func _show(id: String) -> void:
	chosen = id
	var entry := Cars.find(id)
	car.wear(GameState.look(id) if GameState.owns_car(id) else Cars.PLAIN.merged({"car": id, "color": entry.color}, true))
	offer(0 if GameState.owns_car(id) else entry.price)
	for other: String in cards:
		cards[other].fill = Color("fff0b8") if other == id else Color.WHITE


func _buy() -> void:
	if busy:
		return
	var price: int = Cars.find(chosen).price
	var result := GameState.buy_car(chosen)      # 저장부터 한다. 연출 도중에 나가도 자동차는 남는다
	if not result.ok:
		too_short()
		return
	busy = true
	offer(0)
	bubble.dismiss()
	paid.emit(price, STAND - Vector2(0, 160))
	_refresh()
	await wait(0.9)
	await _entrance()
	Burst.fire(self, STAND - Vector2(0, 260), 40)
	Sound.car(chosen, "start")
	car.cheer()
	await wait(0.8)
	var drop := create_tween()
	drop.tween_property(home, "position", HOME_AT, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await drop.finished
	car.speed = 300.0                    # 차고 안으로 쏙 들어간다
	var park := create_tween().set_parallel()
	park.tween_property(car, "scale", Vector2(0.72, 0.72), 0.7)
	park.tween_property(car, "position", HOME_AT + Vector2(100, 50), 0.7)
	await park.finished
	car.speed = 0.0
	Sound.car("", "door")
	car.cheer()
	say(HOME, "내 차고에 들어왔어요!")
	await wait(2.2)
	if result.opened != "":
		village_opened.emit()
		return
	var leave := create_tween().set_parallel()
	leave.tween_property(home, "position", HOME_AT - Vector2(0, 1100), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	leave.tween_property(car, "scale", Vector2.ONE, 0.5)
	leave.tween_property(car, "position", STAND, 0.5)
	await leave.finished
	busy = false


## 새 자동차 등장: 조명이 켜지고, 웅크렸다가 한 바퀴 빙글 돌며 튀어 오른다
func _entrance() -> void:
	var light := ShowLight.new(STAND - Vector2(0, 150), 2.6)
	add_child(light)
	move_child(light, car.get_index())
	car.crouch(1.0, 0.18)
	await wait(0.2)
	Sound.layer("fanfare")
	car.launch()
	for i in 8:
		car.heading = Iso.toward((1 + i) % 8)
		await wait(0.065)
	car.heading = Iso.toward(Car.FRONT_RIGHT)
	car.wobble(0.13)
	sparks.spray("shine", STAND - Vector2(0, 170), 10, 240.0)
	sparks.spray("star", STAND - Vector2(0, 200), 10, 120.0)


func _refresh() -> void:
	for id: String in cards:
		var got := GameState.owns_car(id)
		cards[id].price = 0 if got else Cars.find(id).price
		cards[id].caption = Cars.find(id).name if got else ""
		cards[id].badge = ShopCard.CHECK if got else null
