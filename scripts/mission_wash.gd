extends "res://scripts/mission.gd"
## 세차하기: 내 자동차를 스펀지로 문지르면 거품이 나고 때가 지워진다. 다 지우면 물로 헹군다.
## 문지르기 어려우면 톡톡 눌러도 되고, 키보드는 Space로 하나씩 닦는다.

const SPONGE := preload("res://assets/sprites/sponge.webp")
const STOP := Vector2(790, 860)
const CAR_SCALE := 1.4
const RUB_AREA := Rect2(0, 170, 1920, 910)     # HUD 아래 전체. 자동차 밖에서 시작해 끌고 와도 된다
## 때 자리(자동차 바퀴 자리 기준, 화면 px)
const DIRT: Array[Vector2] = [Vector2(-47, -402), Vector2(-47, -314), Vector2(-173, -229), Vector2(-271, -137),
	Vector2(-153, -39), Vector2(39, -77), Vector2(150, -137), Vector2(215, 0)]

var dirt: Array[float] = []              # 남은 때(1 → 0)
var rinsing := false

var _car := Car.new(true)
var _paper := Node2D.new()
var _sponge := Sprite2D.new()
var _foam: Array[Dictionary] = []
var _rubbing := false
var _ready_to_wash := false
var _last := Vector2.ZERO
var _rinse := 0.0
var _time := 0.0
var _moved := 0.0


func _build() -> void:
	for i in DIRT.size():
		dirt.append(1.0)
	_car.position = Vector2(-700, STOP.y)
	_car.scale = Vector2(CAR_SCALE, CAR_SCALE)
	add_child(_car)
	_paper.draw.connect(_draw_paper)
	add_child(_paper)
	_sponge.texture = SPONGE
	_sponge.scale = Vector2(0.62, 0.62)
	_sponge.position = Vector2(1330, 520)
	_sponge.z_index = 6
	add_child(_sponge)


func _start() -> void:
	_car.drive_to(STOP.x, 1.1)
	await wait(1.1)
	say(SPONGE, "쓱싹쓱싹 문질러요!")
	_ready_to_wash = true


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_to_wash:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var at := _here(event.position)
		_rubbing = event.pressed and RUB_AREA.has_point(at)
		if _rubbing:
			_last = at
			_sponge.position = at
			_scrub(at, Data.WASH_TAP)
	elif event is InputEventMouseMotion and _rubbing:
		var at := _here(event.position)
		# 빠르게 그어도 지나간 자리를 빠뜨리지 않게 잘게 나눈다
		var length := at.distance_to(_last)
		var steps := maxi(1, ceili(length / 40.0))
		for i in steps:
			_scrub(_last.lerp(at, (i + 1.0) / steps), length / steps / Data.WASH_RUB)
		_last = at
		_sponge.position = at
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE:
		for i in dirt.size():
			if dirt[i] > 0.0:
				_sponge.position = STOP + DIRT[i]
				_scrub(STOP + DIRT[i], 1.0)
				break


## 화면 좌표 → 이 화면의 좌표
func _here(at: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * at


func _scrub(at: Vector2, amount: float) -> void:
	var touched := false
	for i in dirt.size():
		if at.distance_to(STOP + DIRT[i]) < Data.WASH_REACH:
			touched = true
			if dirt[i] > 0.0:
				dirt[i] = maxf(0.0, dirt[i] - amount)
				if dirt[i] == 0.0:       # 닦인 자리가 반짝 빛난다
					Sound.layer("clean")
					sparks.spray("shine", STOP + DIRT[i], 4, 46.0)
					_car.wobble(0.05)
	_moved += amount
	if touched and _moved > 0.12:
		_moved = 0.0
		Sound.play("bubble", randf_range(0.85, 1.25))
		_car.sway = 1.0                  # 간질간질 기분 좋게 흔들린다
		sparks.spray("drop", at, 2, 40.0)
		sparks.spray("soap", at, 1, 50.0)
		for i in 3:
			if _foam.size() < 160:
				_foam.append({"at": at + Vector2(randf_range(-60, 60), randf_range(-45, 45)), "r": randf_range(14, 36), "born": _time})
	if dirt.max() == 0.0:
		_finish()


func _finish() -> void:
	_ready_to_wash = false
	_rubbing = false
	rinsing = true
	_sponge.hide()
	bubble.dismiss()
	Sound.layer("rinse")
	_car.sway = 1.0
	for i in 5:                          # 물이 차체에 튀고 거품이 떠내려간다
		sparks.spray("drop", STOP + Vector2(randf_range(-190, 190), -300), 6, 120.0)
		await wait(Data.WASH_RINSE / 5.0)
	rinsing = false
	_foam.clear()
	Sound.layer("clean")
	sparks.spray("shine", STOP + Vector2(0, -190), 12, 230.0)
	_car.launch()
	_car.cheer()
	Burst.fire(self, STOP + Vector2(0, -400), 24, 700.0)
	await wait(0.8)
	complete()


func _process(delta: float) -> void:
	_time += delta
	if rinsing:
		_rinse = minf(1.0, _rinse + delta / Data.WASH_RINSE)
	elif _ready_to_wash and not _rubbing:
		_sponge.rotation = sin(_time * 4.0) * 0.12
	_paper.queue_redraw()


func _draw_paper() -> void:
	var offset := Vector2(_car.position.x - STOP.x, 0)
	for i in dirt.size():
		if dirt[i] <= 0.0:
			continue
		var at := STOP + DIRT[i] + offset
		for k in 5:                      # 얼룩 하나는 동그라미 다섯 개
			var side := Vector2.from_angle(k * TAU / 5.0 + i) * 24.0
			_paper.draw_circle(at + side, (30.0 - k * 2.0) * (0.45 + dirt[i] * 0.55), Color(0.5, 0.36, 0.22, 0.75 * dirt[i] + 0.1), true, -1.0, true)
	for f in _foam:
		var grow := minf(1.0, (_time - f.born) * 6.0)
		var slide: float = _rinse * 260.0
		var fade := 1.0 - _rinse
		var r: float = f.r * grow * 1.2
		_paper.draw_texture_rect_region(Sparks.SHEET, Rect2(f.at + Vector2(-r, slide - r), Vector2(r, r) * 2.0), Sparks.cell(6), Color(0.93, 0.98, 1.0, 0.85 * fade))
	for f in _foam:                      # 하얀 거품 위에 무지갯빛 테두리
		var r: float = f.r * minf(1.0, (_time - f.born) * 6.0) * 1.2
		_paper.draw_texture_rect_region(Sparks.SHEET, Rect2(f.at + Vector2(-r, _rinse * 260.0 - r), Vector2(r, r) * 2.0), Sparks.cell(3), Color(1, 1, 1, 1.0 - _rinse))
	if rinsing:
		for i in 46:
			var x := STOP.x - 400.0 + fmod(i * 137.0, 800.0)
			var y := 330.0 + fmod(_time * 1300.0 + i * 211.0, 660.0)
			_paper.draw_line(Vector2(x, y), Vector2(x - 6, y + 46), Color(0.45, 0.78, 1.0, 0.75), 9.0, true)
