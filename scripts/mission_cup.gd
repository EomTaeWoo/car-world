extends "res://scripts/race_run.gd"
## 씽씽 레이싱(겨루기): 큰 버튼을 톡톡 누를수록 빨라지고, 쉬면 서서히 느려진다. 친구들은 저마다의 빠르기로 달려서 진짜로 앞서거니 뒤서거니 한다.
## 열심히 누르면 이기고 쉬면 뒤처진다. 져도 벌칙은 없다: 보상은 같고, 등수는 숫자 대신 트로피 개수(셋, 둘, 하나)로만 보인다.

const TAP_HINT := preload("res://assets/sprites/icon_tap.svg")
const CUPS := preload("res://assets/sprites/race_cups.svg")      # 빈 칸, 찬 칸, 트로피
const ABREAST: Array[float] = [70.0, 0.0, -80.0]      # 나란히 달려도 서로 가리지 않게 줄마다 비스듬히 선다
const GAUGE_AT := Vector2(1508, 610)     # 속도 칸의 왼쪽 아래
const GAUGE_COLORS: Array[Color] = [Color("7ed957"), Color("a6e04a"), Color("d6e03c"), Color("ffd93d"), Color("ffbf38"), Color("ff9f45"), Color("ff7a3d"), Color("f04a3c")]

var taps := 0                            # 출발한 뒤 누른 횟수
var order: Array[int] = []               # 결승선에 닿은 차례. 나는 -1, 친구는 번호
var rank := 1                            # 지금 몇째인지
var ranks_seen := {}                     # 달리는 동안의 등수들(테스트가 본다)
var luck: Array[float] = []              # 이번 판에 친구마다 정해진 운

var _passed := -9.0
var _lit := -1
var _gauge := Node2D.new()
var _gathering := false


func _build() -> void:
	super()
	finish = Races.CUP_LENGTH
	button.fill = Color("ff8a3d")
	for f in Races.RIVALS:
		add_friend(f.who, f.lane)
		_friend_at.append(0.0)
		_friend_speed.append(0.0)
		luck.append(randf_range(1.0 - Races.LUCK, 1.0 + Races.LUCK))
	_gauge.z_index = 7
	_gauge.draw.connect(_draw_gauge)
	add_child(_gauge)


func _start() -> void:
	count_down(TAP_HINT, "톡톡톡 빨리 눌러요!")


func _go() -> void:
	button.pulse = true


func bend(at: float) -> float:
	return Races.bend(at) if at < Races.CUP_STRAIGHT else 0.0


# ---------------------------------------------------------------- 톡톡 누르기

## 마우스와 키보드.
func _push() -> void:
	if is_new_tap(false):
		_tap()


## 두 손가락으로 번갈아 눌러도 모두 센다
func _input(event: InputEvent) -> void:
	if is_on_button(event) and is_new_tap(true):
		_tap()


func _tap() -> void:
	if finished:
		return
	var strong := velocity / Races.GAUGE_FULL
	Sound.play("push", lerpf(0.85, 1.7, minf(1.0, strong)))      # 빠를수록 높은 소리
	button.boing(0.07)
	if not started:                      # 출발 전에는 들썩일 뿐이다
		car.wobble(0.05)
		return
	taps += 1
	_idle = 0.0
	button.pulse = false
	bubble.dismiss()
	velocity += Races.TAP * maxf(0.0, 1.0 - velocity / Races.TAP_MOST)
	car.hop(lerpf(14.0, 30.0, minf(1.0, strong)))
	sparks.spray("dust", car.position - Vector2(150, 10), 1, 20.0, Vector2(-200, 0))


# ---------------------------------------------------------------- 달리기

func _process(delta: float) -> void:
	_time += delta
	if started:
		_drive(delta)
		_run_rivals(delta)
		_watch_rank()
	if podium == null:
		_steer(delta)
		for i in friends.size():
			friends[i].moving = _friend_speed[i] > 30.0
			friends[i].position = Vector2(screen_x(_friend_at[i]) + ABREAST[Races.RIVALS[i].lane], LANES[Races.RIVALS[i].lane] + bend(_friend_at[i]))
			friends[i].rotation = slope(_friend_at[i])
			friends[i].visible = absf(friends[i].position.x - 960.0) < 1700.0
	scroll()
	show_signs()
	var lit := 0 if finished else ceili(clampf(velocity / Races.GAUGE_FULL, 0.0, 1.0) * Races.GAUGE - 0.05)
	if lit != _lit:
		if lit == Races.GAUGE and _lit >= 0:      # 다 찼다!
			Sound.play("twinkle")
			sparks.spray("star", GAUGE_AT + Vector2(340, -120), 5, 30.0)
			car.smile(1.2)
		_lit = lit
		_gauge.queue_redraw()


func _drive(delta: float) -> void:
	if finished:
		velocity = maxf(0.0, velocity - 700.0 * delta)
	else:
		velocity *= exp(-Races.DRAG * delta)
		if velocity < 25.0:
			velocity = 0.0
		if velocity < 150.0:
			_idle += delta
		if _idle > Races.REMIND:
			_idle = -4.0
			button.pulse = true
			bubble.show_picture(say_at, TAP_HINT, "더 빨리, 톡톡톡!", say_lean)
	place += velocity * delta
	if not finished:
		watch_line()


## 친구들은 내 빠르기에 맞춰 주지 않는다. 결승선을 지나면 조금 가서 멈춰 응원한다
func _run_rivals(delta: float) -> void:
	for i in friends.size():
		var f := Races.RIVALS[i]
		var rest: float = finish + Races.REST_AT[f.lane / 2]
		var goal: float = f.pace * luck[i] * (1.0 + Races.WAVE * sin(_time * f.turn + f.from))
		if _gathering:                   # 내가 들어온 뒤에는 남은 친구가 막판 힘을 낸다
			goal = Races.LAST_SPURT
		goal = minf(goal, sqrt(maxf(0.0, 2.0 * 900.0 * (rest - _friend_at[i]))))      # 멈출 자리 앞에서 줄인다
		_friend_speed[i] = goal if goal < _friend_speed[i] else move_toward(_friend_speed[i], goal, Races.RIVAL_UP * (4.0 if _gathering else 1.0) * delta)
		_friend_at[i] += _friend_speed[i] * delta
		if _friend_at[i] >= finish and i not in order:
			order.append(i)
			if absf(screen_x(finish) - 960.0) < 1200.0:
				Sound.play("twinkle")
				sparks.spray("star", friends[i].position - Vector2(0, 120), 6, 40.0)
			friends[i].cheer()


## 앞지르면 칭찬하고, 뒤처지면 아무 말도 하지 않는다. 트로피 칸만 바뀐다
func _watch_rank() -> void:
	if finished:
		return
	var now := 1
	for at in _friend_at:
		if at > place:
			now += 1
	if place > 400.0:
		ranks_seen[now] = ranks_seen.get(now, 0) + 1
	if now < rank and place > 400.0 and velocity > 0.0:
		car.smile(1.4)
		sparks.spray("star", _slot(Races.cups(now) - 1), 5, 24.0)
		if _time - _passed > Races.PASS_QUIET:
			_passed = _time
			Sound.speak("우와, 앞질렀다!")
		else:
			Sound.play("twinkle")
	rank = now


func _cross() -> void:
	order.append(-1)
	rank = order.size()
	_gathering = true
	for i in friends.size():             # 멀리 뒤에 있던 친구도 곧 들어온다
		if i not in order:
			_friend_at[i] = maxf(_friend_at[i], finish - Races.CATCH - i * 220.0)
	await wait(1.5)
	while order.size() <= friends.size():
		await get_tree().process_frame
	await wait(0.3)
	create_tween().tween_property(car, "rotation", 0.0, 0.2)
	party_words = "제일 먼저 들어왔어요!" if rank == 1 else "끝까지 잘 달렸어요!"
	party()


## 시상대: 들어온 차례대로 서고, 모두 트로피를 받는다
func _team() -> Array[Node2D]:
	var team: Array[Node2D] = []
	for who in order:
		prizes.append(Races.cups(team.size() + 1))
		team.append(car if who < 0 else friends[who])
	return team


# ---------------------------------------------------------------- 표시

func _needs_hand() -> bool:
	return not started or not finished and velocity < 150.0


func _meter_now() -> Variant:
	return [int(place / finish * BAR.size.x / 4.0), int(_friend_at[0] / finish * BAR.size.x / 4.0), int(_friend_at[1] / finish * BAR.size.x / 4.0), rank]


func _draw_frame() -> void:
	_part(_frame, Rect2(0, 130, 800, 66), Rect2(690, 166, 800, 66))
	_frame.draw_texture_rect(_gate.texture, Rect2(BAR.end + Vector2(-60, -84), Vector2(120, 107)), false)


## 막대 위에서 색 점 셋이 겨룬다. 위의 트로피 칸은 앞설수록 많이 찬다
func _draw_meter() -> void:
	var dots := []
	for i in friends.size():
		dots.append([_friend_at[i], Color(Races.RIVALS[i].color), 23.0])
	dots.append([place, Cars.paint(GameState.car_color), 34.0])
	draw_bar(dots)
	for i in 3:
		_meter.draw_texture_rect_region(CUPS, Rect2(_slot(i) - Vector2(52, 52), Vector2(104, 104)), Rect2(150.0 if i < Races.cups(rank) else 0.0, 0, 150, 150))


## 속도 칸: 누를수록 초록에서 빨강까지 차오른다
func _draw_gauge() -> void:
	if finished:
		return
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(12)
	box.border_color = Color.WHITE
	box.set_border_width_all(5)
	for i in Races.GAUGE:
		box.bg_color = GAUGE_COLORS[i] if i < _lit else Color("d9d3e2")
		var tall := 40.0 + i * 15.0
		_gauge.draw_style_box(box, Rect2(GAUGE_AT + Vector2(i * 46.0, -tall), Vector2(42, tall)))


## 버튼을 톡톡톡 두드리는 손
func _draw_hand() -> void:
	var t := fposmod(_time, 0.42) / 0.42
	var press := sin(t * PI)
	var at := button.position + button.size / 2.0
	_paper.draw_arc(at, 60.0 + t * 120.0, 0.0, TAU, 40, Color(1, 1, 1, 0.8 * (1.0 - t)), 14.0, true)
	_paper.draw_texture_rect(HAND, Rect2(at + Vector2(-70, -50) + Vector2(36, 56) * (1.0 - press), Vector2.ONE * lerpf(230.0, 205.0, press)), false)
