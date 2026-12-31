extends "res://scripts/race_track.gd"
## 꾹 눌러 달리기: 큰 버튼을 누르고 있으면 달리고, 떼면 천천히 멈춘다. 굽은 길에서는 게임이 방향을 잡아 준다.
## 길 위의 코인 줄을 모으고 풍선을 터뜨린다. 말랑한 공에 부딪쳐도 살짝 느려질 뿐이다.
## 친구들은 늘 곁에서 달리고, 결승선 앞에서 기다렸다가 함께 넘는다. 순위와 시간 제한, 게임 오버가 없다.

const Races := preload("res://data/race_data.gd")
const Cars := preload("res://data/car_data.gd")
const Iso := preload("res://scripts/iso.gd")
const SIGNAL := preload("res://assets/sprites/signal.webp")
const SignalRun := preload("res://scripts/mission_signal.gd")
const HOLD := preload("res://assets/sprites/icon_hold.svg")
const HAND := preload("res://assets/sprites/icon_press.svg")
const BAR_ART := preload("res://assets/sprites/race_bar.svg")
const BITS := preload("res://assets/sprites/race_bits.svg")      # 코인, 공, 풍선 넷
const CELL := Vector2(180, 255)
const BAR := Rect2(700, 178, 780, 40)
const GUIDE_AT := 190.0
const GUIDE_AWAY := -480.0
const PURSE := Vector2(1090, 92)         # 코인 주머니 세 칸의 가운데
const PURSE_GAP := 116.0

var started := false
var pushes := 0                          # 누른 횟수
var holding := false                     # 지금 누르고 있는지
var things := Races.things()             # 길 위의 것들. 닿으면 taken이 된다
var got := {"coin": 0, "balloon": 0, "ball": 0}
var praised: Array[String] = []          # 구간마다 들은 칭찬
var waiting := false                     # 친구들이 결승선 앞에서 기다리는 중
var light := "red"

var _friend_at: Array[float] = []
var _friend_speed: Array[float] = []
var _joined := false
var _fingers := {}                       # 버튼을 누르고 있는 손가락들
var _down := false                       # 마우스나 키보드로 누르고 있는지
var _next := 0                           # 다음에 닿을 것
var _flying: Array[Dictionary] = []      # 주머니로 날아가는 코인
var _balls: Array[Dictionary] = []       # 부딪쳐 굴러가는 공
var _slot_time: Array[float] = [-9.0, -9.0, -9.0]      # 주머니 칸이 찬 때
var _time := 0.0
var _idle := 0.0
var _count := ""                         # 출발 전 3, 2, 1
var _goods := Node2D.new()
var _paper := Node2D.new()               # 손, 셋 둘 하나
var _frame := Node2D.new()               # 진행 막대의 틀. 한 번만 그린다
var _meter := Node2D.new()               # 막대와 동전 주머니. 바뀌었을 때만 다시 그린다
var _shown := Vector3i(-1, 0, 0)
var _pole := Sprite2D.new()              # 출발 신호등: 셋, 둘에 빨강, 하나에 노랑, 출발에 초록


func _build() -> void:
	super()
	finish = Races.LENGTH
	for f in Races.FRIENDS:
		add_friend(f.who, f.lane)
		_friend_at.append(f.ahead if f.lane == 0 else f.behind)
		_friend_speed.append(0.0)
	_pole.texture = SIGNAL
	_pole.offset = Vector2(0, -327)
	_pole.scale = Vector2(0.62, 0.62)
	_pole.draw.connect(func() -> void: SignalRun.draw_lamp(_pole, light, _time))
	add_child(_pole)
	_goods.z_index = 2
	_goods.draw.connect(_draw_goods)
	add_child(_goods)
	for part: Node2D in [_frame, _meter]:
		part.z_index = 8
		add_child(part)
	_frame.draw.connect(_draw_frame)
	_meter.draw.connect(_draw_meter)
	_paper.z_index = 8
	_paper.draw.connect(_draw_paper)
	add_child(_paper)


func _start() -> void:
	button.pulse = false
	bubble.show_picture(say_at, HOLD, "길게 누르면 달려요!", say_lean)
	await wait(1.3)
	for n: String in ["3", "2", "1"]:
		_count = n
		light = "yellow" if n == "1" else "red"
		car.crouch({"3": 0.4, "2": 0.7, "1": 1.0}[n])      # 셀수록 더 웅크린다
		Sound.speak({"3": "셋", "2": "둘", "1": "하나"}[n])
		Sound.play("beep")
		await wait(0.65)
	_count = "출발!"
	light = "green"
	Sound.speak(_count)
	Sound.layer("launch")
	car.launch()
	sparks.spray("dust", car.position - Vector2(150, 10), 7, 30.0, Vector2(-260, 0))
	started = true
	button.pulse = not holding
	await wait(0.8)
	_count = ""


# ---------------------------------------------------------------- 꾹 누르기

func _push() -> void:
	_down = true
	_hold()


func _release() -> void:
	_down = false
	_hold()


## 엄지가 다른 곳에 닿아 있어도, 손가락이 버튼 밖으로 미끄러져도 놓치지 않게 손가락마다 따로 본다
func _input(event: InputEvent) -> void:
	if not event is InputEventScreenTouch:
		return
	if event.pressed and Rect2(button.position, button.size).has_point(make_input_local(event).position):
		_fingers[event.index] = true
	elif not event.pressed:
		_fingers.erase(event.index)
	_hold()


## 다른 앱으로 나가면 손을 뗀 것으로 본다
func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_fingers.clear()
		_down = false
		_hold()


func _hold() -> void:
	var on := _down or not _fingers.is_empty()
	if on == holding:
		return
	holding = on
	button.fill = Color("38a832") if on else Color("5cc94a")
	button.pulse = started and not on
	if not on or finished:
		return
	pushes += 1
	_idle = 0.0
	if started:
		bubble.dismiss()
		Sound.play("push")


# ---------------------------------------------------------------- 달리기

func bend(at: float) -> float:
	return Races.bend(at)


func _process(delta: float) -> void:
	_time += delta
	if started:
		_drive(delta)
	if podium == null:                   # 시상대에 오르면 트랙을 따라가지 않는다
		_steer(delta)
		_run_friends(delta)
	scroll()
	_pole.position = Vector2(screen_x(560.0), 634)
	_pole.visible = place < 2400.0
	if _pole.visible:
		_pole.queue_redraw()
	_goods.queue_redraw()
	var busy := _count != "" or _needs_hand()
	if busy or _paper.has_meta("drawn"):
		_paper.queue_redraw()
		if busy:
			_paper.set_meta("drawn", true)
		else:
			_paper.remove_meta("drawn")
	var now := Vector3i(int(BAR.size.x * minf(1.0, place / finish) / 2.0), got.coin - _flying.size(), int(_time * 60.0) if _slot_time.any(func(at: float) -> bool: return _time - at < 0.5) else 0)
	if now != _shown:
		_shown = now
		_meter.queue_redraw()


func _drive(delta: float) -> void:
	if finished:                         # 결승선을 지나 천천히 멈춘다
		velocity = maxf(0.0, velocity - 700.0 * delta)
	elif holding:
		velocity = minf(Races.SPEED, velocity + Races.SPEED_UP * delta)
		Idle.stay_awake()                # 누르고 있는 동안은 새로 누르지 않아도 졸지 않는다
	else:
		velocity = maxf(0.0, velocity - Races.SLOW_DOWN * delta)
		if velocity == 0.0:
			_idle += delta
		if _idle > Races.REMIND:
			_idle = -4.0
			bubble.show_picture(say_at, HOLD, "길게 눌러 봐요!" if pushes == 0 or fposmod(_time, 2.0) < 1.0 else "여기서 기다릴게!", say_lean)
	place += velocity * delta
	while _next < things.size() and things[_next].at - Races.REACH[things[_next].what] <= place:
		_take(things[_next])
		_next += 1
	for s in Races.SECTIONS:
		if place >= s.at and s.words not in praised:
			_praise(s.words)
	if finished:
		return
	if place >= finish - Feel.SLOW_AHEAD:
		velocity = maxf(velocity, 620.0)         # 느리게 들어와도 결승선을 다 지나간다
		slow_motion()
	if place >= finish:
		_cross()


## 길을 따라 방향을 잡아 준다(auto-steer): 내 자동차가 굽이를 따라 오르내리며 몸을 튼다.
## 안내자는 신나게 달리는 동안 화면 밖으로 물러났다가, 느려지거나 멈추면 곁으로 온다(화면이 덜 붐비고 가볍다)
func _steer(delta: float) -> void:
	car.position.y = LANES[1] + bend(place)
	car.rotation = slope(place)
	var beside := place + guide.position.x - HOME_X
	guide.position.y = 606.0 + bend(beside)
	guide.position.x = move_toward(guide.position.x, GUIDE_AWAY if velocity > 450.0 and not finished else GUIDE_AT, 420.0 * delta)
	guide.visible = guide.position.x > GUIDE_AWAY
	guide.set_process(guide.visible)
	guide.moving = velocity > 30.0 or guide.position.x < GUIDE_AT
	if guide.moving:
		guide.look_right()


## 친구들(rubber band): 앞뒤 두 자리를 천천히 오가며 늘 곁에서 달린다. 벌어지면 따라붙고 앞서면 늦춘다
func _run_friends(delta: float) -> void:
	if not waiting and place > finish - Races.WAIT_FROM:
		waiting = true
	if waiting and not _joined and place > finish - Races.JOIN - Races.WAIT_AT[0]:
		_joined = true
		for friend in friends:
			friend.look_right()
	for i in friends.size():
		var f := Races.FRIENDS[i]
		var goal := place + lerpf(f.behind, f.ahead, smoothstep(-0.35, 0.35, sin(_time * f.turn + f.from)))
		var fast := velocity * Races.FAST + (240.0 if started else 0.0)
		if _joined:
			goal = place + Races.JOIN_AT[i]
			fast = velocity * 1.2 + 120.0
		elif waiting:
			goal = finish - Races.WAIT_AT[i]
			fast = Races.SPEED * Races.HURRY
		var speed := clampf((0.0 if waiting and not _joined else velocity) + (goal - _friend_at[i]) * Races.PULL * (2.5 if waiting else 1.0), 0.0 if waiting else velocity * Races.SLOW, fast)
		_friend_speed[i] = move_toward(_friend_speed[i], speed, (6000.0 if waiting else 1800.0) * delta)
		var before := _friend_at[i]
		_friend_at[i] += _friend_speed[i] * delta
		if started and not waiting:
			_friend_at[i] = clampf(_friend_at[i], maxf(before, place - Races.FAR), maxf(before, place + Races.FAR))
		var friend := friends[i]
		friend.moving = _friend_speed[i] > 30.0
		friend.position = Vector2(screen_x(_friend_at[i]), LANES[f.lane] + bend(_friend_at[i]))
		friend.rotation = slope(_friend_at[i])
		if waiting and not _joined and not friend.moving and friend.heading.x > 0.0:      # 돌아서서 나를 부른다
			friend.heading = Iso.toward(7)
			friend.cheer()
			if i == 0:
				Sound.speak("어서 와, 같이 가자!")


# ---------------------------------------------------------------- 길 위의 것

func _take(thing: Dictionary) -> void:
	thing.taken = true
	got[thing.what] += 1
	var at := Vector2(screen_x(thing.at), _high(thing))
	match thing.what:
		"coin":
			Sound.coin()
			sparks.spray("shine", at, 2, 30.0)
			_flying.append({"from": at, "age": 0.0, "slot": mini(2, (got.coin - 1) * 3 / _coins())})
			car.smile(0.5)
		"balloon":
			Sound.layer("balloon")
			sparks.spray("star", at - Vector2(0, 30), 8, 40.0, Vector2(velocity * 0.3, 0))
			car.smile(0.8)
		"ball":                          # 튕겨 나가지 않는다. 공이 굴러가고 나는 살짝 느려진다
			Sound.layer("bump")
			velocity *= Races.BUMP_SLOW
			car.wobble(0.1)
			sparks.spray("dust", at, 4, 30.0)
			_balls.append({"at": thing.at, "age": 0.0})


func _coins() -> int:
	return Races.COIN_ROWS.size() * Races.COIN_ROW


## 길 위의 것이 떠 있는 높이(화면 y)
func _high(thing: Dictionary) -> float:
	return LANES[1] + bend(thing.at) - {"coin": 78.0, "balloon": 150.0, "ball": 52.0}[thing.what]


func _praise(words: String) -> void:
	praised.append(words)
	Sound.speak(words)
	guide.smile(1.6)
	for friend in friends:
		friend.smile(1.6)
	car.smile(1.6)
	sparks.spray("star", Vector2(BAR.position.x + BAR.size.x * place / finish, BAR.get_center().y), 5, 20.0)


func _cross() -> void:
	finished = true
	Sound.layer("cross")
	sparks.spray("star", Vector2(HOME_X + 60.0, 560), 14, 80.0)
	Burst.fire(self, Vector2(HOME_X + 60.0, 420), 30)
	await wait(1.5)
	create_tween().tween_property(car, "rotation", 0.0, 0.2)
	party()


func _process_goods(delta: float) -> void:
	for f in _flying:
		f.age += delta
		if f.age >= 0.45:
			f.done = true
			var each := _coins() / 3
			if got.coin >= (f.slot + 1) * each and _slot_time[f.slot] < 0.0:
				_slot_time[f.slot] = _time
				Sound.play("twinkle")
				sparks.spray("star", _slot(f.slot), 4, 20.0)
	_flying.assign(_flying.filter(func(f: Dictionary) -> bool: return not f.has("done")))
	for b in _balls:
		b.age += delta
	_balls.assign(_balls.filter(func(b: Dictionary) -> bool: return b.age < 1.3))


func _slot(i: int) -> Vector2:
	return PURSE + Vector2((i - 1) * PURSE_GAP, 0)


## 코인, 풍선, 공을 그림 한 장으로 한 번에 그린다
func _draw_goods() -> void:
	_process_goods(get_process_delta_time())
	for i in range(maxi(0, _next - 1), things.size()):
		var thing := things[i]
		var x := screen_x(thing.at)
		if x > SEEN.y:
			break
		if thing.has("taken"):
			continue
		var beat := sin(_time * 4.0 + thing.no * 0.9)
		var y := _high(thing)
		match thing.what:
			"coin":
				_bit(0, Vector2(x, y + beat * 7.0), Vector2(0.56 * (0.9 + 0.1 * cos(_time * 5.0 + thing.no)), 0.56))
			"ball":
				_bit(1, Vector2(x, y), Vector2(0.62, 0.62 * (1.0 + beat * 0.03)))
			"balloon":
				_bit(2 + thing.no % 4, Vector2(x + beat * 5.0, y), Vector2(0.92, 0.92), beat * 0.05)
	for b in _balls:                     # 통통 튀며 앞으로 굴러간다
		var t: float = b.age
		var hop := absf(sin(t * 5.5)) * 190.0 * (1.0 - t * 0.6)
		var at: float = b.at + t * 1250.0
		_bit(1, Vector2(screen_x(at), LANES[1] + bend(at) - 52.0 - hop), Vector2(0.62, 0.62), t * 9.0, 1.0 - smoothstep(1.0, 1.3, t))
	for f in _flying:
		var t := smoothstep(0.0, 0.45, f.age)
		var to: Vector2 = f.from.lerp(_slot(f.slot), t) - Vector2(0, sin(t * PI) * 70.0)
		_bit(0, to, Vector2.ONE * lerpf(0.6, 0.34, t))
	_goods.draw_set_transform(Vector2.ZERO)


## 그림판의 한 칸. 코인과 공은 칸의 위쪽 네모가 가운데, 풍선은 풍선의 배가 가운데
func _bit(cell: int, at: Vector2, how_big: Vector2, turn := 0.0, alpha := 1.0) -> void:
	_goods.draw_set_transform(at, turn, how_big)
	_goods.draw_texture_rect_region(BITS, Rect2(-CELL.x / 2.0, -CELL.x / 2.0, CELL.x, CELL.y), Rect2(cell * CELL.x, 0, CELL.x, CELL.y), Color(1, 1, 1, alpha))


# ---------------------------------------------------------------- 위쪽 표시

func _draw_paper() -> void:
	if _needs_hand():
		_draw_hand()
	if _count != "":
		var font := PictureBubble.FONT
		_paper.draw_string_outline(font, Vector2(460, 540), _count, HORIZONTAL_ALIGNMENT_CENTER, 1000, 260, 50, Color.WHITE)
		_paper.draw_string(font, Vector2(460, 540), _count, HORIZONTAL_ALIGNMENT_CENTER, 1000, 260, Color("f04a3c") if _count != "출발!" else Color("3fae4a"))


## 멈춰 있을 때만 손이 나온다
func _needs_hand() -> bool:
	return not started or not finished and not holding and velocity < 200.0


func _draw_frame() -> void:
	_part(_frame, Rect2(0, 0, 800, 196), Rect2(690, 36, 800, 196))
	_frame.draw_texture_rect(GATE, Rect2(BAR.end + Vector2(-60, -84), Vector2(120, 107)), false)


## 막대가 차오르고 내 자동차 색 점이 나아간다. 코인 주머니의 동전 세 개는 모은 만큼 아래에서부터 차오른다
func _draw_meter() -> void:
	var t := clampf(place / finish, 0.0, 1.0)
	var wide := maxf(BAR.size.y, BAR.size.x * t)
	_part(_meter, Rect2(10, 202, wide, 40), Rect2(BAR.position, Vector2(wide, 40)))
	var me := BAR.position + Vector2(maxf(20.0, BAR.size.x * t), 20)
	for dot: Array in [[32.0, Color.WHITE], [24.0, Cars.paint(GameState.car_color)]]:
		_part(_meter, Rect2(3, 251, 94, 94), Rect2(me - Vector2(dot[0], dot[0]), Vector2(dot[0], dot[0]) * 2.0), dot[1])
	var each := _coins() / 3.0
	for i in 3:
		var full := clampf((got.coin - _flying.size()) / each - i, 0.0, 1.0)
		var pop := maxf(0.0, 1.0 - (_time - _slot_time[i]) * 2.5) if _slot_time[i] >= 0.0 else 0.0
		var r := 46.0 * (1.0 + pop * 0.35)
		if full > 0.0:
			_part(_meter, Rect2(104, 252 + 92.0 * (1.0 - full), 92, 92.0 * full), Rect2(_slot(i) + Vector2(-r, r - r * 2.0 * full), Vector2(r * 2.0, r * 2.0 * full)))


## 위쪽 표시는 그림 한 장(race_bar)에서 잘라 그린다. 도형을 따로따로 그리는 것보다 훨씬 가볍다
func _part(on: Node2D, from: Rect2, to: Rect2, tint := Color.WHITE) -> void:
	on.draw_texture_rect_region(BAR_ART, to, Rect2(from.position * 1.5, from.size * 1.5), tint)


## 버튼을 꾹 누르는 손: 내려와 눌러 고리가 퍼지고, 누른 채 머문다
func _draw_hand() -> void:
	var t := fposmod(_time, 2.2)
	var press := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(1.9, 2.2, t))
	var at := button.position + button.size / 2.0
	if t > 0.35 and t < 1.9:
		var ring := fposmod(t - 0.35, 0.75) / 0.75
		_paper.draw_arc(at, 60.0 + ring * 130.0, 0.0, TAU, 48, Color(1, 1, 1, 0.8 * (1.0 - ring)), 14.0, true)
	var size := Vector2.ONE * lerpf(230.0, 200.0, press)
	_paper.draw_texture_rect(HAND, Rect2(at + Vector2(-70, -50) + Vector2(46, 70) * (1.0 - press), size), false)
