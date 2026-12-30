extends Node2D
## 산책길: 친구 자동차들이 돌아다니는 거리. 처음 오면 작은 사건을 도와주고(street_story.gd), 그다음부터는
## 떨어진 것 줍기·꽃에 물 주기·인사하기를 한다. 땅을 누르면 내 자동차가 집과 나무를 피해 그 타일로 달려간다.
## 순서도 벌칙도 없다. 서 있는 것은 모두 stage에 있고, 앞에 있는 것이 뒤에 있는 것을 가린다.

signal earned(coins: int, at: Vector2)   # 작은 일을 다 해서 코인을 받는다(저장은 끝났다)
signal helped(at: Vector2)               # 사건을 도와주었다

const World := preload("res://data/world_data.gd")
const Data := preload("res://data/street_data.gd")
const Iso := preload("res://scripts/iso.gd")
const Stage := preload("res://scripts/iso_stage.gd")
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
const BIG := 0.7                         # 내 자동차 크기
const SPEED := 760.0                     # 땅 위에서 달리는 빠르기(px/초)
const GROUNDS := Rect2(120, 300, 1680, 720)     # 자동차가 갈 수 있는 곳(다 보이는 곳)
const REACH := 12                        # 길 찾기를 하는 타일 범위
const PILL := Vector2(330, 112)          # 위쪽의 할 일 표시 하나
const PILL_TOP := 34.0

var village := "garage"
var car := Car.new(true)
var stage := Stage.new()
var paths := AStarGrid2D.new()           # 타일 위의 길 찾기
var guide := NpcCar.new("guide", Iso.to_screen(Data.GUIDE_AT), 0.72)
var friends: Strollers
var bubble := PictureBubble.new()
var things := {}                         # 작은 일 번호 → 아직 남은 Thing들
var done := {}                           # 작은 일 번호 → 한 개수
var story: Story
var scenery: Scenery

var _drive: Tween
var _touched := Vector2.ZERO
var _list := Node2D.new()
var _met := {}                           # 이번에 인사한 친구
var _shown := {}                         # 그리는 동안 그림이 해제되지 않게 들고 있는다


func _init(id := "garage") -> void:
	village = id


func _ready() -> void:
	scenery = Scenery.new(village, true, "lane")
	add_child(scenery)
	Village._add_touch(self, Rect2(-320, 170, 2560, 1090), _go_to_touch)
	add_child(stage)
	scenery.furnish(stage)
	add_child(scenery.air)
	_lay_paths()
	var out: Array = Data.FRIENDS.duplicate()
	if village not in GameState.stories:
		out.erase(Data.STORIES[village].friend)      # 사건의 주인공은 따로 서 있다
	elif "garage" in GameState.stories:
		out.append("baby")
	friends = Strollers.new(out, stage, "lane", 0.66)
	friends.greeted.connect(_greet)
	add_child(friends)
	stage.add_child(guide)
	car.position = Iso.to_screen(Vector2(-13, Data.STAND.y))
	car.scale = Vector2(BIG, BIG)
	Village._add_touch(car, Rect2(-200, -290, 400, 370), func() -> void:
		car.cheer()
		Sound.chat("me"))
	stage.add_child(car)
	stage.arrange()
	_list.draw.connect(_draw_list)
	_list.z_index = 5
	add_child(_list)
	add_child(bubble)
	drive(Iso.to_screen(Data.STAND))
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

## 집, 나무, 꽃이 놓인 타일은 막고, 길은 잔디보다 가깝게 쳐서 되도록 길로 다니게 한다
func _lay_paths() -> void:
	paths.region = Rect2i(-REACH, -REACH, REACH * 2 + 1, REACH * 2 + 1)
	paths.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	paths.update()
	for i in range(-REACH, REACH + 1):
		for j in range(-REACH, REACH + 1):
			var at := Vector2i(i, j)
			paths.set_point_solid(at, not GROUNDS.has_point(Iso.to_screen(at)))
			paths.set_point_weight_scale(at, 1.0 if mini(absi(i), absi(j)) <= 1 else 1.8)
			for house: Vector2 in Data.HOUSES:   # 집 바로 뒤에 서면 자동차가 안 보인다
				var off := Vector2(at) - house
				if absf(off.x - off.y) <= 2.0 and off.x + off.y < 0.0 and off.x + off.y >= -5.0:
					paths.set_point_solid(at)
	for spot: Array in Iso.LAYOUT.data.scene.lane.solid:
		block(Vector2(spot[0], spot[1]))
	for p: Array in Data.TREES.lane + Data.PROPS.lane[village]:
		block(p[1])
	for lamp: Vector2 in Scenery.Light.LAMPS.lane:
		block(lamp)
	block(Data.GUIDE_AT)


func block(spot: Vector2, solid := true) -> void:
	var at := Vector2i(spot.round())
	if paths.is_in_boundsv(at):
		paths.set_point_solid(at, solid)


## 누른 자리를 이벤트에서 바로 읽어 둔다(마우스 화살표 자리는 터치와 다를 수 있다)
func _input(event: InputEvent) -> void:
	if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.is_pressed():
		_touched = make_input_local(event).position


func _go_to_touch() -> void:
	drive(_touched)


## 갈 수 있는 가장 가까운 타일. 막힌 곳을 눌렀으면 뒤에 숨지 않게 앞쪽이나 옆에서 고른다
func free_tile(at: Vector2) -> Vector2i:
	var want := Iso.to_tile(at)
	var best := Vector2i.ZERO
	var near := INF
	for i in range(-REACH, REACH + 1):
		for j in range(-REACH, REACH + 1):
			var far := want.distance_squared_to(Vector2(i, j)) + (100.0 if i + j < want.x + want.y - 0.8 else 0.0)
			if far < near and not paths.is_point_solid(Vector2i(i, j)):
				near = far
				best = Vector2i(i, j)
	return best


## 그 자리(화면 좌표)까지 달려간다. 달리는 중에 다시 부르면 지금 자리에서 새 길로 간다
func drive(to: Vector2) -> void:
	if _drive:
		_drive.kill()
	var goal := free_tile(to)
	var end := to if Iso.tile_at(to) == goal else Iso.to_screen(goal)      # 빈 타일이면 누른 바로 그 자리
	var points: Array[Vector2] = [car.position]
	if GROUNDS.has_point(car.position):
		var way := paths.get_id_path(free_tile(car.position), goal)
		for k in range(1, way.size() - 1):       # 방향이 바뀌는 타일만 남긴다
			if way[k] - way[k - 1] != way[k + 1] - way[k]:
				points.append(Iso.to_screen(way[k]))
	points.append(end)
	var line := Curve2D.new()
	var far := 0.0
	for k in points.size():
		if k > 0:
			far += Iso.distance(points[k - 1], points[k])
		if k == 0 or k == points.size() - 1:
			line.add_point(points[k])
			continue
		var a := points[k].lerp(points[k - 1], minf(0.5, 70.0 / maxf(1.0, points[k].distance_to(points[k - 1]))))
		var b := points[k].lerp(points[k + 1], minf(0.5, 70.0 / maxf(1.0, points[k].distance_to(points[k + 1]))))
		line.add_point(a, Vector2.ZERO, (points[k] - a) * 0.6)
		line.add_point(b, (points[k] - b) * 0.6, Vector2.ZERO)
	if far < 14.0:
		car.speed = 0.0
		car.face_us()
		return
	_drive = car.follow(line, maxf(0.35, far / SPEED))


## 그것 바로 옆의 빈 타일로 달려간다
func approach(what: Node2D) -> void:
	var spot := Iso.to_tile(what.position).round()
	var best := Vector2.INF
	for off: Vector2 in [Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2), Vector2(2, 0), Vector2(-2, 2), Vector2(-2, -2)]:
		var tile := Vector2i(spot + off)
		if not paths.is_in_boundsv(tile) or paths.is_point_solid(tile):
			continue
		var at := Iso.to_screen(tile)
		if best == Vector2.INF or car.position.distance_to(at) < car.position.distance_to(best):
			best = at
	drive(best if best != Vector2.INF else what.position)


# ---------------------------------------------------------------- 말풍선

## 누가 말하는지에 따라 말풍선 자리를 정하고, 다 말할 때까지 기다린다
func say(who: Node2D, picture: Texture2D, words: String) -> void:
	var at := who.position + Vector2(0, -320.0 * who.scale.y)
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
				thing = Thing.new(Data.thing("bloom" if over else "wilt"), Iso.to_screen(Data.FLOWER_AT[k]), 150.0, Data.foot("bloom"))
				stage.add_child(thing)
				thing.touch_above()
			elif over:
				continue
			else:
				thing = Thing.new(Data.thing(chore.thing), Iso.to_screen(Data.PICK_AT[k]), 105.0, Data.foot(chore.thing))
				stage.add_child(thing)
				thing.touch_above()
			if not over:
				thing.pulse = true
				things[i].append(thing)
				thing.tapped.connect(_water.bind(i, thing) if chore.kind == "water" else _pick.bind(i, thing))


func _pick(i: int, thing: Thing) -> void:
	if thing not in things[i]:
		return
	things[i].erase(thing)
	approach(thing)
	Sound.play("fit")
	Flyer.send(self, thing.picture, thing.position - Vector2(0, 60), _pill_at(i), 105.0 / thing.picture.get_width(), 0.6).landed.connect(Sound.play.bind("bubble"))
	thing.queue_free()
	_step(i, "pick")


func _water(i: int, thing: Thing) -> void:
	if thing not in things[i]:
		return
	things[i].erase(thing)
	thing.pulse = false
	approach(thing)
	var can := Sprite2D.new()                # 물뿌리개가 날아와 기울고 물방울이 떨어진다
	can.texture = Data.thing("can")
	can.scale = Vector2(0.55, 0.55)
	can.position = thing.position + Vector2(190, -235)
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
