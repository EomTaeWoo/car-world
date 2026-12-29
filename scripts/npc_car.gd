extends Node2D
## 안내자와 친구 자동차. 원점은 땅에 닿는 가운데. 그림은 보통 얼굴·기쁜 얼굴 두 칸.

const FEET := -155.0                     # 그림 가운데에서 땅까지(렌더링 카메라 값)

var moving := false
var _sprite := Sprite2D.new()
var _time := randf() * 3.0
var _happy := 0.0
var _lift := 0.0


func _init(who: String, at := Vector2.ZERO, how_big := 1.0) -> void:
	_sprite.texture = load("res://assets/sprites/%s.webp" % who)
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
	touch.pressed.connect(cheer)
	add_child(touch)


func _process(delta: float) -> void:
	_time += delta
	_happy = maxf(0.0, _happy - delta)
	_sprite.frame = 1 if _happy > 0.0 else 0
	_sprite.position.y = -_lift - (absf(sin(_time * 11.0)) * 10.0 if moving else 0.0)
	_sprite.scale.y = 1.0 + (0.0 if moving else sin(_time * 3.0) * 0.014)
	queue_redraw()


## 잠깐 기쁜 얼굴
func smile(seconds: float) -> void:
	_happy = maxf(_happy, seconds)


func cheer() -> void:
	_happy = 1.1
	Sound.play("horn")
	var jump := create_tween()
	jump.tween_property(self, "_lift", 60.0, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	jump.tween_property(self, "_lift", 0.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)


## 그림은 왼쪽 앞을 본다. 오른쪽을 보게 뒤집는다.
func look_right() -> void:
	_sprite.flip_h = true


## x까지 달려간다. 가는 쪽을 본다(그림은 왼쪽 앞을 본다)
func drive_to(x: float, seconds: float) -> Tween:
	moving = true
	_sprite.flip_h = x > position.x
	var tween := create_tween()
	tween.tween_property(self, "position:x", x, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: moving = false)
	return tween


func _draw() -> void:
	for ring in 4:
		draw_set_transform(Vector2(0, -8), 0.0, Vector2(1.0, 0.2))
		draw_circle(Vector2.ZERO, 190.0 * (1.0 - ring * 0.12) * (1.0 - _lift / 160.0), Color(0.25, 0.2, 0.1, 0.09))
