extends "res://scripts/race_track.gd"
## 신호등 출발: 빨간불에는 멈춰 기다리고, 초록불에 큰 버튼을 누르면 다음 신호등까지 달린다.
## 빨간불에 눌러도 벌칙 없이 신호를 다시 기다린다. 초록불은 누를 때까지 켜져 있다.

const SIGNAL := preload("res://assets/sprites/signal.webp")
const SIGNAL_AHEAD := 300.0              # 멈춘 자동차 앞 신호등까지 거리
const LAMPS := {"red": 540.0, "yellow": 418.0, "green": 297.0}       # 땅에서 등까지 높이(그림 px)
const GLOW := {"red": Color("ff4a3d"), "yellow": Color("ffcf3d"), "green": Color("4fe05a")}
const SIGNAL_SCALE := 0.78

var light := "red"                       # 지금 앞에 있는 신호등
var stop_index := 0                      # 몇 번째 신호등 앞인지
var driving := false
var early := 0                           # 빨간불에 누른 횟수(테스트가 본다)

var _left := 0.0
var _again := 0
var _signals: Array[Node2D] = []
var _time := 0.0
var _before := 0.0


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


func _push() -> void:
	if driving or finished:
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


func _drive() -> void:
	driving = true
	button.pulse = false
	bubble.dismiss()
	Sound.layer("launch")
	car.launch()
	sparks.spray("dust", car.position - Vector2(150, 10), 7, 30.0, Vector2(-260, 0))
	car.smile(0.9)
	Sound.car(car.kind(), "drive")
	var last := stop_index == Data.SIGNAL_COUNT - 1
	var goal := finish + 420.0 if last else (stop_index + 1) * Data.SIGNAL_GAP
	var tween := create_tween()
	var time := (goal - place) / 760.0
	tween.tween_property(self, "place", goal, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	friends[0].moving = true
	await tween.finished
	friends[0].moving = false
	driving = false
	Sound.car(car.kind(), "brake")
	if last:
		finished = true
		party()
		return
	car.wobble(0.1)
	stop_index += 1
	_wait_red()


func _process(delta: float) -> void:
	_time += delta
	if driving and stop_index == Data.SIGNAL_COUNT - 1 and place >= finish - Feel.SLOW_AHEAD:
		slow_motion()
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
				Sound.play("go")
				button.fill = Color("5cc94a")
				button.pulse = true
				say(preload("res://assets/sprites/signal_green.svg"), "초록불! 출발!")
	velocity = maxf(0.0, place - _before) / maxf(delta, 0.001) if driving else 0.0      # 잔상과 흐림이 진짜 빠르기를 따른다
	_before = place
	if podium == null:                   # 시상대에 오르면 트랙을 따라가지 않는다
		friends[0].position.x = screen_x(place) - 50.0 + (sin(_time * 1.3) * 40.0 if driving else 0.0)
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
