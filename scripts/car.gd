extends Node2D
## 자동차 캐릭터. 원점은 땅에 닿는 가운데. 그림은 tools/art/build_3d.py가 만든 3D 렌더링 시트.
## 월드맵(BIG = false)은 16방향, 마을 화면(BIG = true)은 오른쪽 앞에서 본 큰 그림을 쓴다.
## `speed`가 0보다 크면 바퀴가 돌고 통통 튄다.

const World := preload("res://data/world_data.gd")
const PAINT := preload("res://scripts/car_paint.gdshader")
const HAPPY_FRAME := 4
const IDLE_FRAME := 0
const WHEEL_FRAMES := 4                  # 바퀴살 60도를 네 장에 나눠 그렸다
const WHEEL_ADVANCE := 0.26              # 그림 한 장마다 도는 각도(라디안, 15도)

var big := false
var speed := 0.0                         # 지금 달리는 속도(화면 px/초). 0이면 서 있다
var heading := Vector2.DOWN              # 화면에서 바라보는 방향(월드맵만)
var tint := Color.TRANSPARENT            # 손님 자동차의 색. 투명이면 내 자동차 색
var frames_seen := {}                    # 보여 준 그림 번호(테스트가 본다)

var _sprite := Sprite2D.new()
var _time := 0.0
var _roll := 0.0
var _happy := 0.0
var _lift := 0.0                         # 점프 높이
var _jump: Tween


func _init(use_big := false) -> void:
	big = use_big


func _ready() -> void:
	_sprite.texture = preload("res://assets/sprites/car_big.webp") if big else preload("res://assets/sprites/car_map.webp")
	_sprite.hframes = 3 if big else 4
	_sprite.vframes = 2 if big else 4
	_sprite.scale = Vector2.ONE * (0.92 if big else 0.7)
	# 그림에서 바퀴가 닿는 땅은 가운데보다 아래다(렌더링 카메라의 높이와 각도에서 나온 값)
	_sprite.offset = Vector2(0, -142 if big else -32)
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	paint.set_shader_parameter("mask", preload("res://assets/sprites/car_big_mask.webp") if big
		else preload("res://assets/sprites/car_map_mask.webp"))
	_sprite.material = paint
	add_child(_sprite)
	_repaint()
	GameState.changed.connect(_repaint)


func _process(delta: float) -> void:
	_time += delta
	_happy = maxf(0.0, _happy - delta)
	var bounce := 0.0
	var tilt := 0.0
	var squash := 1.0 + sin(_time * 3.0) * 0.012
	if speed > 0.0:
		bounce = absf(sin(_time * 11.0)) * (12.0 if big else 6.0)
		tilt = sin(_time * 11.0) * 0.025
		squash = 1.0
		_roll += speed * delta / (52.0 if big else 18.0)       # 바퀴 반지름(px)
	_sprite.position.y = -bounce - _lift
	_sprite.rotation = tilt
	_sprite.scale.y = _sprite.scale.x * squash
	if not big:
		_sprite.frame = direction_frame(heading)
	elif _happy > 0.0:
		_sprite.frame = HAPPY_FRAME
	else:
		_sprite.frame = int(_roll / WHEEL_ADVANCE) % WHEEL_FRAMES if speed > 0.0 else IDLE_FRAME
	frames_seen[_sprite.frame] = true
	queue_redraw()


func _draw() -> void:
	var fade := 1.0 - _lift / 160.0      # 뛰어오르면 그림자가 옅어진다
	var width := 205.0 if big else 58.0
	for ring in 4:
		draw_set_transform(Vector2(0, -8 if big else -4), 0.0, Vector2(1.0, 0.2 if big else 0.5))
		draw_circle(Vector2.ZERO, width * (1.0 - ring * 0.12) * fade, Color(0.25, 0.2, 0.1, 0.09))


## 화면 방향 → 16방향 그림 번호. 0은 화면 아래(앞모습)이고 오른쪽 방향으로 돈다.
static func direction_frame(direction: Vector2) -> int:
	var tilt := sin(deg_to_rad(World.LAYOUT.data.elevation))        # 비스듬히 내려다봐서 세로가 눌려 있다
	return posmod(roundi(atan2(direction.x, direction.y / tilt) / (TAU / 16.0)), 16)


## 화면 밖에서 달려오거나 떠날 때
func drive_to(x: float, seconds: float) -> Tween:
	speed = maxf(200.0, absf(x - position.x) / seconds)
	var tween := create_tween()
	tween.tween_property(self, "position:x", x, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: speed = 0.0)
	return tween


## 기뻐서 폴짝 뛰고 빵빵
func cheer() -> void:
	_happy = 0.9
	Sound.play("horn")
	if _jump:
		_jump.kill()
	_jump = create_tween()
	_jump.tween_property(self, "_lift", 70.0 if big else 30.0, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_jump.tween_property(self, "_lift", 0.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)


func _repaint() -> void:
	(_sprite.material as ShaderMaterial).set_shader_parameter("paint", tint if tint.a > 0.0 else World.CAR_COLORS[GameState.car_color])
