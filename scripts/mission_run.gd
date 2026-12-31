extends "res://scripts/race_run.gd"
## 무지개 레이싱(유아 만화풍): 자동차 뒤에서 보며 세 차선의 길을 달린다. 자동차는 저절로 달리고, 왼쪽이나 오른쪽을 누르면 옆 차선으로 옮긴다.
## 별 줄을 따라가면 장애물을 만나지 않는다. 부딪쳐도 장애물이 통통 튕겨 나가고 잠깐 느려질 뿐이다. 순위, 시간 제한, 게임 오버가 없다.

const Rush := preload("res://data/rush_data.gd")
const Glow := preload("res://scripts/glow.gd")
const Road := preload("res://scripts/road_ahead.gd")
const STEER := preload("res://assets/sprites/icon_steer.svg")
const STAR := preload("res://assets/sprites/star.svg")
const CELL := 384.0                      # 그림판(rush_props) 한 칸
const CELL_FEET := 340.0
const SIZES := {"star": 0.74, "rocks": 1.28, "tires": 1.28}
const FOLLOW := 0.72                     # 카메라가 자동차를 따라 옆으로 가는 정도
const LEAN := 0.11                       # 차선을 옮길 때 몸이 기우는 정도(라디안)
const BUTTONS_FROM := 170.0              # 이 아래는 어디를 눌러도 왼쪽 반과 오른쪽 반으로 본다(위쪽은 돌아가기와 소리 버튼)
const NEAR_HAND := 3500.0                # 별 줄이 이만큼 가까워지면 처음 두 번은 손이 어느 쪽인지 알려 준다

var road := Road.new()
var left := PictureButton.new(preload("res://assets/sprites/icon_back.svg"), Vector2(60, 690), Vector2(330, 330))
var lane := 0                            # 지금 가려는 차선
var across := 0.0                        # 길 가운데에서 옆으로 벗어난 거리
var steers := 0                          # 누른 횟수
var things := Rush.things()              # 길 위의 것들. 닿으면 taken이 된다
var got := {"star": 0, "bump": 0}
var praised: Array[String] = []

var _bows := 0                           # 지나온 무지개 문
var _next := 0                           # 다음에 지나갈 것
var _tail := 0                           # 아직 화면에 보이는 첫 번째 것
var _missed := 0                         # 잇달아 부딪친 횟수
var _called := false
var _flying: Array[Dictionary] = []      # 위쪽 칸으로 날아가는 별
var _tossed: Array[Dictionary] = []      # 튕겨 나가는 장애물
var _slot_time: Array[float] = [-9.0, -9.0, -9.0]
var _behind := Node2D.new()              # 자동차보다 먼 것들과 가까운 것들
var _front := Node2D.new()


func _backdrop() -> void:
	add_child(road)


func _build() -> void:
	super()
	finish = Rush.LENGTH
	engine_top = Rush.RAINBOW_SPEED
	car.scale = Vector2(0.94, 0.94)
	car.heading = Iso.toward(4)          # 뒷모습
	car.position = road.spot(0.0, 0.0)
	guide.position = Vector2(300, 610)
	guide.z_index = 3
	say_at = Vector2(350, 455)
	for f in Rush.FRIENDS:
		var friend := add_friend(f.who, 0)
		friend.heading = Iso.toward(1 if f.lane < 0.0 else 7)
	for one: Button in [left, button]:
		one.fill = Color("ff8a3d")
		one.margin = 70.0
		one.silent = true
		one.z_index = 6
		one.focus_mode = Control.FOCUS_NONE      # 화살표 키는 차선을 옮기는 데 쓴다
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.position = Vector2(1530, 690)
	button.size = left.size
	button.pivot_offset = left.pivot_offset
	button.pulse = false
	add_child(left)
	for part: Node2D in [_behind, _front]:
		part.z_index = 1 if part == _behind else 3
		add_child(part)
	_behind.draw.connect(_draw_things.bind(_behind))
	_front.draw.connect(_draw_things.bind(_front))
	_place_friends()


func _start() -> void:
	count_down(STEER, "별을 주워 봐요!")


func _kick_dust() -> void:
	for way: float in [-1.0, 1.0]:
		sparks.spray("dust", car.position + Vector2(way * 130.0, -6), 5, 24.0, Vector2(way * 120.0, 40))


# ---------------------------------------------------------------- 왼쪽, 오른쪽

## 화면의 왼쪽 반을 누르면 왼쪽, 오른쪽 반을 누르면 오른쪽. 버튼을 빗나가도 된다. 손가락마다 따로 센다
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_LEFT, KEY_RIGHT]:
		steer(-1 if event.keycode == KEY_LEFT else 1)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch or event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		var at: Vector2 = make_input_local(event).position
		if event.pressed and at.y > BUTTONS_FROM:
			steer(-1 if at.x < World.SIZE.x / 2.0 else 1)


func steer(way: int) -> void:
	if finished:
		return
	var pressed := left if way < 0 else button
	pressed.boing(0.12)
	_idle = 0.0
	if not started:                      # 출발 전에는 들썩일 뿐이다
		car.wobble(0.05)
		return
	steers += 1
	bubble.dismiss()
	Sound.play("push", 1.0 + 0.12 * way)
	if absi(lane + way) > 1:             # 더 갈 수 없는 쪽
		car.wobble(0.06)
		return
	lane += way
	car.hop(16.0)


## 다음 별 줄로 가려면 눌러야 하는 쪽. 이미 그 차선이면 0
func way_to_stars() -> int:
	for i in range(_next, things.size()):
		if things[i].what == "star":
			return signi(things[i].lane - lane) if things[i].at - place < NEAR_HAND else 0
	return 0


# ---------------------------------------------------------------- 달리기

func _process(delta: float) -> void:
	_time += delta
	if started:
		_drive(delta)
	if podium == null:
		_steer(delta)
		_place_friends()
	scroll()
	_process_things(delta)
	show_signs()


func scroll() -> void:
	_pace()
	if podium == null:
		road.look_from(place, across * FOLLOW)
	car.speed = velocity
	if velocity > 30.0:
		Sound.engine(car.kind(), clampf(velocity / engine_top, 0.0, 1.0))


func _drive(delta: float) -> void:
	if finished:                         # 친구들 사이에 멈춘다
		var rest := maxf(20.0, finish + Rush.STOP_AT - place)
		velocity = maxf(0.0, velocity - velocity * velocity / (2.0 * rest) * delta)
		if velocity < 25.0:
			velocity = 0.0
	else:
		velocity = move_toward(velocity, Rush.RAINBOW_SPEED if Rush.is_rainbow(place) else Rush.SPEED, Rush.SPEED_UP * delta)
		Idle.stay_awake()                # 저절로 달리는 동안은 누르지 않아도 졸지 않는다
		_idle += delta
		if _idle > Rush.REMIND and way_to_stars() != 0:
			_idle = -4.0
			bubble.show_picture(say_at, STEER, "화살표를 눌러 봐요!", say_lean)
	place += velocity * delta
	while _next < things.size() and things[_next].at - Rush.TOUCH_AHEAD <= place:
		if absf(across - things[_next].lane * Rush.LANE) < Rush.REACH:
			_touch(things[_next])
		_next += 1
	while _bows < Rush.RAINBOWS.size() and place >= Rush.RAINBOWS[_bows] - 60.0:      # 무지개 문을 지나면 색종이가 날린다
		_bows += 1
		Burst.fire(self, Vector2(960, 420), 24, 800.0)
		Sound.play("twinkle")
		car.hop(30.0)
	for s in Rush.SECTIONS:
		if place >= s.at and s.words not in praised:
			praised.append(s.words)
			Sound.speak(s.words)
			sparks.spray("star", Vector2(BAR.position.x + BAR.size.x * place / finish, BAR.get_center().y), 5, 20.0)
	if not _called and place > finish - 2600.0:
		_called = true
		Sound.speak("어서 와, 같이 가자!")
		for friend in friends:
			friend.cheer()
	if not finished:
		if place > finish - 900.0:       # 결승선은 가운데로 들어간다
			lane = 0
		watch_line()


## 옆 차선으로 미끄러지듯 옮기며 몸을 기울인다
func _steer(delta: float) -> void:
	var before := across
	across = lerpf(across, lane * Rush.LANE, 1.0 - exp(-3.0 / Rush.SHIFT * delta))
	var speed := (across - before) / maxf(delta, 0.001) / 2500.0
	car.rotation = lerpf(car.rotation, clampf(speed, -1.0, 1.0) * LEAN + clampf(Rush.slope(place + 500.0) - Rush.slope(place), -0.2, 0.2) * 0.25, minf(1.0, delta * 14.0))
	car.position = Vector2(road.CENTER + across * (1.0 - FOLLOW), road.FEET)
	guide.position.x = move_toward(guide.position.x, GUIDE_AWAY if started else 300.0, 520.0 * delta)
	guide.visible = guide.position.x > GUIDE_AWAY
	guide.set_process(guide.visible)
	guide.moving = started


## 결승선 너머 길 양옆에서 나를 보고 기다린다
func _place_friends() -> void:
	for i in friends.size():
		var f := Rush.FRIENDS[i]
		var ahead: float = finish + f.at - place
		friends[i].visible = ahead < road.SIGHT * 0.8
		if friends[i].visible:
			friends[i].position = road.spot(f.lane * Rush.LANE, ahead)
			friends[i].scale = Vector2.ONE * car.scale.x * road.near(ahead)
		friends[i].set_process(friends[i].visible)


func _stand_pole() -> void:
	var ahead := 620.0 - place
	_pole.visible = ahead > -500.0
	if _pole.visible:
		_pole.position = road.spot(Rush.ROAD + 190.0, ahead)
		_pole.scale = Vector2.ONE * 1.15 * road.near(ahead)


func _cross() -> void:
	bubble.dismiss()
	left.hide()
	button.hide()
	while velocity > 0.0:
		await get_tree().process_frame
	car.rotation = 0.0
	car.face_us()
	await wait(0.3)
	party()


# ---------------------------------------------------------------- 길 위의 것

func _touch(thing: Dictionary) -> void:
	thing.taken = true
	var at := road.spot(thing.lane * Rush.LANE, thing.at - place)
	if thing.what == "star":
		got.star += 1
		_missed = 0
		Sound.coin()                     # 한 줄을 이어 먹으면 소리가 차츰 높아진다
		sparks.spray("shine", at - Vector2(0, 130), 2, 30.0)
		_flying.append({"from": at - Vector2(0, 130), "age": 0.0, "slot": mini(2, (got.star - 1) * 3 / Rush.stars())})
		return
	got.bump += 1                        # 부서지거나 튕겨 나가는 것은 장애물뿐이다
	_missed += 1
	Sound.layer("bump")
	velocity *= Rush.BUMP_SLOW
	car.wobble(0.14)
	car.hop(40.0)
	sparks.spray("dust", at, 6, 60.0)
	var way := signf(across - thing.lane * Rush.LANE)
	_tossed.append({"what": thing.what, "from": at, "way": -way if way != 0.0 else [-1.0, 1.0][thing.row % 2], "age": 0.0})
	if _missed == 2:
		_missed = 0
		bubble.show_picture(say_at, STEER, "별을 따라가요!", say_lean)


func _process_things(delta: float) -> void:
	for f in _flying:
		f.age += delta
		if f.age >= 0.45:
			f.done = true
			if got.star >= (f.slot + 1) * Rush.stars() / 3 and _slot_time[f.slot] < 0.0:
				_slot_time[f.slot] = _time
				Sound.play("twinkle")
				sparks.spray("star", _slot(f.slot), 4, 20.0)
	_flying.assign(_flying.filter(func(f: Dictionary) -> bool: return not f.has("done")))
	for t in _tossed:
		t.age += delta
	_tossed.assign(_tossed.filter(func(t: Dictionary) -> bool: return t.age < 0.9))
	while _tail < things.size() and things[_tail].at < place - 560.0:
		_tail += 1
	_behind.queue_redraw()
	_front.queue_redraw()


## 먼 것부터 그린다. 자동차보다 앞에 있는 것은 뒤쪽 판에, 지나친 것과 날아다니는 것은 앞쪽 판에
func _draw_things(on: Node2D) -> void:
	var last := _tail
	while last < things.size() and things[last].at - place < road.SIGHT:
		last += 1
	for i in range(last - 1, _tail - 1, -1):
		var thing := things[i]
		var ahead: float = thing.at - place
		if thing.has("taken") or (ahead < 0.0) != (on == _front):
			continue
		var size: float = SIZES[thing.what] * road.near(ahead) * smoothstep(road.SIGHT, road.SIGHT * 0.86, ahead)
		var at := road.spot(thing.lane * Rush.LANE, ahead)
		var wide := 1.0
		if thing.what == "star":
			var beat: float = _time * 4.0 + thing.no * 0.8
			on.draw_set_transform(at)
			if size > 0.18:              # 멀어서 점처럼 보이는 그림자는 그리지 않는다
				Glow.shadow(on, 0.0, 85.0 * size, 0.7)
			at.y -= sin(beat) * 12.0 * size
			wide = 0.88 + 0.12 * cos(beat * 0.8)
		_cell(on, thing.what, at, Vector2(size * wide, size))
	if on != _front:
		return
	for t in _tossed:                    # 통통 튀며 옆으로 굴러 나간다
		var u: float = t.age / 0.9
		var at: Vector2 = t.from + Vector2(t.way * 900.0 * u, -absf(sin(u * PI * 1.5)) * 420.0 * (1.0 - u * 0.5))
		_cell(on, t.what, at, Vector2.ONE * SIZES[t.what], t.way * u * 5.0, 1.0 - smoothstep(0.7, 1.0, u))
	for f in _flying:
		var u := smoothstep(0.0, 0.45, f.age)
		var size := lerpf(150.0, 78.0, u)
		var at: Vector2 = f.from.lerp(_slot(f.slot), u) - Vector2(0, sin(u * PI) * 60.0)
		on.draw_set_transform(Vector2.ZERO)
		on.draw_texture_rect(STAR, Rect2(at - Vector2(size, size) / 2.0, Vector2(size, size)), false)


func _cell(on: Node2D, what: String, at: Vector2, size: Vector2, turn := 0.0, alpha := 1.0) -> void:
	var n: int = Rush.CELLS[what]
	var middle := Vector2(CELL / 2.0, CELL_FEET if turn == 0.0 else 250.0)
	on.draw_set_transform(at, turn, size)
	var t: Array = road.TRIMS.data["rush_props"][n]
	var part := Rect2(t[0] * CELL, t[1] * CELL, (t[2] - t[0]) * CELL, (t[3] - t[1]) * CELL)
	on.draw_texture_rect_region(road.PROPS, Rect2(part.position - middle, part.size), Rect2(part.position + Vector2(n % 5, n / 5) * CELL, part.size), Color(1, 1, 1, alpha))
	on.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- 위쪽 표시

func _meter_now() -> Variant:
	return Vector3i(int(BAR.size.x * minf(1.0, place / finish) / 2.0), got.star - _flying.size(), int(_time * 60.0) if _slot_time.any(func(at: float) -> bool: return _time - at < 0.5) else 0)


## 출발을 기다릴 때, 처음 두 번 옮길 때, 한참 누르지 않을 때 손이 눌러야 할 버튼을 가리킨다
func _needs_hand() -> bool:
	return not started or not finished and (steers < 2 or _idle > Rush.REMIND - 2.0 or _idle < 0.0) and way_to_stars() != 0


func _draw_frame() -> void:
	_part(_frame, Rect2(0, 132, 800, 60), Rect2(690, 168, 800, 60))
	for i in 3:
		_frame.draw_circle(_slot(i), 54.0, Color.WHITE)
		_frame.draw_texture_rect(STAR, Rect2(_slot(i) - Vector2(43, 45), Vector2(86, 86)), false, Color(0.35, 0.3, 0.42, 0.22))
	_frame.draw_texture_rect(road.GATE, Rect2(BAR.end + Vector2(-66, -84), Vector2(150, 102)), false)


## 막대가 차오르고 내 자동차 색 점이 나아간다. 별 세 개는 모은 만큼 아래에서부터 차오른다
func _draw_meter() -> void:
	draw_bar([[place, Cars.paint(GameState.car_color), 32.0]])
	var from := Vector2(STAR.get_size())
	for i in 3:
		var full := clampf((got.star - _flying.size()) * 3.0 / Rush.stars() - i, 0.0, 1.0)
		var pop := maxf(0.0, 1.0 - (_time - _slot_time[i]) * 2.5) if _slot_time[i] >= 0.0 else 0.0
		var size := 86.0 * (1.0 + pop * 0.35)
		if full > 0.0:
			_meter.draw_texture_rect_region(STAR, Rect2(_slot(i) + Vector2(-size / 2.0, size * 0.477 - size * full), Vector2(size, size * full)), Rect2(0, from.y * (1.0 - full), from.x, from.y * full))


## 눌러야 할 버튼 위에서 톡톡 누르는 손
func _draw_hand() -> void:
	var way := way_to_stars()
	var on := left if way < 0 else button
	var t := fposmod(_time, 0.9) / 0.9
	var press := sin(minf(1.0, t * 2.0) * PI)
	var at := on.position + on.size / 2.0
	_paper.draw_arc(at, 60.0 + t * 130.0, 0.0, TAU, 48, Color(1, 1, 1, 0.8 * (1.0 - t)), 14.0, true)
	var size := Vector2.ONE * lerpf(220.0, 195.0, press)
	_paper.draw_texture_rect(HAND, Rect2(at + Vector2(-70, -40) + Vector2(40, 60) * (1.0 - press), size), false)
