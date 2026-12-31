extends "res://scripts/mission_steps.gd"
## 기름 넣기(주유소): 시동 끄기 → 뚜껑 열기 → 노즐 꽂기 → 꾹 눌러 주유(가득 차면 딸깍) → 노즐 빼기
## → 뚜껑 닫기 → 주유선 걸기 → 인사하고 출발. 톡톡 눌러도 조금씩 차고, 일찍 떼도 줄지 않는다.

const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const DROP := preload("res://assets/sprites/step_drop.svg")
const NOZZLE := preload("res://assets/sprites/nozzle.webp")
const PUMP := Vector2(330, 925)
const PUMP_UNIT := 200.0                 # 주유기 그림의 1단위(px)
const STOP := Vector2(945, 850)
const CAR_SCALE := 1.15
const TIP := Vector2(147, -22)           # 노즐 그림 가운데에서 끝까지와, 주유선이 이어지는 손잡이 끝까지(그림 px)
const TAIL := Vector2(-90, 60)
const NOZZLE_SCALE := 0.8

var level := 0.0                         # 기름의 양(0~1)
var opened := 0.0                        # 뚜껑이 열린 정도(0~1)
var engine := true                       # 시동이 걸려 있다

var _car := Car.new(true)
var _nozzle := Sprite2D.new()
var _paper := Node2D.new()               # 주유선
var _screen := Node2D.new()              # 주유기의 숫자판
var _cap: Node2D
var _holding := false
var _pour := 0.0
var _puff := 0.0
var _flash := 0.0


func _backdrop() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/gas.webp")
	room.position = World.SIZE / 2.0
	add_child(room)


func _build() -> void:
	say_at = Vector2(1655, 740)
	say_lean = 10.0
	_car.position = Vector2(-600, STOP.y)
	_car.scale = Vector2(CAR_SCALE, CAR_SCALE)
	add_child(_car)
	var pump := Sprite2D.new()
	pump.texture = preload("res://assets/sprites/pump.webp")
	pump.offset = Vector2(0, -242)
	pump.position = PUMP
	add_child(pump)
	_screen.transform = Transform2D(iso(Vector3(1, 0, 0)) * 2.0, iso(Vector3(0, 0, -1)) * 2.0, _pump(Vector3(0, -0.46, 1.95)))      # 한 단위가 100
	_screen.draw.connect(_draw_screen)
	add_child(_screen)
	_paper.draw.connect(_draw_hose)
	add_child(_paper)
	_nozzle.texture = NOZZLE
	_nozzle.scale = Vector2.ONE * NOZZLE_SCALE
	add_child(_nozzle)
	_hang(1.0)
	steps = [
		{"id": "key", "icon": preload("res://assets/sprites/step_key.svg"), "words": "먼저 시동을 꺼요!", "at": func() -> Vector2: return _car.where(Vector3(-0.98, -0.3, 0.9)), "do": _key_off},
		{"id": "open", "icon": preload("res://assets/sprites/step_cap.svg"), "words": "주유구 뚜껑을 열어요!", "at": _hole, "do": _open},
		{"id": "nozzle", "icon": NOZZLE, "words": "노즐을 꽂아요!", "at": func() -> Vector2: return _nozzle.position, "do": _plug},
		{"id": "fill", "icon": DROP, "words": "꾹~ 눌러 주세요!", "at": func() -> Vector2: return _pump(Vector3(0, -0.46, 1.6)), "do": _fill},
		{"id": "out", "icon": NOZZLE, "words": "가득 찼어요! 노즐을 빼요!", "at": func() -> Vector2: return _hole() + Vector2(-70, -10), "do": _unplug},
		{"id": "close", "icon": preload("res://assets/sprites/step_cap.svg"), "words": "뚜껑을 꼭 닫아요!", "at": _hole, "do": _close},
		{"id": "hang", "icon": preload("res://assets/sprites/step_hose.svg"), "words": "주유선을 제자리에 걸어요!", "at": func() -> Vector2: return _nozzle.position, "do": _put_back},
		{"id": "bye", "icon": preload("res://assets/sprites/step_wave.svg"), "words": "인사하고 출발해요!", "at": func() -> Vector2: return _car.where(Vector3(0, -0.8, 1.0)), "do": _bye},
	]


func _start() -> void:
	_car.drive_to(STOP.x, 1.1)
	await wait(1.2)
	_cap = _car.panel(_cap_at() - Vector3(0.02, 0, 0))
	_cap.draw.connect(_draw_cap)
	next()


func _cap_at() -> Vector3:
	var at: Array = Face.SHAPES.data[_car.kind()].fuel
	return Vector3(-at[0], at[1], at[2])


## 주유구의 화면 자리
func _hole() -> Vector2:
	return _car.where(_cap_at())


func _pump(at: Vector3) -> Vector2:
	return PUMP + iso(at) * PUMP_UNIT


func _key_off() -> bool:
	Sound.layer("key_off")
	engine = false
	_car.wobble(0.08)
	_car.smile(0.8)
	sparks.spray("shine", spot(), 4, 50.0)
	await wait(0.7)
	return true


func _open() -> bool:
	Sound.layer("cap")
	_car.wobble(0.05)
	await create_tween().tween_property(self, "opened", 1.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).finished
	return true


## 노즐이 있을 자리와 기울기로 옮긴다
func _move(to: Vector2, angle: float, seconds: float, high := 90.0) -> void:
	var from := _nozzle.position
	var turn := _nozzle.rotation
	await create_tween().tween_method(func(t: float) -> void:
		_nozzle.position = from.lerp(to, t) - Vector2(0, sin(t * PI) * high)
		_nozzle.rotation = lerpf(turn, angle, t)
	, 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).finished


## 끝이 주유구에 닿는 노즐 자리. out은 뺀 거리(px)
func _plugged(out := 0.0) -> Vector2:
	return _hole() - (TIP * NOZZLE_SCALE - Vector2(26.0 - out, 0)).rotated(0.3)


func _plug() -> bool:
	Sound.play("tap")
	await _move(_plugged(70.0), 0.3, 0.7)
	await _move(_plugged(), 0.3, 0.16, 0.0)
	Sound.layer("click")
	_car.wobble(0.07)
	sparks.spray("shine", _hole(), 4, 50.0)
	await wait(0.25)
	return true


func _fill() -> bool:
	_holding = true
	_pour = 0.0
	level = minf(1.0, level + Data.FUEL_TAP)
	return false


func release() -> void:
	if _holding:
		_holding = false
		if level < 1.0 and _clock - _said > Data.STEP_QUIET:
			_said = _clock
			say(DROP, "조금만 더!")


func _process(delta: float) -> void:
	super(delta)
	_flash = maxf(0.0, _flash - delta)
	if engine and _car.speed == 0.0:     # 시동이 걸려 있는 동안 부르르 떨며 뒤에서 연기가 나온다
		_car.sway = 0.35
		_puff -= delta
		if _puff <= 0.0:
			_puff = 0.3
			sparks.spray("dust", _car.where(Vector3(-0.4, 1.5, 0.35)), 1, 8.0, Vector2(-50, -20))
	if _holding:
		level = minf(1.0, level + delta / Data.FUEL_TIME)
		_pour -= delta
		if _pour <= 0.0:
			_pour = 0.17
			Sound.play("pour", lerpf(0.85, 1.35, level))      # 찰수록 소리가 높아진다
			sparks.spray("soap", _hole(), 1, 18.0)
	if level >= 1.0 and step == 3 and not busy:      # 한 프레임 안에 톡 떼어도 여기서 알아챈다
		_full()
	if not engine:                       # 배가 불러 오며 기분 좋게 꿀렁인다
		_car.form = level * 0.04 + (sin(_clock * 16.0) * 0.02 if _holding else 0.0) if step == 3 else _car.form
		if _holding:
			_car.sway = 0.5
	if _cap:
		_cap.queue_redraw()
	_paper.queue_redraw()
	_screen.queue_redraw()


## 가득 찼다: 딸깍하고 저절로 멈춘다
func _full() -> void:
	busy = true
	_holding = false
	_flash = 1.6
	Sound.layer("click")
	Sound.layer("full")
	_car.launch()
	_car.cheer()
	sparks.spray("star", _car.position + Vector2(0, -260), 9, 90.0)
	sparks.spray("shine", _pump(Vector3(0, -0.46, 1.95)), 7, 80.0)
	await wait(1.0)
	next()


func _unplug() -> bool:
	Sound.layer("click")
	await _move(_plugged(80.0), 0.3, 0.2, 0.0)
	await _move((_hole() + PUMP) / 2.0 + Vector2(30, -150), 0.0, 0.5, 30.0)
	return true


func _close() -> bool:
	await create_tween().tween_property(self, "opened", 0.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).finished
	Sound.layer("cap")
	_car.wobble(0.08)
	sparks.spray("shine", _hole(), 5, 60.0)
	await wait(0.35)
	return true


func _hang(t: float) -> void:
	_nozzle.position = _pump(Vector3(-0.84, -0.12, 1.42)) + Vector2(-14, -12)
	_nozzle.rotation = 1.2 * t


func _put_back() -> bool:
	Sound.play("tap")
	await _move(_pump(Vector3(-0.84, -0.12, 1.42)) + Vector2(-14, -12), 1.2, 0.7)
	Sound.layer("click")
	sparks.spray("shine", _nozzle.position, 6, 70.0)
	await wait(0.4)
	return true


func _bye() -> bool:
	bubble.dismiss()
	_car.cheer()
	guide.cheer()
	Sound.play("yum")
	Burst.fire(self, _car.position + Vector2(0, -300), 24, 700.0)
	await wait(0.9)
	Sound.car(_car.kind(), "start")
	engine = true
	_cap.hide()
	_car.launch()
	_car.drive_to(STOP.x + 1500.0, 1.3, STOP.y + 750.0)
	await wait(0.8)
	return true


## 주유구: 열리면 둥근 문이 뒤로 젖혀지고 안에 주유구가 보인다(한 단위가 모델의 100분의 1)
func _draw_cap() -> void:
	var skin: Color = _car.face.sent("paint")
	_cap.draw_circle(Vector2.ZERO, 20.0, skin.darkened(0.35), true, -1.0, true)
	if opened > 0.05:
		_cap.draw_circle(Vector2.ZERO, 17.5, Color("4a4458"), true, -1.0, true)
		_cap.draw_circle(Vector2.ZERO, 12.5, Color("ffc93d"), true, -1.0, true)
		_cap.draw_circle(Vector2.ZERO, 8.5, Color("1d1a24"), true, -1.0, true)
	var swing := cos(opened * 2.3)       # 경첩은 뒤쪽(왼쪽)
	_cap.draw_set_transform(Vector2(-18, 0), 0.0, Vector2(swing, 1.0))
	_cap.draw_circle(Vector2(18, 0), 18.0, skin.lightened(0.15) if swing > 0.0 else skin.darkened(0.2), true, -1.0, true)
	if swing > 0.0:
		_cap.draw_texture_rect(DROP, Rect2(6, -13, 24, 24), false)
	_cap.draw_set_transform(Vector2.ZERO)


func _draw_hose() -> void:
	var from := _pump(Vector3(-0.62, -0.2, 0.72))
	var to := _nozzle.position + (TAIL * NOZZLE_SCALE).rotated(_nozzle.rotation)
	var hose := Curve2D.new()
	var slack := 60.0 + from.distance_to(to) * 0.35
	hose.add_point(from, Vector2.ZERO, Vector2(-70, slack))
	hose.add_point(to, Vector2(-40.0, slack * 0.8), Vector2.ZERO)
	var line := hose.get_baked_points()
	if line.size() < 2:
		return
	_paper.draw_polyline(line, Color("24222c"), 23.0, true)
	_paper.draw_polyline(line, Color("4b4857"), 15.0, true)
	if _holding:                         # 기름 방울이 주유선을 따라간다
		for i in 5:
			_paper.draw_circle(hose.sample_baked(hose.get_baked_length() * fmod(_clock * 1.4 + i / 5.0, 1.0)), 9.0, Color("ffb347"), true, -1.0, true)


## 숫자판: 넣은 만큼 숫자가 올라가고 아래 막대가 찬다. 가득 차면 깜박인다
func _draw_screen() -> void:
	var lit := Color("7dffb0") if level >= 1.0 else Color("ffd36b")
	if _flash > 0.0 and fmod(_flash, 0.3) > 0.18:
		lit = Color.WHITE
	_screen.draw_string(FONT, Vector2(-41, 12), str(int(level * Data.FUEL_LITERS)), HORIZONTAL_ALIGNMENT_CENTER, 82, 50, lit)
	_screen.draw_rect(Rect2(-36, 17, 72, 9), Color(1, 1, 1, 0.18))
	_screen.draw_rect(Rect2(-36, 17, 72 * level, 9), lit)
