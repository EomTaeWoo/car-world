extends "res://scripts/shop_room.gd"
## 내 차고: 가진 자동차를 누르면 바로 탄다. 아직 없는 자동차는 그림자로 보이고, 누르면 상점을 알려 준다.

signal yard_chosen                       # 마당을 꾸미러 간다

const HOME := preload("res://assets/sprites/home.webp")
const CARD := Vector2(255, 370)

var yard_button: PictureButton


func _start() -> void:
	var i := 0
	for entry in Cars.CARS:
		var card := ShopCard.new(null, spot(i, 4, CARD, 16.0), CARD)
		var got := GameState.owns_car(entry.id)
		card.show_car(GameState.look(entry.id) if got else Cars.PLAIN.merged({"car": entry.id}), 0.36, 222.0)
		card.caption = entry.name if got else "?"
		if not got:
			card.preview.modulate = Color(0, 0, 0, 0.3)
		card.pressed.connect(choose.bind(entry.id))
		add_child(card)
		cards[entry.id] = card
		i += 1
	yard_button = PictureButton.new(preload("res://assets/sprites/prop_planter.webp"), spot(i, 4, CARD, 16.0), CARD)
	yard_button.caption = "마당 꾸미기"
	yard_button.fill = Color("dff7c4")
	yard_button.pulse = GameState.decor.is_empty()
	yard_button.pressed.connect(func() -> void: yard_chosen.emit())
	add_child(yard_button)
	_refresh()
	cards[GameState.car].grab_focus()
	say(HOME, "어떤 자동차를 탈까요?")


func choose(id: String) -> void:
	if not GameState.owns_car(id):
		cards[id].shake()
		say(Cars.picture(Cars.PLACES[0]), "상점에서 만나요!")
		return
	GameState.ride(id)
	_refresh()
	bubble.dismiss()
	Burst.fire(self, STAND - Vector2(0, 260), 18)
	car.cheer()
	table.spin(car)


func _refresh() -> void:
	for id: String in cards:
		cards[id].badge = ShopCard.CHECK if id == GameState.car else null
		cards[id].fill = Color("fff0b8") if id == GameState.car else Color.WHITE
