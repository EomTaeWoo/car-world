extends "res://scripts/race_track.gd"
## 신호등 출발: 빨간불에는 멈춰 기다리고, 초록불에 큰 버튼을 누르면 다음 신호등까지 달린다.
## 빨간불에 눌러도 벌칙 없이 신호를 다시 기다린다. 초록불은 누를 때까지 켜져 있다.
## 버스와 신호등마다 겨룬다: 빨리 출발하고 달리는 동안 톡톡 누르면 먼저 닿는다. 져도 보상은 같고 트로피 개수만 셋과 둘이다.

const SIGNAL := preload("res://assets/sprites/signal.webp")
const SIGNAL_AHEAD := 300.0              # 멈춘 자동차 앞 신호등까지 거리
const LAMPS := {"red": 540.0, "yellow": 418.0, "green": 297.0}       # 땅에서 등까지 높이(그림 px)
const GLOW := {"red": Color("ff4a3d"), "yellow": Color("ffcf3d"), "green": Color("4fe05a")}
const SIGNAL_SCALE := 0.78

var light := "red"                       # 지금 앞에 있는 신호등
var stop_index := 0                      # 몇 번째 신호등 앞인지
var driving := false
var early := 0                           # 빨간불에 누른 횟수(테스트가 본다)

var taps := 0                            # 달리는 동안 누른 횟수
var rival_at := 0.0                      # 버스가 달린 거리
var rival_stop := 0                      # 버스가 서 있거나 가고 있는 신호등
var legs: Array[int] = []                # 구간마다 먼저 닿은 쪽: 나는 -1, 버스는 0

var _left := 0.0
var _again := 0
var _signals: Array[Node2D] = []
var _time := 0.0
var _boost := 0.0                        # 톡톡 눌러 더해진 빠르기
var _rival_wait := 0.0
var _rival_speed := 0.0
var _rival_top := 0.0


func _build() -> void:
	super()
	finish = Data.SIGNAL_GAP * Data.SIGNAL_COUNT
	add_friend("friend_bus", 0)
	for i in Data.SIGNAL_COUNT:
		var pole := Node2D.new()
		var s := Sprite2D.new()
		s.texture = SIGNAL
		s.offset = Vector2(0, -327)
		pole.add_child(s)
		pole.scale = Vector2(SIGNAL_SCALE, SIGNAL_SCALE)
		var glow := Node2D.new()
		glow.draw.connect(_draw_glow.bind(glow, i))
		pole.add_child(glow)
		add_child(pole)
		_signals.append(pole)
	button.pulse = false


func _start() -> void:
	_wait_red()


func _wait_red() -> void:
	light = "red"
	_again = 0
	_left = randf_range(Data.SIGNAL_RED.x, Data.SIGNAL_RED.y)
	button.fill = Color("b9b4c6")
	button.pulse = false
	say(preload("res://assets/sprites/signal_red.svg"), "빨간불! 기다려요")


## 마우스와 키보드.
func _push() -> void:
	if is_new_tap(false):
		_press()


func _input(event: InputEvent) -> void:
	if is_on_button(event) and is_new_tap(true):
		_press()


func _press() -> void:
	if finished:
		return
	if driving:
		_tap()
		return
	if light != "green":
		early += 1
		Sound.play("wrong")
		button.shake()
		car.surprise()
		say(preload("res://assets/sprites/signal_red.svg"), "초록불까지 기다려요!")
		if _again < Data.SIGNAL_WAIT_LIMIT:      # 신호를 다시 기다린다
			_again += 1
			car.crouch(0.0)
			light = "red"
			_left = maxf(_left, Data.SIGNAL_WAIT_AGAIN)
		return
	_drive()


## 저절로 다음 신호등까지 달린다. 달리는 동안 톡톡 누르면 더 빨라진다
func _drive() -> void:
	driving = true
	bubble.dismiss()
	Sound.layer("launch")
	car.launch()
	sparks.spray("dust", car.position - Vector2(150, 10), 7, 30.0, Vector2(-260, 0))
	car.smile(0.9)
	Sound.car(car.kind(), "drive")
	_boost = 0.0
	if stop_index == 0:
		say(preload("res://assets/sprites/icon_tap.svg"), "많이 누르면 더 빨라요!")


func _tap() -> void:
	taps += 1
	_boost = minf(_boost + Data.SIGNAL_TAP, Data.SIGNAL_MOST - Data.SIGNAL_SPEED)
	Sound.play("push", lerpf(1.0, 1.7, _boost / (Data.SIGNAL_MOST - Data.SIGNAL_SPEED)))
	button.boing(0.07)
	car.hop(20.0)


func _is_last() -> bool:
	return stop_index == Data.SIGNAL_COUNT - 1


func _goal() -> float:
	return finish + 420.0 if _is_last() else (stop_index + 1) * Data.SIGNAL_GAP


## 멈출 자리 앞에서 저절로 줄이고, 자리에 딱 선다
static func _toward(at: float, goal: float, speed: float, top: float, delta: float) -> Vector2:
	speed = minf(move_toward(speed, top, Data.SIGNAL_UP * delta), sqrt(2.0 * Data.SIGNAL_BRAKE * maxf(0.0, goal - at)) + 20.0)
	return Vector2(minf(goal, at + speed * delta), speed)


func _run(delta: float) -> void:
	_boost = maxf(0.0, _boost - Data.SIGNAL_DRAG * delta)
	var step := _toward(place, _goal(), velocity, Data.SIGNAL_SPEED + _boost, delta)
	place = step.x
	velocity = step.y
	if _is_last() and place >= finish:
		_arrive(-1)
	if place < _goal():
		return
	_arrive(-1)
	driving = false
	velocity = 0.0
	Sound.car(car.kind(), "brake")
	if _is_last():
		_finish()
		return
	car.wobble(0.1)
	stop_index += 1
	_wait_red()


## 겨루는 버스도 초록불을 보고 제 빠르기로 달려 다음 신호등 앞에 선다. 내가 늦게 누르면 먼저 가서 기다린다
func _run_rival(delta: float) -> void:
	if finished and rival_at >= finish + 180.0:
		return
	if light == "green" and rival_stop == stop_index:
		_rival_wait -= delta
		if _rival_wait > 0.0 and not finished:
			return
		rival_stop += 1
		_rival_top = randf_range(Data.SIGNAL_RIVAL_SPEED.x, Data.SIGNAL_RIVAL_SPEED.y)
	var goal := finish + 180.0 if rival_stop == Data.SIGNAL_COUNT else rival_stop * Data.SIGNAL_GAP
	if rival_at < goal:
		var step := _toward(rival_at, goal, _rival_speed, _rival_top, delta)
		rival_at = step.x
		_rival_speed = step.y
		if rival_at >= minf(goal, finish):
			_arrive(0)
	else:
		_rival_speed = 0.0


## 구간마다 먼저 닿은 쪽에 별이 반짝인다. 늦어도 아무 일 없다
func _arrive(who: int) -> void:
	var leg := stop_index if who < 0 else rival_stop - 1
	if legs.size() > leg:
		return
	legs.append(who)
	var winner: Node2D = car if who < 0 else friends[0]
	sparks.spray("star", winner.position - Vector2(0, 150), 7, 40.0)
	Sound.play("twinkle")
	winner.smile(1.2)


func _finish() -> void:
	finished = true
	while rival_at < finish:
		await get_tree().process_frame
	party_words = "제일 먼저 들어왔어요!" if _won() else "끝까지 잘 달렸어요!"
	party()


## 신호등 세 번 가운데 두 번 넘게 먼저 닿았는지
func _won() -> bool:
	return legs.count(-1) * 2 > legs.size()


## 시상대: 많이 이긴 쪽이 가운데. 안내자도 함께 선다
func _team() -> Array[Node2D]:
	var team: Array[Node2D] = [car, friends[0]]
	if not _won():
		team.reverse()
	prizes.assign([3, 2])
	team.append(guide)
	return team


func _process(delta: float) -> void:
	_time += delta
	if driving:
		_run(delta)
	if driving and _is_last() and place >= finish - Feel.SLOW_AHEAD:
		slow_motion()
	_run_rival(delta)
	if not driving and not finished and light != "green":
		_left -= delta
		if _left <= 0.0:
			if light == "red":
				light = "yellow"
				_left = Data.SIGNAL_YELLOW
				Sound.play("beep")
				car.crouch(1.0, 0.5)     # 곧 출발!
			else:
				light = "green"
				_rival_wait = randf_range(Data.SIGNAL_RIVAL_WAIT.x, Data.SIGNAL_RIVAL_WAIT.y)
				Sound.play("go")
				button.fill = Color("5cc94a")
				button.pulse = true
				say(preload("res://assets/sprites/signal_green.svg"), "초록불! 출발!")
	if podium == null:                   # 시상대에 오르면 트랙을 따라가지 않는다
		friends[0].moving = _rival_speed > 30.0
		friends[0].position.x = screen_x(rival_at) - 50.0
		friends[0].visible = absf(friends[0].position.x - 960.0) < 1700.0
	for i in _signals.size():
		_signals[i].position = Vector2(screen_x(i * Data.SIGNAL_GAP + SIGNAL_AHEAD), 634)
		_signals[i].get_child(1).queue_redraw()
	scroll()


func _draw_glow(on: Node2D, index: int) -> void:
	# 지나온 신호등은 초록, 아직 먼 신호등은 빨강
	var lit := light if index == stop_index else ("green" if index < stop_index else "red")
	draw_lamp(on, lit, _time)


## 켜진 등 하나. 신호등 그림의 땅 자리가 원점
static func draw_lamp(on: CanvasItem, lit: String, time: float) -> void:
	var at := Vector2(0, -LAMPS[lit] + 6.0)
	var beat := 1.0 + sin(time * 6.0) * 0.06
	for ring in 4:
		on.draw_circle(at, (100.0 - ring * 12.0) * beat, Color(GLOW[lit], 0.13), true, -1.0, true)
	on.draw_circle(at, 55.0, GLOW[lit], true, -1.0, true)
	on.draw_circle(at + Vector2(-16, -18), 13.0, Color(1, 1, 1, 0.6), true, -1.0, true)
