extends Node2D
## 산책길: 친구 자동차들이 돌아다니는 거리. 처음 오면 작은 사건을 도와주고(street_story.gd), 그다음부터는
## 떨어진 것 줍기·꽃에 물 주기·인사하기를 한다. 길을 누르면 내 자동차가 그리로 달려간다. 순서도 벌칙도 없다.

signal earned(coins: int, at: Vector2)   # 작은 일을 다 해서 코인을 받는다(저장은 끝났다)
signal helped(at: Vector2)               # 사건을 도와주었다

const World := preload("res://data/world_data.gd")
const Data := preload("res://data/street_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const Village := preload("res://scripts/village.gd")
const Strollers := preload("res://scripts/strollers.gd")
const Thing := preload("res://scripts/street_thing.gd")
const Story := preload("res://scripts/street_story.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const Flyer := preload("res://scripts/flyer.gd")
const Burst := preload("res://scripts/burst.gd")
const Cards := preload("res://data/card_data.gd")
const STAR := preload("res://assets/sprites/star.svg")
const HEART := preload("res://assets/sprites/heart.svg")
const CHECK := preload("res://assets/sprites/badge_check.svg")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const BIG := 0.82                        # 내 자동차 크기
const SPEED := 950.0
const PILL := Vector2(330, 112)          # 위쪽의 할 일 표시 하나
const PILL_TOP := 34.0

var village := "garage"
var car := Car.new(true)
var guide := NpcCar.new("guide", Vector2(1720, 1000), 0.82)
var friends: Strollers
var bubble := PictureBubble.new()
var things := {}                         # 작은 일 번호 → 아직 남은 Thing들
var done := {}                           # 작은 일 번호 → 한 개수
var story: Story

var _drive: Tween
var _list := Node2D.new()
var _met := {}                           # 이번에 인사한 친구
var _shown := {}                         # 그리는 동안 그림이 해제되지 않게 들고 있는다


func _init(id := "garage") -> void:
	village = id


func _ready() -> void:
	add_child(Scenery.new(village, true, "lane"))
	Village._add_touch(self, Rect2(-320, 830, 2560, 430), _go_to_touch)
	var out: Array = Data.FRIENDS.duplicate()
	if village not in GameState.stories:
		out.erase(Data.STORIES[village].friend)      # 사건의 주인공은 따로 서 있다
	elif "garage" in GameState.stories:
		out.append("baby")
	friends = Strollers.new(out, Data.FAR_LANE, 0.66)
	friends.greeted.connect(_greet)
	add_child(friends)
	add_child(guide)
	car.position = Vector2(-450, Data.LANE)
	car.scale = Vector2(BIG, BIG)
	Village._add_touch(car, Rect2(-210, -320, 420, 340), func() -> void:
		car.cheer()
		Sound.chat("me"))
	add_child(car)
	_list.draw.connect(_draw_list)
	_list.z_index = 5
	add_child(_list)
	add_child(bubble)
	drive(330.0)
	if village in GameState.stories:
		await pause(1.0)
		_set_chores()
		await _talk_a_while()
	else:
		story = Story.new()
		add_child(story)
		story.start(self)


func _process(_delta: float) -> void:
	_list.queue_redraw()


## 이 화면이 사라지면 함께 멈추는 기다림
func pause(seconds: float) -> Signal:
	var t := create_tween()
	t.tween_interval(seconds)
	return t.finished


# ---------------------------------------------------------------- 내 자동차

func _go_to_touch() -> void:
	drive(get_local_mouse_position().x)


## x까지 달려간다. 달리는 중에 다시 부르면 새 자리로 간다
func drive(x: float) -> void:
	x = clampf(x, 190.0, 1340.0)
	if _drive:
		_drive.kill()
	car.scale.x = BIG if x >= car.position.x or car.position.x < 0.0 else -BIG
	if absf(x - car.position.x) < 12.0:
		car.speed = 0.0
		return
	_drive = car.drive_to(x, maxf(0.35, absf(x - car.position.x) / SPEED))
	_drive.tween_interval(0.25)
	_drive.tween_callback(func() -> void: car.scale.x = BIG)


# ---------------------------------------------------------------- 말풍선

## 누가 말하는지에 따라 말풍선 자리를 정하고, 다 말할 때까지 기다린다
func say(who: Node2D, picture: Texture2D, words: String) -> void:
	var at := who.position + Vector2(0, -345.0 * absf(who.scale.y))
	bubble.popup(at, [picture], words)
	if who is NpcCar:
		who.smile(0.8)
	await pause(maxf(1.5, Sound.length_of(words) + 0.45))


## 사건이 없는 날: 안내자와 친구가 짧은 이야기를 나눈다. 인사하거나 무엇을 누르면 그만둔다.
func _talk_a_while() -> void:
	for line: Array in Data.TALKS[village]:
		if not done.values().all(func(n: int) -> bool: return n == 0):
			return
		var who: Node2D = guide if line[0] == "guide" else friends.cars[line[0]]
		if who != guide:
			friends.wait_for(line[0], Data.TALK_GAP + 0.6)
		await say(who, HEART, line[1])
	if done.values().all(func(n: int) -> bool: return n == 0):
		remind()


## 남은 일 하나를 알려 준다
func remind() -> void:
	for i: int in Data.CHORES[village].size():
		if not GameState.chore_done(village, i):
			say(guide, chore_picture(Data.CHORES[village][i]), Data.CHORES[village][i].words)
			return
	say(guide, STAR, "미션을 하면 또 생겨요!")


# ---------------------------------------------------------------- 작은 일

func chore_picture(chore: Dictionary) -> Texture2D:
	match chore.kind:
		"water":
			return Data.thing("can")
		"greet":
			return Cards.face("friend_police")
	return Data.thing(chore.thing)


func _set_chores() -> void:
	for i: int in Data.CHORES[village].size():
		var chore: Dictionary = Data.CHORES[village][i]
		var over := GameState.chore_done(village, i)
		done[i] = chore.count if over else 0
		things[i] = []
		if chore.kind == "greet":
			continue
		for k: int in chore.count:
			var thing: Thing
			if chore.kind == "water":
				thing = Thing.new(Data.thing("bloom" if over else "wilt"), Vector2(Data.FLOWER_AT[k], Data.LAWN + 18.0), 150.0)
				add_child(thing)
				move_child(thing, friends.get_index())
				thing.touch_above()
			elif over:
				continue
			else:
				thing = Thing.new(Data.thing(chore.thing), Data.PICK_AT[k], 105.0)
				add_child(thing)
				move_child(thing, car.get_index())
			if not over:
				thing.pulse = true
				things[i].append(thing)
				thing.tapped.connect(_water.bind(i, thing) if chore.kind == "water" else _pick.bind(i, thing))


func _pick(i: int, thing: Thing) -> void:
	if thing not in things[i]:
		return
	things[i].erase(thing)
	drive(thing.position.x - 200.0)
	Sound.play("fit")
	Flyer.send(self, thing.picture, thing.position - Vector2(0, 60), _pill_at(i), 105.0 / thing.picture.get_width(), 0.6).landed.connect(Sound.play.bind("bubble"))
	thing.queue_free()
	_step(i, "pick")


func _water(i: int, thing: Thing) -> void:
	if thing not in things[i]:
		return
	things[i].erase(thing)
	thing.pulse = false
	drive(thing.position.x - 250.0)
	var can := Sprite2D.new()                # 물뿌리개가 날아와 기울고 물방울이 떨어진다
	can.texture = Data.thing("can")
	can.scale = Vector2(0.55, 0.55)
	can.position = thing.position + Vector2(190, -260)
	add_child(can)
	var pour := create_tween()
	pour.tween_property(can, "rotation", -0.55, 0.3)
	for k in 6:
		pour.tween_callback(func() -> void:
			if k % 2 == 0:
				Sound.play("pour")
			_drop(can.position + Vector2(-125 + k % 3 * 14, -10)))
		pour.tween_interval(0.1)
	pour.tween_callback(func() -> void:
		thing.picture = Data.thing("bloom")
		thing.shake()
		Sound.play("yum")
		Burst.fire(self, thing.position - Vector2(0, 150), 10, 420.0)
		_step(i, "water"))
	pour.tween_property(can, "modulate:a", 0.0, 0.25)
	pour.tween_callback(can.queue_free)


func _drop(at: Vector2) -> void:
	var drop := Sprite2D.new()
	drop.texture = preload("res://assets/sprites/icon_drop.svg")
	drop.scale = Vector2.ONE * 34.0 / drop.texture.get_width()
	drop.position = at
	add_child(drop)
	var fall := create_tween()
	fall.tween_property(drop, "position:y", at.y + 160.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.tween_callback(drop.queue_free)


## 서로 다른 친구에게 한 번씩 인사한 것만 센다
func _greet(who: String) -> void:
	bubble.dismiss()
	for i: int in done:
		if Data.CHORES[village][i].kind == "greet" and not _met.has(who) and done[i] < Data.CHORES[village][i].count:
			_met[who] = true
			_step(i, "greet")


func _step(i: int, kind: String) -> void:
	done[i] += 1
	var chore: Dictionary = Data.CHORES[village][i]
	if done[i] >= chore.count:               # 저장부터 한다. 도중에 나가도 받은 코인은 남는다
		earned.emit(GameState.finish_chore(village, i), _pill_at(i))
	GameState.count_up(kind)
	if done[i] < chore.count:
		return
	await pause(2.1 if kind == "greet" else 0.6)     # 친구의 인사가 끝난 뒤에
	car.cheer()
	await say(car, chore_picture(chore), Data.DONE_WORDS[kind])
	remind()


# ---------------------------------------------------------------- 위쪽 할 일 표시: 그림과 칸

func _pill_at(i: int) -> Vector2:
	return Vector2(World.SIZE.x / 2.0 + 185.0 + (i - 0.5) * (PILL.x + 30.0), PILL_TOP + PILL.y / 2.0)


func _draw_list() -> void:
	for i: int in done:
		var chore: Dictionary = Data.CHORES[village][i]
		var over: bool = done[i] >= chore.count
		var rect := Rect2(_pill_at(i) - PILL / 2.0, PILL)
		var box := StyleBoxFlat.new()
		box.bg_color = Color("eaffd6") if over else Color(1, 1, 1, 0.94)
		box.set_corner_radius_all(54)
		box.corner_detail = 14
		box.shadow_color = Color(0.2, 0.2, 0.3, 0.18)
		box.shadow_size = 6
		_list.draw_style_box(box, rect)
		var picture := _pictures(i, chore)
		var fit := minf(92.0 / picture.get_width(), 92.0 / picture.get_height())
		var shown := picture.get_size() * fit
		_list.draw_texture_rect(picture, Rect2(rect.position + Vector2(66, 56) - shown / 2.0, shown), false)
		for k: int in chore.count:
			var at := rect.position + Vector2(158 + k * 62, 56)
			if k < done[i]:
				_list.draw_texture_rect(CHECK, Rect2(at - Vector2(29, 29), Vector2(58, 58)), false)
			else:
				_list.draw_circle(at, 22.0, Color("e6e1ee"), true, -1.0, true)


func _pictures(i: int, chore: Dictionary) -> Texture2D:
	if not _shown.has(i):
		_shown[i] = chore_picture(chore)
	return _shown[i]


# ---------------------------------------------------------------- 사건이 끝났다

func story_done() -> void:
	helped.emit(Vector2(World.SIZE.x / 2.0, 430))
	for who: String in friends.cars:
		friends.cars[who].cheer()
	guide.cheer()
	car.cheer()
	await say(guide, STAR, "도와줘서 고마워요!")
	await pause(0.6)
	_set_chores()
	remind()
