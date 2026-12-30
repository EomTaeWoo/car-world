extends "res://scripts/mission.gd"
## 기름 넣기: 큰 버튼을 누르고 있으면 게이지가 차오른다. 초록 칸에서 떼거나 끝까지 채우면 성공.
## 일찍 떼도 줄지 않고 이어서 채운다. 톡톡 눌러도 조금씩 찬다.

const GAUGE := Rect2(470, 225, 860, 100)
const PUMP := Vector2(280, 880)

var level := 0.0
var car_index := 0
var button := PictureButton.new(preload("res://assets/sprites/icon_drop.svg"), Vector2(1440, 190), Vector2(300, 300))

var _car: Car
var _holding := false
var _ready_to_fill := false
var _pour := 0.0
var _time := 0.0
var _paper := Node2D.new()               # 게이지와 호스


func _build() -> void:
	var pump := Sprite2D.new()
	pump.texture = preload("res://assets/sprites/pump.webp")
	pump.offset = Vector2(0, -242)
	pump.position = PUMP
	pump.scale = Vector2(0.95, 0.95)
	add_child(pump)
	_paper.z_index = 5
	_paper.draw.connect(_draw_paper)
	add_child(_paper)
	button.fill = Color("ff9f45")
	button.margin = 55.0
	button.silent = true
	button.pulse = true
	button.button_down.connect(_press)
	button.button_up.connect(_release)
	add_child(button)
	button.grab_focus()


func _start() -> void:
	_next_car()


func _next_car() -> void:
	level = 0.0
	_car = Car.new(true)
	if car_index > 0:                    # 첫 손님은 나, 다음은 친구
		_car.tint = World.CAR_COLORS.values()[(World.CAR_COLORS.keys().find(GameState.car_color) + 2) % World.CAR_COLORS.size()]
	_car.position = Vector2(-600, FLOOR)
	_car.scale = Vector2(1.2, 1.2)
	add_child(_car)
	move_child(_car, _paper.get_index())
	_car.drive_to(840.0, 1.1)
	await wait(1.1)
	say(preload("res://assets/sprites/icon_press.svg"), "꾹~ 눌러 주세요!")
	_ready_to_fill = true


func _press() -> void:
	if not _ready_to_fill:
		return
	_holding = true
	_pour = 0.0
	level = minf(1.0, level + Data.FUEL_TAP)


func _release() -> void:
	if not _holding:
		return
	_holding = false
	if level >= Data.FUEL_GREEN:
		_full()
	else:
		say(preload("res://assets/sprites/icon_press.svg"), "조금만 더!")


func _process(delta: float) -> void:
	_time += delta
	if _holding:
		level = minf(1.0, level + delta / Data.FUEL_TIME)
		_pour -= delta
		if _pour <= 0.0:
			_pour = 0.17
			Sound.play("pour", lerpf(0.85, 1.35, level))      # 찰수록 소리가 높아진다
			if randf() < 0.6:
				Sound.play("bubble", randf_range(0.8, 1.3), -6.0)
			sparks.spray("soap", _car.position + Vector2(-262, -140), 2, 24.0)
		if level >= 1.0:
			_holding = false
			_full()
	if _ready_to_fill and is_instance_valid(_car):      # 배가 불러 오며 기분 좋게 꿀렁인다
		_car.form = level * 0.05 + (sin(_time * 16.0) * 0.022 if _holding else 0.0)
		if _holding:
			_car.sway = 0.5
	_paper.queue_redraw()


func _full() -> void:
	_ready_to_fill = false
	bubble.dismiss()
	level = 1.0
	Sound.layer("full")
	Sound.car("basic", "start")
	_car.launch()
	sparks.spray("soap", _car.position + Vector2(-230, -150), 14, 70.0)
	sparks.spray("star", _car.position + Vector2(0, -230), 9, 90.0)
	sparks.spray("shine", GAUGE.get_center(), 9, 380.0)
	_car.cheer()
	Burst.fire(self, _car.position + Vector2(0, -300), 18, 650.0)
	await wait(1.0)
	car_index += 1
	if car_index == Data.FUEL_CARS:
		complete()
		return
	var leaving := _car
	leaving.drive_to(2600.0, 1.1).tween_callback(leaving.queue_free)
	await wait(0.7)
	_next_car()


func _draw_paper() -> void:
	# 호스: 주유기에서 자동차 뒤쪽까지
	if _ready_to_fill or level >= 1.0:
		var from := PUMP + Vector2(104, -262)
		var to := _car.position + Vector2(-262, -125)
		var hose := Curve2D.new()
		hose.add_point(from, Vector2.ZERO, Vector2(110, 150))
		hose.add_point(to, Vector2(-130, 60), Vector2.ZERO)
		var line := hose.get_baked_points()
		_paper.draw_polyline(line, Color("3b3945"), 20.0, true)
		_paper.draw_circle(to, 20.0, Color("ffc93d"), true, -1.0, true)
		if _holding:                     # 기름 방울이 호스를 따라간다
			for i in 4:
				var t := fmod(_time * 1.4 + i / 4.0, 1.0)
				_paper.draw_circle(hose.sample_baked(hose.get_baked_length() * t), 9.0, Color("ffb347"), true, -1.0, true)
	_bar(GAUGE.grow(14), Color.WHITE)
	_bar(GAUGE, Color("e9e4ee"))
	var green := Rect2(GAUGE.position + Vector2(GAUGE.size.x * Data.FUEL_GREEN, 0), Vector2(GAUGE.size.x * (1.0 - Data.FUEL_GREEN), GAUGE.size.y))
	_bar(green, Color("a5e887"))
	if level > 0.0:
		_bar(Rect2(GAUGE.position, Vector2(maxf(GAUGE.size.y, GAUGE.size.x * level), GAUGE.size.y)),
			Color("5cc94a") if level >= Data.FUEL_GREEN else Color("ff9f45"))
	var full := GAUGE.size.x * level
	for i in 9:                          # 차오른 기름 속에서 거품이 올라온다
		var t := fmod(_time * (0.5 + 0.07 * (i % 4)) + i * 0.37, 1.0)
		var x := 34.0 + fmod(i * 97.0, GAUGE.size.x - 68.0)
		if x < full - 20.0:
			var r := (9.0 + i % 3 * 4.0) * sin(t * PI)
			_paper.draw_texture_rect_region(Sparks.SHEET, Rect2(GAUGE.position + Vector2(x - r, lerpf(GAUGE.size.y - 14.0, 14.0, t) - r), Vector2(r, r) * 2.0), Sparks.cell(3))
	var star := preload("res://assets/sprites/star.svg")
	_paper.draw_texture_rect(star, Rect2(green.get_center() - Vector2(52, 56), Vector2(104, 104)), false)


func _bar(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(rect.size.y / 2.0))
	box.corner_detail = 14
	_paper.draw_style_box(box, rect)
