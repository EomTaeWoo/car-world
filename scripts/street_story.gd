extends Node
## 산책길의 작은 사건 다섯 가지. 누르면 되는 것 위에 손가락이 톡톡 뛰고, 아무 순서로 눌러도 된다.
## 거리(street.gd)의 자식이라, 도중에 나가면 함께 사라지고 다음에 처음부터 다시 한다.

const Data := preload("res://data/street_data.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const Thing := preload("res://scripts/street_thing.gd")
const Cards := preload("res://data/card_data.gd")
const HAND := preload("res://assets/sprites/icon_press.svg")
const HEART := preload("res://assets/sprites/heart.svg")

signal next                              # 기다리던 것을 눌렀다

var friend: NpcCar                       # 사건의 주인공
var targets: Array[Node2D] = []          # 지금 누르면 되는 것(테스트도 본다)

var _street: Node2D
var _hands: Array[Sprite2D] = []
var _time := 0.0


func start(street: Node2D) -> void:
	_street = street
	var who: String = Data.STORIES[street.village].friend
	friend = NpcCar.new("friend_" + who, Vector2(1330, 930), 0.74)
	friend.chatty = false
	street.add_child(friend)
	street.move_child(friend, street.guide.get_index())
	friend.tapped.connect(func() -> void: _tap(friend))
	await street.pause(1.3)
	await call("_" + street.village)
	targets.clear()
	_street.story_done()


func _process(delta: float) -> void:
	_time += delta
	while _hands.size() < targets.size():
		var hand := Sprite2D.new()
		hand.texture = HAND
		hand.scale = Vector2.ONE * 110.0 / HAND.get_width()
		hand.z_index = 12
		_street.add_child(hand)
		_hands.append(hand)
	for i in _hands.size():
		_hands[i].visible = i < targets.size() and is_instance_valid(targets[i])
		if _hands[i].visible:
			var t := targets[i]
			var tall: float = t.tall if t is Thing else 300.0 * t.scale.y
			_hands[i].position = t.position + Vector2(20, -tall * 0.45 - absf(sin(_time * 4.0)) * 34.0)


func _tap(what: Node2D) -> void:
	if what in targets:
		targets.erase(what)
		next.emit()
	elif what is NpcCar:
		what.cheer()


func _thing(name: String, at: Vector2, wide: float, front := false) -> Thing:
	var t := Thing.new(Data.thing(name), at, wide)
	_street.add_child(t)
	_street.move_child(t, _street.car.get_index() if front else _street.friends.get_index())
	if not front:
		t.touch_above()
	t.tapped.connect(_tap.bind(t))
	return t


func _say(who: Node2D, picture: Texture2D, words: String) -> void:
	await _street.say(who, picture, words)


## 길 잃은 아기 자동차를 엄마 버스에게 데려다준다
func _garage() -> void:
	var guide: NpcCar = _street.guide
	var baby := NpcCar.new("friend_baby", Vector2(820, 985), 0.78)
	baby.chatty = false
	_street.add_child(baby)
	_street.move_child(baby, _street.car.get_index())
	baby.tapped.connect(func() -> void: _tap(baby))
	baby.surprise(3.0)
	await _say(baby, Cards.face("friend_bus"), "엄마, 어디 있어요?")
	targets = [baby]
	_say(guide, Cards.face("friend_baby"), "아기가 길을 잃었어요!")
	await next
	baby.cheer()
	_street.drive(560.0)
	await _say(baby, HEART, "같이 가요!")
	targets = [friend]
	_say(guide, Cards.face("friend_bus"), "엄마 버스를 찾아 줘요!")
	await next
	_street.drive(780.0)
	await baby.drive_to(1090.0, 1.0).finished
	baby.cheer()
	friend.cheer()
	await _say(friend, HEART, "고마워! 우리 아기 찾았다!")


## 덤불에 들어간 공을 찾는다. 두 번째로 들춰 본 덤불에 있다
func _racing() -> void:
	var bushes: Array[Node2D] = []
	for x: float in [430.0, 800.0, 1090.0]:
		bushes.append(_thing("bush", Vector2(x, Data.LAWN + 20.0), 240.0))
	friend.surprise(2.0)
	await _say(friend, Data.thing("ball"), "내 공이 없어졌어!")
	targets.assign(bushes)
	_say(_street.guide, Data.thing("bush"), "덤불을 눌러 봐요!")
	for i in 2:
		var before := targets.duplicate()
		await next
		var bush: Thing = before.filter(func(b: Node2D) -> bool: return b not in targets)[0]
		bush.shake()
		Sound.play("pour")
		_street.drive(bush.position.x - 230.0)
		if i == 1:
			targets.clear()
			var ball := _thing("ball", bush.position - Vector2(0, 60), 110.0, true)
			var roll := create_tween()
			roll.tween_property(ball, "position", bush.position + Vector2(60, -260), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			roll.tween_property(ball, "position", friend.position + Vector2(-230, 40), 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
			await roll.finished
	friend.cheer()
	await _say(friend, Data.thing("ball"), "찾았다! 고마워!")


## 나무에 걸린 연: 나무를 세 번 흔들면 떨어진다
func _tuning() -> void:
	var tree := _thing("tree", Vector2(900, Data.LAWN + 26.0), 380.0)
	var kite := _thing("kite", Vector2(960, Data.LAWN - 250.0), 120.0)
	_street.move_child(kite, tree.get_index() + 1)
	kite.tapped.connect(func() -> void: _tap(tree))
	friend.surprise(2.0)
	await _say(friend, Data.thing("kite"), "연이 나무에 걸렸어!")
	targets = [tree]
	_say(_street.guide, Data.thing("tree"), "나무를 톡톡 흔들어요!")
	for i in 3:
		await next
		tree.shake()
		kite.shake()
		Sound.play("pour")
		if i < 2:
			targets = [tree]
	var fall := create_tween()
	fall.tween_property(kite, "position", friend.position + Vector2(-250, 30), 1.3).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	fall.parallel().tween_property(kite, "rotation", 0.5, 0.4)
	fall.parallel().tween_property(kite, "rotation", 0.0, 0.5).set_delay(0.8)
	await fall.finished
	friend.cheer()
	await _say(friend, Data.thing("kite"), "고마워! 같이 날리자!")


## 꺼진 가로등 셋을 켠다. 켤 때마다 거리가 밝아진다
func _cinema() -> void:
	var dark := ColorRect.new()
	dark.color = Color(0.03, 0.03, 0.16, 0.55)
	dark.position = Vector2(-320, -180)
	dark.size = Vector2(2560, 1440)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_street.add_child(dark)
	_street.move_child(dark, _street.friends.get_index())
	var lamps: Array[Node2D] = []
	for x: float in [470.0, 830.0, 1130.0]:
		lamps.append(_thing("lamp", Vector2(x, Data.LAWN + 22.0), 130.0))
	friend.surprise(2.0)
	await _say(friend, Data.thing("lamp"), "깜깜해서 무서워!")
	targets.assign(lamps)
	_say(_street.guide, Data.thing("lamp"), "가로등을 켜 줘요!")
	for i in 3:
		var before := targets.duplicate()
		await next
		var lamp: Thing = before.filter(func(l: Node2D) -> bool: return l not in targets)[0]
		Sound.play("fit")
		lamp.shake()
		_light(lamp)
		create_tween().tween_property(dark, "color:a", 0.55 - 0.18 * (i + 1), 0.4)
	await _street.pause(0.6)
	friend.cheer()
	await _say(friend, HEART, "와, 환하다! 고마워!")


func _light(lamp: Thing) -> void:
	var glow := Sprite2D.new()
	var ball := GradientTexture2D.new()
	ball.gradient = Gradient.new()
	ball.gradient.colors = PackedColorArray([Color(1, 0.9, 0.6, 0.6), Color(1, 0.9, 0.55, 0.0)])
	ball.fill = GradientTexture2D.FILL_RADIAL
	ball.fill_from = Vector2(0.5, 0.5)
	ball.fill_to = Vector2(1.0, 0.5)
	glow.texture = ball
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.position = Vector2(0, -lamp.tall * 0.9)
	glow.scale = Vector2.ZERO
	lamp.add_child(glow)
	create_tween().tween_property(glow, "scale", Vector2(4.6, 4.6), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 정지 표지판을 눌러 자동차를 세우면 오리 가족이 길을 건넌다
func _study() -> void:
	var board := Thing.new(load("res://assets/sprites/sign_stop.svg"), Vector2(470, Data.LAWN - 130.0), 190.0)
	var pole := ColorRect.new()
	pole.color = Color("b9b2cc")
	pole.position = Vector2(-8, -12)
	pole.size = Vector2(16, 150)
	pole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pole.show_behind_parent = true
	board.add_child(pole)
	_street.add_child(board)
	_street.move_child(board, _street.friends.get_index())
	board.touch_above()
	board.tapped.connect(_tap.bind(board))
	var ducks: Array[Thing] = []
	for i in 4:
		var big := i == 0
		var duck := _thing("duck" if big else "duckling", Vector2(800 - i * 95 + (0 if big else -20), Data.LAWN + 14.0), 150.0 if big else 88.0)
		ducks.append(duck)
	await _say(friend, Data.thing("duck"), "여기, 오리 가족이 있어!")
	targets = [board]
	_say(_street.guide, load("res://assets/sprites/sign_stop.svg"), "정지 표지판을 눌러요!")
	await next
	board.shake()
	Sound.play("beep")
	for who: String in _street.friends.cars:      # 모두 멈춰서 기다려 준다
		_street.friends.wait_for(who, 6.0)
	_street.car.smile(5.0)
	for i in ducks.size():
		_street.move_child(ducks[i], _street.car.get_index())      # 이제 친구들 앞으로 지나간다
		var walk := create_tween()
		walk.tween_interval(i * 0.25)
		walk.tween_property(ducks[i], "position", ducks[i].position + Vector2(420, 285), 3.2)
	for step in 16:                          # 뒤뚱뒤뚱
		for i in ducks.size():
			ducks[i].picture = Data.thing(("duck" if i == 0 else "duckling") + ("2" if (step + i) % 2 else ""))
		if step % 4 == 0:
			Sound.play("bubble")
		await _street.pause(0.25)
	friend.cheer()
	await _say(friend, Data.thing("duck"), "기다려 줘서 고마워!")
