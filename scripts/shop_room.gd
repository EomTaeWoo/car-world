extends "res://scripts/mission.gd"
## 튜닝마을·자동차극장 가게 공통: 왼쪽에 자동차가 서고 오른쪽에 카드가 놓인다.
## 카드를 누르면 먼저 자동차로 보여 주고, 값이 적힌 초록 버튼을 눌러야 산다(잘못 눌러 사지 않게).

signal paid(amount: int, at: Vector2)    # 코인을 냈다. at은 코인이 날아갈 곳
signal village_opened                    # 새 마을이 열려 월드맵으로 간다
signal earn_chosen(village: String)      # 코인을 벌러 미션 마을로 간다

const Turntable := preload("res://scripts/turntable.gd")
const Cars := preload("res://data/car_data.gd")
const ShopCard := preload("res://scripts/shop_card.gd")
const COIN := preload("res://assets/sprites/coin.svg")
const STAND := Vector2(480, 745)         # 자동차가 서는 바닥 가운데
const SHELF := Rect2(800, 175, 1070, 860)    # 카드가 놓이는 곳

var car := Car.new(true)
var buy_button := ShopCard.new(null, Vector2(150, 885), Vector2(310, 160))
var earn_button := PictureButton.new(null, Vector2(490, 885), Vector2(310, 160))
var cards := {}
var table: Turntable                     # 자동차가 올라선 회전 플랫폼(튜닝마을)
var busy := false                        # 사는 연출 중


func _backdrop() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/showroom.webp")
	room.position = World.SIZE / 2.0
	add_child(room)
	add_child(Rays.new([[Vector2(300, 330), Vector2(420, 800), 40.0, 250.0], [Vector2(730, 160), Vector2(540, 800), 40.0, 250.0]]))      # 천장 조명이 자동차를 비춘다
	table = Turntable.new()
	table.position = STAND + Vector2(0, 4)


func _build() -> void:
	guide.position = Vector2(112, 690)
	guide.scale = Vector2(0.45, 0.45)
	guide.look_right()
	say_at = Vector2(150, 520)
	say_lean = 190.0
	_behind_car()
	if table:
		add_child(table)
	car.position = STAND
	add_child(car)
	buy_button.price_color = Color.WHITE
	buy_button.price_size = 76
	buy_button.pulse = true
	buy_button.pressed.connect(_buy)
	buy_button.hide()
	add_child(buy_button)
	earn_button.picture = load("res://assets/sprites/village_%s.webp" % earn_village())
	earn_button.margin = -28.0          # 마을 그림은 둘레가 비어 있다
	earn_button.fill = Color("ffe9a8")
	earn_button.pulse = true
	earn_button.pressed.connect(func() -> void: earn_chosen.emit(earn_village()))
	earn_button.hide()
	add_child(earn_button)


## 자식이 채운다: 자동차 뒤에 놓일 것
func _behind_car() -> void:
	pass


## 자식이 채운다: 값 버튼을 눌렀을 때
func _buy() -> void:
	pass


## 값을 보여 준다. 0이면 살 것이 없다
func offer(price: int) -> void:
	buy_button.price = price
	buy_button.visible = price > 0
	buy_button.fill = Color("5cc94a") if GameState.coins >= price else Color("a9a2b6")     # 모자라면 회색
	buy_button.pulse = GameState.coins >= price
	earn_button.hide()


## 코인이 모자라다: 벌칙 없이 그림으로 알려 주고, 코인을 벌 수 있는 마을로 가는 버튼을 보여 준다
func too_short() -> void:
	Sound.play("wrong")
	buy_button.shake()
	car.surprise()
	bubble.popup(say_at, [COIN, earn_button.picture], "코인을 더 모아 오세요!", 0.0, say_lean)
	earn_button.show()


## 코인을 벌 곳: 아직 안 깬 미션이 있는 마을, 다 깼으면 가장 나중에 열린 미션 마을
static func earn_village() -> String:
	var last := World.FIRST_VILLAGE
	for id: String in Data.MISSIONS:
		if GameState.is_unlocked(id):
			last = id
			if not GameState.next_mission(id).is_empty():
				return id
	return last


func spot(i: int, columns: int, card: Vector2, gap: float, top := SHELF.position.y) -> Vector2:
	return Vector2(SHELF.position.x + (i % columns) * (card.x + gap), top + (i / columns) * (card.y + gap))
