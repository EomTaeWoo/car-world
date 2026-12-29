extends Node2D
## 안내자와 친구 자동차. 원점은 땅에 닿는 가운데. 그림은 보통 얼굴·기쁜 얼굴 두 칸, 놀람·졸림은 <이름>_mood에 두 칸.
## 달리면 바퀴가 구른다(<이름>_run). 아무도 놀아 주지 않으면 존다. 안내자를 누르면 방금 한 말을 다시 하고, 친구를 누르면 한마디 한다.

signal tapped

const Motion := preload("res://scripts/car_motion.gd")
const FEET := -155.0                     # 그림 가운데에서 땅까지(렌더링 카메라 값)

var moving := false
var chatty := true                       # 누르면 스스로 한마디 한다. 산책길에서는 tapped를 받은 쪽이 말풍선으로 인사한다
var _sprite := Sprite2D.new()
var _time := randf() * 3.0
var _happy := 0.0
var _lift := 0.0
var _wow := 0.0
var _who := ""
var _plain: Texture2D
var _moods: Texture2D
var _run: Texture2D
var _motion := Motion.new()
var _roll := 0.0


func _init(who: String, at := Vector2.ZERO, how_big := 1.0) -> void:
	_who = who
	_plain = load("res://assets/sprites/%s.webp" % who)
	_moods = load("res://assets/sprites/%s_mood.webp" % who)
	_run = load("res://assets/sprites/%s_run.webp" % who)
	_sprite.texture = _plain
	_sprite.hframes = 2
	_sprite.offset = Vector2(0, FEET)
	position = at
	scale = Vector2(how_big, how_big)
	add_child(_sprite)


func _ready() -> void:
	var touch := Button.new()            # 누르면 반가워한다
	touch.position = Vector2(-190, -330)
	touch.size = Vector2(380, 340)
	touch.focus_mode = Control.FOCUS_NONE
	touch.flat = true
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	touch.pressed.connect(func() -> void:
		tapped.emit()
		if not chatty:
			return
		cheer()
		if _who == "guide":
			Sound.repeat()
		else:
			Sound.chat(kind()))
	Idle.woke.connect(func() -> void:
		if _sprite.texture == _moods:
			surprise(0.6))
	add_child(touch)


func _process(delta: float) -> void:
	_time += delta
	_happy = maxf(0.0, _happy - delta)
	_wow = maxf(0.0, _wow - delta)
	var now := mood()
	_motion.update(position, 700.0 if moving else 0.0, delta)
	if moving and now == "":
		_roll += delta * 22.0
		_sprite.texture = _run
		_sprite.vframes = 2
		_sprite.frame = int(_roll) % 4
	else:
		_sprite.frame = 0
		_sprite.vframes = 1
		_sprite.texture = _moods if now in ["wow", "sleepy"] else _plain
		_sprite.frame = 1 if now in ["happy", "sleepy"] else 0
	_sprite.rotation = (sin(_time * 11.0) * 0.025 if moving else 0.0) - _motion.lean * _facing()
	_sprite.position.y = -_lift - (absf(sin(_time * 11.0)) * 10.0 if moving else 0.0)
	_sprite.scale.y = 1.0 + (0.0 if moving else sin(_time * 1.6) * 0.03 if now == "sleepy" else sin(_time * 3.0) * 0.014)
	queue_redraw()


## 잠깐 기쁜 얼굴
func smile(seconds: float) -> void:
	_happy = maxf(_happy, seconds)


## 깜짝 놀란 얼굴로 살짝 튀어 오른다
func surprise(seconds := 0.9) -> void:
	_happy = 0.0
	_wow = seconds
	Sound.play("wow")
	_hop(30.0)


## 지금 얼굴: 보통은 빈 글, happy, wow, sleepy
func mood() -> String:
	if _happy > 0.0:
		return "happy"
	if _wow > 0.0:
		return "wow"
	return "sleepy" if Idle.asleep and not moving else ""


func cheer() -> void:
	_happy = 1.1
	Sound.car(engine_kind(), "horn")
	_hop(60.0)


func _hop(height: float) -> void:
	var jump := create_tween()
	jump.tween_property(self, "_lift", height, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	jump.tween_property(self, "_lift", 0.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)


## 목소리를 고르는 이름: guide, bus, fire, police, baby
func kind() -> String:
	return _who.trim_prefix("friend_")


## 자동차 소리를 고르는 이름. 아기 자동차는 작은 승용차 소리를 낸다
func engine_kind() -> String:
	return "basic" if _who == "friend_baby" else kind()


func _facing() -> float:
	return 1.0 if _sprite.flip_h else -1.0


## 그림은 왼쪽 앞을 본다. 오른쪽을 보게 뒤집는다.
func look_right() -> void:
	_sprite.flip_h = true


## 거리를 천천히 지나갈 때: 매 프레임 조금씩 옮긴다. 0이면 선다
func stroll(step: float) -> void:
	moving = step != 0.0
	if moving:
		_sprite.flip_h = step > 0.0
		position.x += step


## x까지 달려간다. 가는 쪽을 본다(그림은 왼쪽 앞을 본다)
func drive_to(x: float, seconds: float) -> Tween:
	moving = true
	Sound.car(engine_kind(), "drive")
	_sprite.flip_h = x > position.x
	var tween := create_tween()
	tween.tween_property(self, "position:x", x, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: moving = false)
	return tween


func _draw() -> void:
	for ring in 4:
		draw_set_transform(Vector2(0, -8), 0.0, Vector2(1.0, 0.2))
		draw_circle(Vector2.ZERO, 190.0 * (1.0 - ring * 0.12) * (1.0 - _lift / 160.0), Color(0.25, 0.2, 0.1, 0.09))
	draw_set_transform(Vector2.ZERO)
	_motion.draw(self, position, _facing(), scale.x)
	if mood() == "sleepy":
		Idle.draw_zzz(self, Vector2(-110, -280), _time)
