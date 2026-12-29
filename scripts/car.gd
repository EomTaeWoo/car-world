extends Node2D
## 자동차 캐릭터. 원점은 땅에 닿는 가운데. 그림은 tools/art/build_3d.py가 만든 3D 렌더링 시트.
## 월드맵(BIG = false)은 16방향, 마을 화면(BIG = true)은 오른쪽 앞에서 본 큰 그림을 쓴다.
## 종류·색·스티커·바퀴는 지금 타는 자동차를 따른다. `look`을 주면 그 모습으로 보인다(상점, 차고).
## `speed`가 0보다 크면 바퀴가 돌고 통통 튄다.

const World := preload("res://data/world_data.gd")
const Cars := preload("res://data/car_data.gd")
const Decor := preload("res://scripts/car_decor.gd")
const Motion := preload("res://scripts/car_motion.gd")
const PAINT := preload("res://scripts/car_paint.gdshader")
const HAPPY_FRAME := 4
const IDLE_FRAME := 0
const MOODS := ["wow", "sleepy"]         # <이름>_mood 그림의 칸 순서
const BIG_ELEVATION := 14.0              # 마을용 그림의 카메라 각도와 자동차가 돌아선 각도(도)
const BIG_TURN := 38.0
const BIG_UNIT := 159.0                  # 모델 1단위를 보여 줄 크기(px). 종류가 달라도 같은 크기로 보인다
const MAP_UNIT := 49.8
const WHEEL_FRAMES := 4                  # 바퀴살 60도를 네 장에 나눠 그렸다
const WHEEL_ADVANCE := 0.26              # 그림 한 장마다 도는 각도(라디안, 15도)

var big := false
var speed := 0.0                         # 지금 달리는 속도(화면 px/초). 0이면 서 있다
var heading := Vector2.DOWN              # 화면에서 바라보는 방향(월드맵만)
var tint := Color.TRANSPARENT            # 손님 자동차의 색. 투명이면 내 자동차 색
var look := {}                           # {"car", "color", "sticker", "wheel"}. 비었으면 지금 타는 자동차
var frames_seen := {}                    # 보여 준 그림 번호(테스트가 본다)

var _sprite := Sprite2D.new()
var _decor := Decor.new()
var _model := ""
var _motion := Motion.new()
var _time := 0.0
var _roll := 0.0
var _happy := 0.0
var _wow := 0.0
var _sheet := ""                         # 지금 붙인 그림(big 또는 mood)
var _file := ""
var _lift := 0.0                         # 점프 높이
var _jump: Tween


func _init(use_big := false) -> void:
	big = use_big


func _ready() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	_sprite.material = paint
	_sprite.add_child(_decor)
	add_child(_sprite)
	_repaint()
	GameState.changed.connect(_repaint)
	Idle.woke.connect(func() -> void:
		if _sheet == "mood":
			surprise(0.6))


func _process(delta: float) -> void:
	_time += delta
	if big:
		_motion.update(position, speed, delta)
	_happy = maxf(0.0, _happy - delta)
	_wow = maxf(0.0, _wow - delta)
	var asleep := big and is_asleep()
	var bounce := 0.0
	var tilt := 0.0
	var squash := 1.0 + (sin(_time * 1.6) * 0.03 if asleep else sin(_time * 3.0) * 0.012)
	if speed > 0.0:
		bounce = absf(sin(_time * 11.0)) * (12.0 if big else 6.0)
		tilt = sin(_time * 11.0) * 0.025
		squash = 1.0
		_roll += speed * delta / (52.0 if big else 18.0)       # 바퀴 반지름(px)
	_sprite.position.y = -bounce - _lift
	_sprite.rotation = tilt - _motion.lean
	_sprite.scale.y = _sprite.scale.x * squash
	if not big:
		_sprite.frame = direction_frame(heading)
		_decor.turn = _sprite.frame * TAU / 16.0
	elif _happy > 0.0:
		_show_sheet("big")
		_sprite.frame = HAPPY_FRAME
	elif _wow > 0.0 or asleep:
		_show_sheet("mood")
		_sprite.frame = MOODS.find(mood())
	else:
		_show_sheet("big")
		_sprite.frame = int(_roll / WHEEL_ADVANCE) % WHEEL_FRAMES if speed > 0.0 else IDLE_FRAME
	frames_seen[_sprite.frame if _sheet != "mood" else mood()] = true
	_decor.roll = _roll
	_decor.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var fade := 1.0 - _lift / 160.0      # 뛰어오르면 그림자가 옅어진다
	var width := 205.0 if big else 58.0
	for ring in 4:
		draw_set_transform(Vector2(0, -8 if big else -4), 0.0, Vector2(1.0, 0.2 if big else 0.5))
		draw_circle(Vector2.ZERO, width * (1.0 - ring * 0.12) * fade, Color(0.25, 0.2, 0.1, 0.09))
	draw_set_transform(Vector2.ZERO)
	_motion.draw(self, position, 1.0, scale.x)
	if mood() == "sleepy":
		Idle.draw_zzz(self, Vector2(120, -270), _time)


## 화면 방향 → 16방향 그림 번호. 0은 화면 아래(앞모습)이고 오른쪽 방향으로 돈다.
static func direction_frame(direction: Vector2) -> int:
	var tilt := sin(deg_to_rad(World.LAYOUT.data.elevation))        # 비스듬히 내려다봐서 세로가 눌려 있다
	return posmod(roundi(atan2(direction.x, direction.y / tilt) / (TAU / 16.0)), 16)


## 화면 밖에서 달려오거나 떠날 때
func drive_to(x: float, seconds: float) -> Tween:
	Sound.car(kind(), "drive")
	speed = maxf(200.0, absf(x - position.x) / seconds)
	var tween := create_tween()
	tween.tween_property(self, "position:x", x, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		speed = 0.0
		Sound.car(kind(), "brake"))
	return tween


## 잠깐 기쁜 얼굴
func smile(seconds: float) -> void:
	_happy = maxf(_happy, seconds)


## 깜짝 놀란 얼굴로 살짝 튀어 오른다
func surprise(seconds := 0.9) -> void:
	_happy = 0.0
	_wow = seconds
	Sound.play("wow")
	_hop(34.0)


## 지금 얼굴: 보통은 빈 글, happy, wow, sleepy
func mood() -> String:
	if _happy > 0.0:
		return "happy"
	if _wow > 0.0:
		return "wow"
	return "sleepy" if big and is_asleep() else ""


## 아무도 놀아 주지 않으면 존다. 달리는 중이거나 가게에 진열된 자동차는 졸지 않는다.
func is_asleep() -> bool:
	return Idle.asleep and speed == 0.0 and look.is_empty() and tint.a == 0.0


## 기뻐서 폴짝 뛰고 빵빵
func cheer() -> void:
	_happy = 0.9
	Sound.car(kind(), "horn")
	_hop(70.0 if big else 30.0)


func _hop(height: float) -> void:
	if _jump:
		_jump.kill()
	_jump = create_tween()
	_jump.tween_property(self, "_lift", height, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_jump.tween_property(self, "_lift", 0.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)


## 소리를 고르는 자동차 종류
func kind() -> String:
	return shown().car


## 지금 보이는 모습
func shown() -> Dictionary:
	if tint.a > 0.0:                     # 손님은 꾸미지 않은 승용차
		return Cars.PLAIN.merged({"car": Cars.FIRST_CAR})
	return GameState.look() if look.is_empty() else look


## 다른 모습으로 바꿔 보여 준다. 빈 사전이면 지금 타는 자동차로 돌아온다.
func wear(new_look: Dictionary) -> void:
	look = new_look
	_repaint()


func _repaint() -> void:
	var now := shown()
	var paint := _sprite.material as ShaderMaterial
	if now.car != _model:
		_model = now.car
		_load_model()
	paint.set_shader_parameter("paint", tint if tint.a > 0.0 else Cars.paint(now.color))
	_decor.wear(now)


## 그림판을 바꿔 끼운다: map(16방향), big(달리기·기쁨), mood(놀람·졸림)
func _show_sheet(sheet: String) -> void:
	if sheet == _sheet:
		return
	_sheet = sheet
	_sprite.frame = 0
	_sprite.texture = load("res://assets/sprites/%s_%s.webp" % [_file, sheet])
	(_sprite.material as ShaderMaterial).set_shader_parameter("mask", load("res://assets/sprites/%s_%s_mask.webp" % [_file, sheet]))
	_sprite.hframes = {"map": 4, "big": 3, "mood": 2}[sheet]
	_sprite.vframes = {"map": 4, "big": 2, "mood": 1}[sheet]


func _load_model() -> void:
	_file = "car" if _model == Cars.FIRST_CAR else _model
	_sheet = ""
	_show_sheet("big" if big else "map")
	var shape: Dictionary = Cars.SHAPES.data[_model]
	var unit: float = _sprite.texture.get_width() / _sprite.hframes / (shape.view if big else shape.map_view)
	_sprite.scale = Vector2.ONE * (BIG_UNIT if big else MAP_UNIT) / unit
	_decor.shape = shape
	_decor.unit = unit
	_decor.lift = shape.lift if big else shape.map_lift
	_decor.elevation = deg_to_rad(BIG_ELEVATION if big else World.LAYOUT.data.elevation)
	_decor.turn = deg_to_rad(BIG_TURN) if big else 0.0
	# 그림에서 바퀴가 닿는 땅은 가운데보다 아래다(렌더링 카메라의 높이와 각도에서 나온 값)
	_sprite.offset = Vector2(0, -_decor.lift * cos(_decor.elevation) * unit)
	_decor.base = _sprite.offset
