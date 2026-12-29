extends Node2D
## 시작 의식: 내 자동차 색 고르기 → 친구 자동차와 인사 → 내 차고 받기. 끝나면 `finished`.
## 도중에 껐다 켜면 처음부터 다시 한다(고른 색은 남아 있다).

signal finished

const World := preload("res://data/world_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Burst := preload("res://scripts/burst.gd")
const HOME := preload("res://assets/sprites/home.webp")
const Iso := preload("res://scripts/iso.gd")
const GROUND := 900.0
const FRIENDS := {"friend_bus": 975.0, "friend_fire": 1330.0, "friend_police": 1680.0}
const HELLO: Array[String] = ["안녕!", "만나서 반가워!", "우리 친구 하자!"]

var step := ""                           # color → friends → garage
var ready_for_next := false              # ▶ 버튼을 누를 수 있는지
var car := Car.new(true)
var guide := NpcCar.new("guide", Vector2(-530, GROUND - 400.0), 0.9)
var friends: Array[NpcCar] = []
var colors := {}                         # 색 이름 → PictureButton
var next_button := PictureButton.new(preload("res://assets/sprites/icon_check.svg"), Vector2(1610, 470), Vector2(230, 230))
var bubble := PictureBubble.new()
var home := Sprite2D.new()


func _ready() -> void:
	add_child(Scenery.new("plain"))
	home.texture = HOME
	home.offset = Vector2(0, -204)       # 원점은 차고 바닥 가운데
	home.scale = Vector2(1.15, 1.15)
	home.position = Vector2(1080, -500)
	home.hide()                          # 세로 화면에서는 위에서 기다리는 모습이 보인다
	add_child(home)
	car.position = Vector2(-540, GROUND - 800.0)
	add_child(car)
	add_child(guide)
	next_button.fill = Color("5cc94a")
	next_button.margin = 45.0
	next_button.pulse = true
	next_button.pressed.connect(go_next)
	next_button.hide()
	add_child(next_button)
	add_child(bubble)
	_pick_color()


func _pick_color() -> void:
	step = "color"
	var ids := World.CAR_COLORS.keys()
	for i in ids.size():
		var b := PictureButton.new(null, Vector2(960 - ids.size() * 115 + i * 230 + 10, 175), Vector2(210, 210))
		b.fill = World.CAR_COLORS[ids[i]]
		b.silent = true
		b.pressed.connect(_choose_color.bind(ids[i]))
		add_child(b)
		colors[ids[i]] = b
	_mark_color()
	colors[GameState.car_color].grab_focus()
	guide.drive_to(270.0, 1.0, GROUND)
	car.drive_to(1060.0, 1.3, GROUND)
	await _wait(1.3)
	bubble.popup(Vector2(330, 640), [preload("res://assets/sprites/heart.svg")], "무슨 색이 좋아요?")
	_offer_next()


func _choose_color(id: String) -> void:
	GameState.set_car_color(id)
	_mark_color()
	car.cheer()


## 지금 고른 색에는 별을 붙인다
func _mark_color() -> void:
	for id: String in colors:
		colors[id].badge = preload("res://assets/sprites/star.svg") if id == GameState.car_color else null


func _meet_friends() -> void:
	step = "friends"
	for b: Button in colors.values():
		b.queue_free()
	colors.clear()
	bubble.dismiss()
	car.scale = Vector2(0.86, 0.86)
	car.drive_to(620.0, 0.7, GROUND)
	await _wait(0.75)
	car.heading = Iso.toward(1)          # 친구들이 오는 쪽을 본다
	var i := 0
	for who: String in FRIENDS:
		var friend := NpcCar.new(who, Vector2(FRIENDS[who] + 1300.0, GROUND - 650.0), 0.8)
		add_child(friend)
		friends.append(friend)
		friend.drive_to(FRIENDS[who], 0.9, GROUND)
		await _wait(0.9)
		friend.cheer()
		bubble.popup(Vector2(FRIENDS[who] - 40, 650), [preload("res://assets/sprites/heart.svg")], HELLO[i])
		i += 1
		await _wait(1.1)
	car.cheer()
	_offer_next()


func _get_garage() -> void:
	step = "garage"
	home.show()
	bubble.dismiss()
	for friend in friends:
		friend.cheer()
		friend.drive_to(friend.position.x + 1500.0, 1.1, GROUND - 750.0)
	await _wait(0.9)
	var drop := create_tween()
	drop.tween_property(home, "position:y", 690.0, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await drop.finished
	car.surprise()
	Sound.car("", "door")
	Sound.play("success")
	Burst.fire(self, Vector2(1080, 480), 48)
	car.drive_to(1230.0, 0.9, 765.0)
	await _wait(1.0)
	car.cheer()
	bubble.popup(Vector2(290, 640), [HOME], "내 차고가 생겼어요!")
	_offer_next()


func _offer_next() -> void:
	next_button.show()
	ready_for_next = true
	if step != "color":
		next_button.picture = preload("res://assets/sprites/icon_next.svg")
		next_button.position = Vector2(1650, 150)
		next_button.grab_focus()


func go_next() -> void:
	if not ready_for_next:
		return
	ready_for_next = false
	next_button.hide()
	match step:
		"color":
			_meet_friends()
		"friends":
			_get_garage()
		"garage":
			GameState.finish_intro()
			finished.emit()


func _wait(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout
