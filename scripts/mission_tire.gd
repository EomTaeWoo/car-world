extends "res://scripts/mission_steps.gd"
## 타이어 갈아 끼우기(정비소): 리프트로 들기 → 볼트 풀기 → 헌 타이어 빼기 → 똑같은 새 타이어 고르기
## → 볼트를 십자 순서로 조이기 → 리프트 내리기 → 헌 타이어를 선반에 정리하기.

const OLD := preload("res://assets/sprites/tire_old.webp")
const LIFT := preload("res://assets/sprites/lift.webp")
const STOP := Vector2(800, 850)
const CAR_SCALE := 1.15
const UNIT := 640.0 / 3.7                # 승용차 그림의 1단위(px)
const LIFT_UNIT := 200.0
const LOUPE := Vector2(300, 500)         # 바퀴를 크게 보여 주는 돋보기
const LOUPE_SIZE := 185.0
const ASIDE := Vector2(300, 930)         # 뺀 타이어가 놓이는 자리
const SHELF := Vector2(1200, 262)        # 선반의 빈자리
const TIRE_SIZE := 150.0
const NUT: PackedVector2Array = [Vector2(20, 0), Vector2(10, 17.4), Vector2(-10, 17.4), Vector2(-20, 0), Vector2(-10, -17.4), Vector2(10, -17.4)]

var target := ""
var choices: Array[PictureButton] = []
var up := 0.0                            # 리프트가 올라간 높이(px)
var bolts: Array[float] = [1.0, 1.0, 1.0, 1.0]      # 위에서부터 시계 방향으로, 조여진 정도
var tightened: Array[int] = []           # 조인 차례(테스트가 본다)

var _car := Car.new(true)
var _pad := Sprite2D.new()
var _post := Node2D.new()
var _old := Sprite2D.new()
var _loupe := Node2D.new()
var _seen := 0.0                         # 돋보기가 나타난 정도
var _wrench := 0.0


func _build() -> void:
	say_at = Vector2(1655, 740)
	say_lean = 10.0
	target = Data.TIRES.pick_random()
	_post.draw.connect(_draw_post)
	add_child(_post)
	_pad.texture = LIFT
	_pad.scale = Vector2.ONE * UNIT * CAR_SCALE / LIFT_UNIT
	add_child(_pad)
	var paint: String = World.CAR_COLORS.keys().filter(func(c: String) -> bool: return c != GameState.car_color).pick_random()
	_car.look = Cars.PLAIN.merged({"car": Cars.FIRST_CAR, "color": paint, "wheel": target}, true)      # 손님 자동차
	_car.position = Vector2(-600, STOP.y)
	_car.scale = Vector2(CAR_SCALE, CAR_SCALE)
	add_child(_car)
	_car.set_near_wheel(OLD)
	_old.texture = OLD
	_old.scale = Vector2.ONE * TIRE_SIZE / OLD.get_width()
	_old.hide()
	add_child(_old)
	_loupe.draw.connect(_draw_loupe)
	add_child(_loupe)
	steps = [
		{"id": "up", "icon": preload("res://assets/sprites/step_up.svg"), "words": "자동차를 들어 올려요!", "at": func() -> Vector2: return STOP + Vector2(230, 90), "do": _raise},
		{"id": "loosen", "icon": preload("res://assets/sprites/step_wrench.svg"), "words": "볼트를 풀어요!", "ring": 205.0, "at": func() -> Vector2: return LOUPE, "do": _loosen},
		{"id": "off", "icon": OLD, "words": "헌 타이어를 빼요!", "at": _hub, "do": _pull},
		{"id": "new", "icon": tire(target), "words": "똑같은 타이어를 찾아요!", "hand": false, "at": _hub, "do": _again},
		{"id": "tighten", "icon": preload("res://assets/sprites/step_cross.svg"), "words": "볼트를 십자로 꼭꼭 조여요!", "ring": 205.0, "at": func() -> Vector2: return LOUPE, "do": _tighten},
		{"id": "down", "icon": preload("res://assets/sprites/step_down.svg"), "words": "자동차를 내려요!", "at": func() -> Vector2: return STOP + Vector2(230, 90), "do": _lower},
		{"id": "shelf", "icon": preload("res://assets/sprites/step_shelf.svg"), "words": "헌 타이어를 선반에 정리해요!", "at": func() -> Vector2: return ASIDE, "do": _tidy},
	]


func _start() -> void:
	_car.drive_to(STOP.x, 1.1)
	await wait(1.25)
	next()


## 왼쪽 앞바퀴의 화면 자리
func _hub() -> Vector2:
	return _car.where(Vector3(-1.0, -0.78, 0.33))


func _process(delta: float) -> void:
	super(delta)
	if step >= 0:
		_car.position = STOP - Vector2(0, up)
	_pad.position = STOP - Vector2(0, up + 8.0)
	_seen = move_toward(_seen, 1.0 if now().get("id", "") in ["loosen", "tighten"] else 0.0, delta * 5.0)
	_loupe.queue_redraw()
	_post.queue_redraw()


func _ride(to: float, sound: String) -> void:
	Sound.layer(sound)
	await create_tween().tween_property(self, "up", to, Data.LIFT_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT).finished


func _raise() -> bool:
	_car.surprise(0.9)
	await _ride(Data.LIFT_HEIGHT, "lift_up")
	Sound.layer("click")
	_car.wobble(0.06)
	return true


## 톡 누를 때마다 볼트 하나가 풀린다
func _loosen() -> bool:
	var i := bolts.find(1.0)
	await _turn_bolt(i, 0.0)
	return bolts.max() == 0.0


func _tighten() -> bool:
	var i := Data.BOLT_CROSS[tightened.size()]
	tightened.append(i)
	await _turn_bolt(i, 1.0)
	return tightened.size() == bolts.size()


func _turn_bolt(i: int, to: float) -> void:
	Sound.layer("bolts")
	_wrench = 1.0
	var tween := create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void: bolts[i] = t, bolts[i], to, 0.32).set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "_wrench", 0.0, 0.32)
	await tween.finished
	_car.wobble(0.03)
	sparks.spray("shine", LOUPE + bolt_at(i), 3, 30.0)


static func bolt_at(i: int) -> Vector2:
	return Vector2.UP.rotated(i * PI / 2.0) * 72.0


## 헌 타이어를 쏙 빼서 옆으로 굴려 놓는다
func _pull() -> bool:
	Sound.layer("pop")
	var from := _hub()
	_car.set_near_wheel(null)
	_car.wobble(0.1)
	_car.surprise(0.7)
	_old.position = from
	_old.rotation = 0.0
	_old.show()
	var tween := create_tween()
	tween.tween_property(_old, "position", from + Vector2(-90, 60), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(t: float) -> void:
		_old.position = (from + Vector2(-90, 60)).lerp(ASIDE, t) - Vector2(0, absf(sin(t * TAU)) * 40.0 * (1.0 - t))
		_old.rotation = -TAU * 1.2 * t
	, 0.0, 1.0, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tween.finished
	_old.rotation = 0.0
	Sound.play("boing")
	_show_choices()
	return true


func _show_choices() -> void:
	var others := Data.TIRES.filter(func(s: String) -> bool: return s != target)
	others.shuffle()
	var shown: Array = others.slice(0, Data.TIRE_CHOICES - 1) + [target]
	shown.shuffle()
	for i in shown.size():
		var b := PictureButton.new(tire(shown[i]), Vector2(1470 - shown.size() * 105 + i * 210, 200), Vector2(196, 196))
		b.margin = 14.0
		b.pulse = true
		b.silent = true
		b.set_meta("shape", shown[i])
		b.pressed.connect(choose.bind(b))
		add_child(b)
		choices.append(b)
	choices[0].grab_focus()


## 새 타이어를 고를 차례에 빈 바퀴 자리를 누르면 고를 타이어들이 통통 튄다
func _again() -> bool:
	for c in choices:
		c.boing()
	Sound.play("bubble")
	return false


func choose(b: PictureButton) -> void:
	if busy or now().id != "new":
		return
	if b.get_meta("shape") != target:
		Sound.play("wrong")
		b.shake()
		guide.surprise()
		say(tire(target), "이 타이어를 찾아 줘요!")
		return
	busy = true
	bubble.dismiss()
	var fly := Sprite2D.new()
	fly.texture = tire(target)
	fly.position = b.position + b.size / 2.0
	fly.z_index = 7
	add_child(fly)
	var small := Vector2.ONE * TIRE_SIZE / fly.texture.get_width()
	fly.scale = small
	for c in choices:
		c.queue_free()
	choices.clear()
	Sound.play("tap")
	var from := fly.position
	var tween := create_tween()
	tween.tween_property(fly, "scale", small * Vector2(1.18, 0.82), 0.1).set_trans(Tween.TRANS_SINE)
	tween.tween_property(fly, "scale", small, 0.1).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_method(func(t: float) -> void:      # 통 튀어 휘어 날아간다
		fly.position = from.lerp(_hub(), t) - Vector2(0, sin(t * PI) * 130.0)
		fly.rotation = -TAU * t
	, 0.0, 1.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	fly.queue_free()
	_car.set_near_wheel(tire(target))
	_car.wobble(0.1)
	_car.cheer()
	Sound.layer("click")
	Sound.speak("딩동댕!")
	sparks.spray("shine", _hub(), 7, 90.0)
	await wait(0.7)
	next()


func _lower() -> bool:
	await _ride(0.0, "lift_down")
	Sound.layer("land")
	Juice.squash(_pad, 0.1)
	sparks.spray("dust", STOP + Vector2(-130, 60), 8, 130.0)
	for i in 2:                          # 통통 튀어 잘 끼워졌는지 확인한다
		_car.cheer()
		_car.wobble(0.14)
		await wait(0.55)
	return true


func _tidy() -> bool:
	Sound.play("tap")
	bubble.dismiss()
	var from := _old.position
	var small := _old.scale
	var tween := create_tween().set_parallel()
	tween.tween_method(func(t: float) -> void:
		_old.position = from.lerp(SHELF, t) - Vector2(0, sin(t * PI) * 220.0)
		_old.rotation = TAU * t
	, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_old, "scale", small * 0.62, 0.9)
	await tween.finished
	_old.rotation = 0.0
	Sound.layer("clean")
	sparks.spray("shine", SHELF, 6, 70.0)
	_car.cheer()
	Burst.fire(self, _car.position + Vector2(0, -260), 24, 700.0)
	await wait(0.9)
	return true


## 바닥에서 발판까지 기둥
func _draw_post() -> void:
	var high := up + 8.0
	var at := STOP + Vector2(0, 10)
	_post.draw_set_transform(at, 0.0, Vector2(1.0, 0.5))
	_post.draw_circle(Vector2.ZERO, 92.0, Color("5a5470"), true, -1.0, true)
	_post.draw_circle(Vector2(0, -12), 78.0, Color("8f8a9e"), true, -1.0, true)
	_post.draw_set_transform(Vector2.ZERO)
	if up > 4.0:
		_post.draw_rect(Rect2(at.x - 34, at.y - high, 68, high), Color("c9cedb"))
		_post.draw_rect(Rect2(at.x - 34, at.y - high, 18, high), Color("f2f5fb"))
		_post.draw_rect(Rect2(at.x + 20, at.y - high, 14, high), Color("9aa0b5"))


## 돋보기: 바퀴를 크게 보여 주고, 볼트가 풀리면 튀어나오고 조이면 들어간다
func _draw_loupe() -> void:
	if _seen <= 0.0:
		return
	_loupe.draw_set_transform(LOUPE, 0.0, Vector2.ONE * _seen)
	_loupe.draw_line(Vector2(120, 110), (_hub() - LOUPE) / maxf(_seen, 0.1) - Vector2(60, 0), Color(1, 1, 1, 0.9), 14.0, true)
	_loupe.draw_circle(Vector2.ZERO, LOUPE_SIZE + 8.0, Color.WHITE, true, -1.0, true)
	_loupe.draw_circle(Vector2.ZERO, LOUPE_SIZE, Color("fff6e4"), true, -1.0, true)
	var picture := OLD if now().get("id", "") == "loosen" else tire(target)
	_loupe.draw_texture_rect(picture, Rect2(-160, -160, 320, 320), false)
	var turning := -1
	for i in bolts.size():
		if bolts[i] > 0.0 and bolts[i] < 1.0:
			turning = i
		var out := 1.0 - bolts[i]
		if now().get("id", "") == "loosen" and out >= 1.0:
			_loupe.draw_circle(bolt_at(i), 11.0, Color("5a5470"), true, -1.0, true)      # 풀린 자리
			continue
		var at := bolt_at(i) * (1.0 + out * 0.45)
		_loupe.draw_set_transform(LOUPE + at * _seen, out * TAU, Vector2.ONE * _seen * (1.0 + out * 0.25))
		_loupe.draw_circle(Vector2(2, 4), 23.0, Color(0.2, 0.15, 0.25, 0.3), true, -1.0, true)
		_loupe.draw_colored_polygon(NUT, Color("8d93a8") if bolts[i] >= 1.0 else Color("ffc93d"))
		_loupe.draw_circle(Vector2.ZERO, 9.0, Color("eef1f8"), true, -1.0, true)
	var next_one := bolts.find(1.0) if now().get("id", "") == "loosen" else Data.BOLT_CROSS[mini(tightened.size(), 3)]
	var hold := turning if turning >= 0 else next_one
	if hold >= 0 and (turning >= 0 or not busy):      # 렌치가 다음 볼트를 물고 있다
		_loupe.draw_set_transform(LOUPE + bolt_at(hold) * _seen, 0.9 - _wrench * 1.6 + sin(_clock * 5.0) * 0.06, Vector2.ONE * _seen)
		_loupe.draw_line(Vector2.ZERO, Vector2(0, 150), Color("5f74a8"), 30.0, true)
		_loupe.draw_line(Vector2.ZERO, Vector2(0, 146), Color("8fa3d8"), 20.0, true)
		_loupe.draw_arc(Vector2.ZERO, 31.0, PI * 0.5 + 0.5, PI * 2.5 - 0.5, 24, Color("5f74a8"), 17.0, true)
		_loupe.draw_arc(Vector2.ZERO, 31.0, PI * 0.5 + 0.6, PI * 2.5 - 0.6, 24, Color("8fa3d8"), 10.0, true)
	_loupe.draw_set_transform(Vector2.ZERO)


static func tire(shape: String) -> Texture2D:
	return load("res://assets/sprites/tire_%s.webp" % shape)
