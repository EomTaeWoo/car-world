extends Node2D
## 자동차 캐릭터. 원점은 땅에 닿는 가운데. 그림은 tools/art/build_3d.py가 만든 3D 렌더링 시트.
## 월드맵(BIG = false)은 16방향, 다른 화면(BIG = true)은 큰 그림으로 8방향을 쓴다. 얼굴이 가장 잘 보이는 오른쪽 앞은
## _big(구르는 바퀴 네 장과 꺾은 앞바퀴 두 장), 나머지는 _dir에 있고, 왼쪽 방향은 뒤집어 쓴다. 눈과 입은 car_face.gd가 그린다.
## 종류·색·스티커·바퀴는 지금 타는 자동차를 따른다. `look`을 주면 그 모습으로 보인다(상점, 차고).
## `speed`가 0보다 크면 바퀴가 돌고 통통 튄다.

const Glow := preload("res://scripts/glow.gd")
const World := preload("res://data/world_data.gd")
const Cars := preload("res://data/car_data.gd")
const Decor := preload("res://scripts/car_decor.gd")
const Motion := preload("res://scripts/car_motion.gd")
const Iso := preload("res://scripts/iso.gd")
const Feel := preload("res://data/juice_data.gd")
const Face := preload("res://scripts/car_face.gd")
const IDLE_FRAME := 0
const STEER_LEFT := 4                    # 앞바퀴를 꺾은 칸. 다음 칸이 오른쪽
const CELLS := {"map": Vector2(4, 4), "big": Vector2(3, 2), "dir": Vector2(4, 2), "bare": Vector2(1, 1)}
const FRONT_RIGHT := 1                   # Iso.facing의 방향 번호
const SIDES := [0, 2, 3, 4]              # _dir 그림의 칸 순서
const BIG_UNIT := 159.0                  # 모델 1단위를 보여 줄 크기(px). 종류가 달라도 같은 크기로 보인다
const MAP_UNIT := 49.8
const TRAIL := preload("res://scripts/trail.gdshader")
const TRAIL_PART := Rect2(0.0, 0.06, 0.5, 0.82)    # 잔상은 자동차 뒤로 보이는 왼쪽만 그린다(나머지는 자동차에 가린다)
const WHEEL_FRAMES := 4                  # 바퀴살 60도를 네 장에 나눠 그렸다
const WHEEL_ADVANCE := 0.26              # 그림 한 장마다 도는 각도(라디안, 15도)

var big := false
var speed := 0.0                         # 지금 달리는 속도(화면 px/초). 0이면 서 있다
var heading := Vector2.DOWN              # 화면에서 바라보는 방향. 큰 그림은 처음에 오른쪽 앞을 본다
var tint := Color.TRANSPARENT            # 손님 자동차의 색. 투명이면 내 자동차 색
var look := {}                           # {"car", "color", "sticker", "wheel"}. 비었으면 지금 타는 자동차
var frames_seen := {}                    # 보여 준 그림 번호와 방향(테스트가 본다)
var ways_seen := {}

var face := Face.new()
var steer := 0.0                         # 앞바퀴를 꺾은 쪽(-1 왼쪽, 1 오른쪽). 서 있을 때만 보인다
var bare := false                        # 왼쪽 앞바퀴를 뺀 모습(바퀴 미션)
var _steer_left := 0.0
var _sprite := Sprite2D.new()
var _decor := Decor.new()
var _model := ""
var _motion := Motion.new()
var _time := 0.0
var _roll := 0.0
var _happy := 0.0
var _wow := 0.0
var _sheet := ""                         # 지금 붙인 그림(CELLS의 이름)
var _file := ""
var _size := 1.0
var _lift := 0.0                         # 점프 높이
var _jump: Tween
var form := 0.0                          # 웅크림(음수)과 쭉 폄(양수)의 비율. 바퀴는 땅에 붙어 있다
var sway := 0.0                          # 씻겨 줄 때처럼 기분 좋게 좌우로 흔들리는 세기(0~1). 두면 잦아든다
var trail := 0.0                         # 빨리 달릴 때 뒤에 남는 잔상의 세기(0~1)
var _forming: Tween
var _ghosts: Array[Sprite2D] = []
var _trail_look := ShaderMaterial.new()


func _init(use_big := false) -> void:
	big = use_big
	if big:
		heading = Iso.toward(FRONT_RIGHT)


func _ready() -> void:
	_sprite.material = face.material
	_sprite.add_child(_decor)
	add_child(_sprite)
	_repaint()
	GameState.changed.connect(_repaint)
	Idle.woke.connect(func() -> void:
		if big and face.mood == "sleepy":
			surprise(0.6))


func _process(delta: float) -> void:
	_time += delta
	if big:
		_motion.update(position, speed, delta, heading)
	_happy = maxf(0.0, _happy - delta)
	_wow = maxf(0.0, _wow - delta)
	sway = move_toward(sway, 0.0, delta * 1.4)
	var asleep := big and is_asleep()
	var bounce := 0.0
	var tilt := 0.0
	var squash := 1.0 + (sin(_time * 1.6) * 0.03 if asleep else sin(_time * 3.0) * 0.012)
	if speed > 0.0:
		bounce = absf(sin(_time * 11.0)) * (5.0 if big else 6.0)      # 큰 그림은 뛰는 대신 말랑하게 눌린다
		tilt = sin(_time * 11.0) * (0.012 if big else 0.025)
		squash = 1.0
		_roll += speed * delta / (52.0 if big else 18.0)       # 바퀴 반지름(px)
	_sprite.position.y = -bounce - _lift
	var way := Iso.facing(heading) if big else 0
	var flip := -1.0 if way > 4 else 1.0         # 왼쪽 방향은 오른쪽 그림을 뒤집는다
	_sprite.rotation = tilt + sin(_time * 7.0) * 0.03 * sway
	if not big:
		_sprite.frame = direction_frame(heading)
		_decor.turn = _sprite.frame * TAU / 16.0
	elif way not in [FRONT_RIGHT, 7]:
		_show_sheet("dir")
		var side := SIDES.find(way if flip > 0.0 else 8 - way)
		_sprite.frame = side + 4 * (int(_roll / WHEEL_ADVANCE / 2.0) % 2 if speed > 0.0 else 0)
		_decor.turn = SIDES[side] * TAU / 8.0
	elif bare:
		_show_sheet("bare")
	else:
		_show_sheet("big")
		_sprite.frame = int(_roll / WHEEL_ADVANCE) % WHEEL_FRAMES if speed > 0.0 else IDLE_FRAME
		if speed == 0.0 and steer != 0.0:
			_sprite.frame = STEER_LEFT + int(steer > 0.0)
	if big and _sheet != "dir":
		_decor.turn = TAU / 8.0
	_sprite.scale = Vector2(_size * flip, _size * squash)
	if big:
		_motion.pose(_sprite, flip if way % 4 != 0 else 0.0)
	_sprite.scale *= Vector2(1.0 - form * 0.6, 1.0 + form)
	_show_trail()
	_steer_left = maxf(0.0, _steer_left - delta)
	if _steer_left == 0.0 or speed > 0.0:
		steer = 0.0
	face.mood = mood()
	face.talking = is_mine() and Sound.talks("me")
	face.place(_sheet, CELLS[_sheet], _sprite.texture.get_size() / CELLS[_sheet], _decor.turn, _decor.unit, _decor.lift)
	face.update(delta, self, BIG_UNIT if big else MAP_UNIT, _motion.lean + tilt * 2.0, flip, speed > 0.0)
	ways_seen[way] = true
	frames_seen[_sprite.frame if _sheet in ["big", "map"] else _sheet + str(_sprite.frame)] = true
	_decor.roll = _roll
	_decor.steer = steer if _sheet == "big" else 0.0
	_decor.queue_redraw()
	queue_redraw()


func _draw() -> void:
	var fade := 1.0 - _lift / 160.0      # 뛰어오르면 그림자가 옅어진다
	var width := 175.0 if big else 58.0
	Glow.shadow(self, 8.0 if big else 4.0, width * fade, 1.0)
	_motion.draw(self, position, heading.normalized(), scale.x)
	if mood() == "sleepy":
		Idle.draw_zzz(self, Vector2(120, -270), _time)


## 화면 방향 → 16방향 그림 번호. 0은 화면 아래(앞모습)이고 오른쪽 방향으로 돈다.
static func direction_frame(direction: Vector2) -> int:
	return Iso.facing(direction, 16)


## 화면 밖에서 달려오거나 떠날 때. y를 주면 그쪽으로 비스듬히 달린다(마름모 변을 따라 달리려면 가로의 절반만큼)
func drive_to(x: float, seconds: float, y := INF) -> Tween:
	Sound.car(kind(), "drive")
	var goal := Vector2(x, position.y if y == INF else y)
	speed = maxf(200.0, position.distance_to(goal) / seconds)
	if y != INF:
		heading = goal - position
	var tween := create_tween()
	tween.tween_property(self, "position", goal, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		speed = 0.0
		if y != INF:
			face_us()
		Sound.car(kind(), "brake"))
	return tween


## 길을 따라 달린다(산책길에서 누른 자리로). 가는 방향으로 몸을 돌리고, 멈추면 얼굴이 보이게 앞쪽으로 돌아선다
func follow(route: Curve2D, seconds: float) -> Tween:
	Sound.car(kind(), "drive")
	var length := route.get_baked_length()
	speed = maxf(200.0, length / seconds)
	var tween := create_tween()
	tween.tween_method(func(at: float) -> void:
		position = route.sample_baked(at)
		var ahead := minf(at + 40.0, length)
		var way := route.sample_baked(ahead) - route.sample_baked(ahead - 40.0)
		if way.length() > 1.0:
			heading = way
	, 0.0, length, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		speed = 0.0
		Sound.car(kind(), "brake"))
	tween.tween_interval(0.12)
	tween.tween_callback(face_us)
	return tween


## 얼굴이 보이게 앞쪽 가까운 대각선으로 돌아선다
func face_us() -> void:
	var turned := heading
	heading = Iso.toward(7 if heading.x < -0.01 else FRONT_RIGHT)
	if absf(turned.angle_to(heading)) > 0.2:
		turn_wheels(signf(turned.angle_to(heading)))


## 선 채로 앞바퀴를 잠깐 꺾는다(-1 왼쪽, 1 오른쪽)
func turn_wheels(which: float, seconds: float = Face.Data.STEER_TIME) -> void:
	steer = which
	_steer_left = seconds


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
	return Idle.asleep and speed == 0.0 and is_mine()


## 기뻐서 폴짝 뛰고 빵빵
func cheer() -> void:
	_happy = 0.9
	Sound.car(kind(), "horn")
	_hop(70.0 if big else 30.0)


## 톡 누를 때마다 통통 튄다
func hop(height: float) -> void:
	_hop(height)


func _hop(height: float) -> void:
	if _jump:
		_jump.kill()
	_jump = create_tween()
	_jump.tween_property(self, "_lift", height, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_jump.tween_property(self, "_lift", 0.0, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	create_tween().tween_callback(_motion.press.bind(1.6)).set_delay(0.33)      # 처음 땅에 닿는 때


## 출발을 기다리며 몸을 낮춘다(anticipation). how_much는 0~1
func crouch(how_much: float, seconds := 0.25) -> void:
	_reform([[-Feel.CROUCH * how_much, seconds]])


## 웅크렸던 몸을 쭉 펴며 튀어 나간다(stretch)
func launch() -> void:
	_reform([[Feel.LAUNCH, 0.1], [-Feel.LAUNCH * 0.4, 0.16], [Feel.LAUNCH * 0.15, 0.14], [0.0, 0.14]])


## 말랑하게 한 번 출렁인다. how_much가 양수면 눌렸다 펴지고, 음수면 늘었다 눌린다
func wobble(how_much := 0.12) -> void:
	_reform([[-how_much, 0.09], [how_much * 0.6, 0.12], [-how_much * 0.25, 0.1], [0.0, 0.1]])


## 볼이 부풀었다 꺼진다
func puff_cheeks(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_method(_cheek, 0.0, Feel.CHEEK, seconds * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(_cheek, Feel.CHEEK, 0.0, seconds * 0.6).set_trans(Tween.TRANS_SINE)


func cheek() -> float:
	var now: Variant = face.sent("cheek")
	return now if now else 0.0


func _cheek(how_much: float) -> void:
	face.cheek(how_much)


## 새 스티커를 척 붙인다: 크게 나타나 눌리며 자리를 잡는다. 붙은 자리(이 자동차 기준)를 돌려준다
func slap_sticker() -> Vector2:
	var tween := create_tween()
	_decor.pop = Vector2(2.1, 2.1)
	for step: Array in [[Vector2(0.8, 0.8), 0.14], [Vector2(1.25, 0.85), 0.09], [Vector2(0.92, 1.12), 0.1], [Vector2.ONE, 0.12]]:
		tween.tween_property(_decor, "pop", step[0], step[1]).set_trans(Tween.TRANS_SINE)
	return _sprite.transform * _decor.sticker_spot()


## 몸의 한 점(모델 좌표: x 오른쪽, y 뒤, z 위)이 놓인 자리. 이 자동차와 같은 화면의 좌표. 멈춰서 앞을 볼 때 쓴다
func where(at: Vector3) -> Vector2:
	return transform * (_sprite.transform * _decor.spot(at))


## 입 앞. 간식을 받아먹는 자리
func mouth() -> Vector2:
	var at: Array = Face.SHAPES.data[kind()].mouth
	return where(Vector3(0, at[0] - 0.12, at[1] - 0.05))


## 왼쪽 옆면의 한 점에 붙은 판. 오른쪽이 앞, 아래가 아래이고 한 단위가 100. 이 안에 그리면 몸과 함께 움직인다
func panel(at: Vector3) -> Node2D:
	var on := Node2D.new()
	on.transform = _decor.plane(at) * Transform2D(0.0, Vector2(0.01, 0.01), 0.0, Vector2.ZERO)
	_decor.add_child(on)
	return on


## 왼쪽 앞바퀴를 바꾼다(바퀴 미션). picture가 null이면 바퀴를 뺀 모습
func set_near_wheel(picture: Texture2D) -> void:
	bare = picture == null
	_decor.near_front = picture
	_decor.near_hidden = picture == null


func _reform(steps: Array) -> void:
	if _forming:
		_forming.kill()
	_forming = create_tween()
	for step: Array in steps:
		_forming.tween_property(self, "form", step[0], step[1]).set_trans(Tween.TRANS_SINE)


## 잔상: 지금 모습을 옅게 뒤로 늘어놓는다. 천천히 달리면 그리지 않는다
func _show_trail() -> void:
	if trail <= 0.0:
		for ghost in _ghosts:
			ghost.hide()
		return
	while _ghosts.size() < Feel.TRAIL_FADE.size():
		var ghost := Sprite2D.new()
		_trail_look.shader = TRAIL
		_trail_look.set_shader_parameter("paint", Cars.paint(shown().color))
		ghost.material = _trail_look
		ghost.region_enabled = true
		add_child(ghost)
		move_child(ghost, 0)             # 먼 것일수록 뒤에
		_ghosts.append(ghost)
	for i in _ghosts.size():
		var ghost := _ghosts[i]
		ghost.show()
		ghost.texture = _sprite.texture
		var cell := _sprite.texture.get_size() / Vector2(_sprite.hframes, _sprite.vframes)
		var seen := Rect2(cell * TRAIL_PART.position, cell * TRAIL_PART.size)
		ghost.region_rect = Rect2(Vector2(_sprite.frame_coords) * cell + seen.position, seen.size)
		ghost.offset = _sprite.offset + seen.get_center() - cell / 2.0
		ghost.transform = _sprite.transform
		ghost.position.x -= Feel.TRAIL_STEP * (i + 1) * trail
		ghost.modulate.a = Feel.TRAIL_FADE[i] * trail


## 내가 타는 자동차인가(가게에 진열된 것이나 손님이 아니다)
func is_mine() -> bool:
	return look.is_empty() and tint.a == 0.0


## 소리를 고르는 자동차 종류
func kind() -> String:
	return shown().car


## 지금 보이는 모습
func shown() -> Dictionary:
	if tint.a > 0.0 and look.is_empty():      # 손님은 꾸미지 않은 승용차
		return Cars.PLAIN.merged({"car": Cars.FIRST_CAR})
	return GameState.look() if look.is_empty() else look


## 다른 모습으로 바꿔 보여 준다. 빈 사전이면 지금 타는 자동차로 돌아온다.
func wear(new_look: Dictionary) -> void:
	look = new_look
	_repaint()


func _repaint() -> void:
	var now := shown()
	if now.car != _model:
		_model = now.car
		_load_model()
	face.paint(tint if tint.a > 0.0 else Cars.paint(now.color))
	_trail_look.set_shader_parameter("paint", Cars.paint(now.color))
	_decor.wear(now)


## 그림판을 바꿔 끼운다: map(16방향), big(오른쪽 앞), dir(나머지 방향), bare(바퀴를 뺀 모습)
func _show_sheet(sheet: String) -> void:
	if sheet == _sheet:
		return
	_sheet = sheet
	_sprite.frame = 0
	_sprite.texture = load("res://assets/sprites/%s_%s.webp" % [_file, sheet])
	_sprite.hframes = int(CELLS[sheet].x)
	_sprite.vframes = int(CELLS[sheet].y)
	_fit()


func _load_model() -> void:
	_file = "car" if _model == Cars.FIRST_CAR else _model
	face.become(_model)
	_motion.body = face.self_kind.body
	_sheet = ""
	_show_sheet("big" if big else "map")


## 그림판마다 칸 크기가 달라서, 보이는 크기와 바퀴가 닿는 자리를 다시 맞춘다
func _fit() -> void:
	var shape: Dictionary = Cars.SHAPES.data[_model]
	var unit: float = _sprite.texture.get_width() / _sprite.hframes / (shape.view if big else shape.map_view)
	_size = (BIG_UNIT if big else MAP_UNIT) / unit
	_decor.shape = shape
	_decor.unit = unit
	_decor.lift = shape.lift if big else shape.map_lift
	_decor.elevation = deg_to_rad(World.LAYOUT.data.elevation)
	# 그림에서 바퀴가 닿는 땅은 가운데보다 아래다(렌더링 카메라의 높이와 각도에서 나온 값)
	_sprite.offset = Vector2(0, -_decor.lift * cos(_decor.elevation) * unit)
	_decor.base = _sprite.offset
	var cell: Vector2 = _sprite.texture.get_size() / CELLS[_sheet]
	face.dress("%s_%s" % [_file, _sheet], Rect2(_sprite.offset - cell / 2.0, cell))
