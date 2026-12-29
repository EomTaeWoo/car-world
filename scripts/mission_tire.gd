extends "res://scripts/mission.gd"
## 타이어 갈아 끼우기: 뒷바퀴와 똑같은 타이어를 골라 앞바퀴 자리에 끼운다. 자동차가 차례로 들어온다.

const SIDE := preload("res://assets/sprites/car_side.webp")
const SIDE_MASK := preload("res://assets/sprites/car_side_mask.webp")
const PAINT := preload("res://scripts/car_paint.gdshader")
const CAR_SCALE := 1.45
const FEET := -142.0
## 그림 속 빈 바퀴 자리(땅 가운데 기준, 그림 px)
const FRONT := Vector2(33, -29)
const REAR := Vector2(-201, -48)
const TIRE_WIDTH := 126.0                # 끼운 타이어의 지름(그림 px)
const STOP := Vector2(680, 960)

var round_index := 0
var target := ""
var choices: Array[PictureButton] = []

var _car := Node2D.new()
var _body := Sprite2D.new()
var _rear := Sprite2D.new()
var _front := Sprite2D.new()
var _rolling := false
var _time := 0.0
var _busy := true
var _shapes: Array = Data.TIRES.duplicate()


func _build() -> void:
	_body.texture = SIDE
	_body.hframes = 2
	_body.offset = Vector2(0, FEET)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("mask", SIDE_MASK)
	_body.material = paint
	_car.scale = Vector2(CAR_SCALE, CAR_SCALE)
	add_child(_car)
	_car.add_child(_body)
	for spot: Array in [[_rear, REAR], [_front, FRONT]]:
		spot[0].position = spot[1]
		_car.add_child(spot[0])
	_shapes.shuffle()


func _start() -> void:
	_next_car()


func _next_car() -> void:
	_busy = true
	target = _shapes[round_index]
	_rear.texture = tire(target)
	_front.texture = null
	_fit_size(_rear)
	_body.frame = 0
	var colors := World.CAR_COLORS.values()
	(_body.material as ShaderMaterial).set_shader_parameter("paint", colors[(round_index * 2 + 1) % colors.size()])
	_car.position = Vector2(-600, STOP.y)
	await _drive(STOP.x)
	var others := _shapes.filter(func(s: String) -> bool: return s != target)
	others.shuffle()
	var count: int = Data.TIRE_CHOICES[round_index]
	var shown: Array = others.slice(0, count - 1) + [target]
	shown.shuffle()
	for i in count:
		var b := PictureButton.new(tire(shown[i]), Vector2(1470 - count * 95 + i * 190, 260), Vector2(180, 180))
		b.margin = 14.0
		b.silent = true
		b.set_meta("shape", shown[i])
		b.pressed.connect(choose.bind(b))
		add_child(b)
		choices.append(b)
	choices[0].grab_focus()
	say(tire(target), "똑같은 타이어를 찾아요!")
	_busy = false


func choose(b: PictureButton) -> void:
	if _busy:
		return
	if b.get_meta("shape") != target:
		Sound.play("wrong")
		b.shake()
		guide.surprise()
		say(tire(target), "이 타이어를 찾아 줘요!")
		return
	_busy = true
	# 고른 타이어가 굴러가 끼워진다
	var fly := Sprite2D.new()
	fly.texture = tire(target)
	fly.scale = Vector2.ONE * 170.0 / fly.texture.get_width()
	fly.position = b.position + b.size / 2.0
	add_child(fly)
	for c in choices:
		c.queue_free()
	choices.clear()
	Sound.play("tap")
	var tween := create_tween()
	tween.tween_property(fly, "position", _car.position + FRONT * CAR_SCALE, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(fly, "rotation", -TAU, 0.6)
	await tween.finished
	fly.queue_free()
	_front.texture = tire(target)
	_fit_size(_front)
	_body.frame = 1
	Sound.play("fit")
	Sound.speak("딩동댕!")
	Sound.car("basic", "horn")
	Burst.fire(self, _car.position + Vector2(0, -260), 18, 650.0)
	bubble.dismiss()
	await wait(0.9)
	round_index += 1
	if round_index == Data.TIRE_CHOICES.size():
		complete()
		return
	await _drive(2500.0)
	_next_car()


func _drive(x: float) -> void:
	_rolling = true
	var tween := create_tween()
	tween.tween_property(_car, "position:x", x, 1.1).set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT if x < 1000.0 else Tween.EASE_IN)
	await tween.finished
	_rolling = false


func _process(delta: float) -> void:
	_time += delta
	_body.position.y = -absf(sin(_time * 11.0)) * 6.0 if _rolling else 0.0
	if _rolling:
		_rear.rotation += delta * 9.0
		_front.rotation += delta * 9.0
	else:
		_rear.rotation = 0.0
		_front.rotation = 0.0
	queue_redraw()
	_ring().queue_redraw()


## 빈 바퀴 자리에서 깜박이는 동그라미
var _hint: Node2D
func _ring() -> Node2D:
	if not _hint:
		_hint = Node2D.new()
		_hint.position = FRONT
		_hint.draw.connect(func() -> void:
			if not _busy:
				_hint.draw_arc(Vector2.ZERO, 66.0 + sin(_time * 5.0) * 5.0, 0.0, TAU, 40, Color("ffd93d"), 9.0, true))
		_car.add_child(_hint)
	return _hint


static func _fit_size(s: Sprite2D) -> void:
	s.scale = Vector2.ONE * TIRE_WIDTH / s.texture.get_width()


static func tire(shape: String) -> Texture2D:
	return load("res://assets/sprites/tire_%s.webp" % shape)
