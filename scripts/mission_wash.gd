extends "res://scripts/mission_steps.gd"
## 세차하기(세차장): 세차기로 들어가기 → 거품 뿌리기 → 도는 솔로 문지르기 → 물로 헹구기 → 바람으로 말리기
## → 반짝이며 나오기. 문지르기 어려우면 톡톡 눌러도 되고, 키보드는 Space로 하나씩 닦는다.

const BRUSH := preload("res://assets/sprites/brush.webp")
const MUD := preload("res://assets/sprites/dirt.svg")
const STOP := Vector2(830, 840)
const CAR_SCALE := 1.15
const ARCH_SCALE := CAR_SCALE * 640.0 / 3.7 / 187.5
const UNIT := CAR_SCALE * 640.0 / 3.7
const RUB_AREA := Rect2(0, 170, 1920, 910)     # HUD 아래 전체. 자동차 밖에서 시작해 끌고 와도 된다
const REST := 1.75                       # 세차기가 쉬는 자리(자동차 가운데에서 뒤로)
## 때 자리(모델 좌표: x 오른쪽, y 뒤, z 위)
const DIRT: Array[Vector3] = [Vector3(-0.1, 0.4, 1.86), Vector3(-0.75, 0.75, 1.5), Vector3(-0.97, 0.7, 0.85), Vector3(-0.98, 0.0, 0.75),
	Vector3(-0.85, -0.75, 0.9), Vector3(0.1, -1.05, 1.1), Vector3(0.65, -1.3, 0.8), Vector3(-0.4, -1.4, 0.55)]

var dirt: Array[float] = []              # 남은 때(1 → 0)
var foam: Array[Dictionary] = []
var blowing := ""                        # 세차기가 뿜는 것: foam, water, wind
var arch := REST                         # 세차기 자리(자동차 가운데에서 뒤로, 모델 단위)

var _car := Car.new(true)
var _back := Sprite2D.new()
var _front := Sprite2D.new()
var _paper := Node2D.new()
var _brush := Sprite2D.new()
var _spots: Array[Vector2] = []
var _rubbing := false
var _last := Vector2.ZERO
var _moved := 0.0
var _fade := 1.0                         # 남은 거품의 진하기
var _wet := 0.0
var _spin := 0.0


func _backdrop() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/carwash.webp")
	room.position = World.SIZE / 2.0
	add_child(room)


func _build() -> void:
	say_at = Vector2(1655, 740)
	say_lean = 10.0
	for i in DIRT.size():
		dirt.append(1.0)
	for part: Array in [[_back, preload("res://assets/sprites/arch_back.webp"), Rect2(147, 20, 624, 636)], [_front, preload("res://assets/sprites/arch_front.webp"), Rect2(129, 294, 218, 574)]]:
		part[0].texture = part[1]
		part[0].region_enabled = true    # 빈 둘레는 그리지 않는다
		part[0].region_rect = part[2]
		part[0].offset = part[2].get_center() - part[1].get_size() / 2.0 + Vector2(0, -1.6 * cos(PI / 6.0) * 187.5)
		part[0].scale = Vector2.ONE * ARCH_SCALE
	add_child(_back)
	_car.scale = Vector2(CAR_SCALE, CAR_SCALE)
	_car.position = Vector2(-560, 1150)
	add_child(_car)
	_paper.draw.connect(_draw_paper)
	add_child(_paper)
	add_child(_front)
	_brush.texture = BRUSH
	_brush.scale = Vector2(0.62, 0.62)
	_brush.position = Vector2(1310, 560)
	_brush.z_index = 6
	_brush.hide()
	add_child(_brush)
	var middle := func() -> Vector2: return STOP + Vector2(0, -190)
	steps = [
		{"id": "enter", "icon": preload("res://assets/sprites/arch_back.webp"), "words": "세차장으로 들어가요!", "at": func() -> Vector2: return _car.position + Vector2(20, -170), "do": _enter},
		{"id": "foam", "icon": preload("res://assets/sprites/step_foam.svg"), "words": "거품을 뿌려요!", "at": middle, "do": _soap},
		{"id": "brush", "icon": BRUSH, "words": "쓱싹쓱싹 문질러요!", "at": _dirtiest, "do": func() -> bool: return false},
		{"id": "rinse", "icon": preload("res://assets/sprites/step_water.svg"), "words": "물로 깨끗이 씻어요!", "at": middle, "do": _rinse},
		{"id": "dry", "icon": preload("res://assets/sprites/step_wind.svg"), "words": "바람으로 말려요!", "at": middle, "do": _dry},
		{"id": "shine", "icon": preload("res://assets/sprites/step_shine.svg"), "words": "반짝반짝! 이제 나가요!", "at": middle, "do": _leave},
	]


## 세차기 앞에서 기다리는 자리
func _waiting() -> Vector2:
	return STOP + iso(Vector3(0, 3.0, 0)) * UNIT + Vector2(-20, 130)


func _start() -> void:
	arch = -1.1
	_car.drive_to(_waiting().x, 1.1, _waiting().y)
	await wait(1.25)
	next()


func _enter() -> bool:
	_car.drive_to(STOP.x, 1.2, STOP.y)
	create_tween().tween_property(self, "arch", REST, 1.2).set_trans(Tween.TRANS_SINE)
	await wait(1.35)
	_spots.clear()
	for at in DIRT:
		_spots.append(_car.where(at) - STOP)
	return true


## 세차기가 자동차를 한 번 훑고 돌아온다
func _pass(what: String, sound: String) -> void:
	blowing = what
	_car.smile(Data.WASH_PASS)
	Sound.layer(sound)
	var tween := create_tween()
	tween.tween_property(self, "arch", -1.5, Data.WASH_PASS / 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: Sound.layer(sound))
	tween.tween_property(self, "arch", REST, Data.WASH_PASS / 2.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	blowing = ""


func _soap() -> bool:
	await _pass("foam", "spray")
	_brush.show()
	return true


func _rinse() -> bool:
	_wet = 1.0
	var clear := create_tween()
	clear.tween_property(self, "_fade", 0.0, Data.WASH_PASS * 0.8).set_delay(Data.WASH_PASS * 0.2)
	await _pass("water", "rinse")
	foam.clear()
	Sound.layer("clean")
	return true


func _dry() -> bool:
	create_tween().tween_property(self, "_wet", 0.0, Data.WASH_PASS)
	await _pass("wind", "wind")
	Sound.layer("clean")
	sparks.spray("shine", STOP + Vector2(0, -190), 8, 200.0)
	return true


func _leave() -> bool:
	bubble.dismiss()
	Sound.layer("clean")
	_car.drive_to(STOP.x + 230.0, 0.8, STOP.y + 115.0)
	await wait(0.9)
	sparks.spray("shine", _car.position + Vector2(0, -190), 14, 230.0)
	_car.launch()
	_car.cheer()
	Burst.fire(self, _car.position + Vector2(0, -400), 24, 700.0)
	await wait(0.9)
	return true


## 가장 먼저 닦을 때 자리
func _dirtiest() -> Vector2:
	for i in dirt.size():
		if dirt[i] > 0.0 and not _spots.is_empty():
			return STOP + _spots[i]
	return STOP


func _scrubbing() -> bool:
	return now().get("id", "") == "brush" and not busy


func _unhandled_input(event: InputEvent) -> void:
	if not _scrubbing():
		super(event)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var at := _here(event.position)
		_rubbing = event.pressed and RUB_AREA.has_point(at)
		if _rubbing:
			pointing = false
			_last = at
			_brush.position = at
			_scrub(at, Data.WASH_TAP)
	elif event is InputEventMouseMotion and _rubbing:
		var at := _here(event.position)
		# 빠르게 그어도 지나간 자리를 빠뜨리지 않게 잘게 나눈다
		var length := at.distance_to(_last)
		var pieces := maxi(1, ceili(length / 40.0))
		for i in pieces:
			_scrub(_last.lerp(at, (i + 1.0) / pieces), length / pieces / Data.WASH_RUB)
		_last = at
		_brush.position = at
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_brush.position = _dirtiest()
		_scrub(_dirtiest(), 1.0)


func _scrub(at: Vector2, amount: float) -> void:
	if not _scrubbing():
		return
	_still = 0.0
	var touched := false
	for i in dirt.size():
		if at.distance_to(STOP + _spots[i]) < Data.WASH_REACH:
			touched = true
			if dirt[i] > 0.0:
				dirt[i] = maxf(0.0, dirt[i] - amount)
				if dirt[i] == 0.0:       # 닦인 자리가 반짝 빛난다
					Sound.layer("clean")
					sparks.spray("shine", STOP + _spots[i], 4, 46.0)
					_car.wobble(0.05)
	_moved += amount
	if touched and _moved > 0.12:
		_moved = 0.0
		Sound.play("bubble", randf_range(0.85, 1.25))
		_car.sway = 1.0                  # 간질간질 기분 좋게 흔들린다
		_car.smile(0.5)
		sparks.spray("drop", at, 2, 40.0)
		sparks.spray("soap", at, 1, 50.0)
		_lather(at, 3)
	if dirt.max() == 0.0:
		busy = true
		_rubbing = false
		_brush.hide()
		next()


func _lather(at: Vector2, count: int) -> void:
	for i in count:
		if foam.size() < 120:
			foam.append({"at": at + Vector2(randf_range(-60, 60), randf_range(-45, 45)), "r": randf_range(14, 36), "born": _clock})


func _process(delta: float) -> void:
	super(delta)
	var at := STOP + iso(Vector3(0, arch, 0)) * UNIT
	_back.position = at
	_front.position = at
	if blowing == "foam" and not _spots.is_empty() and randf() < delta * 30.0:
		_lather(_car.where(Vector3(randf_range(-0.95, 0.6), clampf(arch, -1.3, 1.3), randf_range(0.7, 1.6))), 1)
	_spin += delta * (9.0 if _rubbing else 2.0)
	_brush.rotation = _spin
	_paper.queue_redraw()


func _draw_paper() -> void:
	for i in dirt.size():
		if dirt[i] <= 0.0:
			continue
		var at := _car.where(DIRT[i]) if step <= 0 or _spots.is_empty() else STOP + _spots[i]
		_paper.draw_set_transform(at, i, Vector2.ONE * (0.55 + dirt[i] * 0.45))
		_paper.draw_texture_rect(MUD, Rect2(-64, -64, 128, 128), false, Color(1, 1, 1, 0.85 * dirt[i] + 0.15))
	_paper.draw_set_transform(Vector2.ZERO)
	var down := (1.0 - _fade) * 200.0
	for look: Array in [[6, Color(0.93, 0.98, 1.0, 0.85 * _fade)], [3, Color(1, 1, 1, _fade)]]:      # 하얀 거품, 그 위에 무지갯빛 테두리
		for f in foam:
			var r: float = f.r * minf(1.0, (_clock - f.born) * 6.0) * 1.2
			_paper.draw_texture_rect_region(Sparks.SHEET, Rect2(f.at + Vector2(-r, down - r), Vector2(r, r) * 2.0), Sparks.cell(look[0]), look[1])
	if _wet > 0.0 and blowing != "water":      # 마르기 전의 물방울
		for i in 16:
			var at := STOP + Vector2(-230.0 + fmod(i * 97.0, 420.0), -300.0 + fmod(i * 61.0, 270.0))
			_paper.draw_texture_rect_region(Sparks.SHEET, Rect2(at, Vector2(30, 30) * _wet), Sparks.cell(3), Color(0.7, 0.9, 1.0, _wet))
	if blowing != "":
		_draw_jets()


## 세차기 지붕에서 자동차로 내뿜는 거품, 물, 바람
func _draw_jets() -> void:
	for i in 26:
		var t := fmod(_clock * (1.7 if blowing != "foam" else 1.1) + i * 0.381, 1.0)
		var x := -1.2 + fmod(i * 0.37, 2.4)
		var from := STOP + iso(Vector3(x, arch, 2.8)) * UNIT
		var to := STOP + iso(Vector3(x, arch, 0.9)) * UNIT
		var at := from.lerp(to, t)
		match blowing:
			"foam":
				var r := 10.0 + t * 18.0
				_paper.draw_texture_rect_region(Sparks.SHEET, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), Sparks.cell(6), Color(0.95, 0.99, 1.0, 0.95))
			"water":
				_paper.draw_line(at, at + Vector2(-3, 50), Color(0.42, 0.76, 1.0, 0.8), 8.0, true)
			"wind":
				if i < 9:
					var line := PackedVector2Array()
					for k in 9:
						line.append(at + Vector2(sin(k * 0.9 + _clock * 9.0 + i) * 13.0, k * 13.0))
					_paper.draw_polyline(line, Color(1, 1, 1, 0.75 * sin(t * PI)), 8.0, true)
