extends RefCounted
## 자동차 얼굴: 앞유리의 눈(눈동자, 눈꺼풀, 눈썹)과 그릴의 입, 귀처럼 움직이는 옆거울과 낭창거리는 안테나.
## 그림을 표정마다 만들지 않고 셰이더(car_paint.gdshader)가 자동차 그림 위 정해진 자리(마스크)에만 그린다.
## 내 자동차와 친구 자동차가 함께 쓴다.

const Data := preload("res://data/face_data.gd")
const SHAPES := preload("res://data/car_shapes.json")
const World := preload("res://data/world_data.gd")
const TRIMS := preload("res://data/car_trims.json")
const SHADER := preload("res://scripts/car_paint.gdshader")

static var touched := Vector2.INF        # 아이가 마지막으로 누른 화면 자리와 때
static var touched_at := -100.0
static var clock := 0.0

var material := ShaderMaterial.new()
var talking := false
var mood := ""
var now := {}                            # 지금 표정의 수치(MOODS와 같은 이름). 테스트도 본다
var gaze := Vector2.ZERO                 # 눈동자가 쏠린 쪽(-1~1). 오른쪽과 위가 양수
var blink := 0.0                         # 0 뜸, 1 감음
var antenna := 0.0                       # 안테나가 휜 정도
var ears := 0.0                          # 옆거울이 들린 정도(-1~1)
var self_kind := {}

var _shape := {}
var _next_blink := randf_range(0.5, 3.0)
var _blink_left := 0.0
var _next_look := randf()
var _goal := Vector2.ZERO
var _time := randf() * 10.0
var _swing := 0.0
var _ear_swing := 0.0
var _placed := ""
var _sent := {}


func _init() -> void:
	material.shader = SHADER
	now = Data.MOODS[""].duplicate()


## 어떤 자동차의 얼굴인지. 등장인물은 정해진 차체 색을 쓴다
func become(id: String, sprite_paint := true) -> void:
	_shape = SHAPES.data[id]
	self_kind = Data.kind(id)
	_placed = ""
	_send("iris", self_kind.iris)
	_send("tinted", 1.0 if sprite_paint else 0.0)
	if Data.SKIN.has(id):
		_send("paint", Data.SKIN[id])


func paint(color: Color) -> void:
	_send("paint", color)


## 그림판을 바꿨을 때: 얼굴 자리 마스크와, 칸 안에서 자동차가 있는 부분. box는 칸이 놓이는 자리(px)
func dress(sheet: String, box: Rect2) -> void:
	material.set_shader_parameter("mask", load("res://assets/sprites/%s_mask.webp" % sheet))
	var seen: Array = TRIMS.data[sheet]
	_send("crop", Vector4(seen[0], seen[1], seen[2], seen[3]))
	_send("box", Vector4(box.position.x, box.position.y, box.size.x, box.size.y))


## 지금 그림 칸에서 눈과 입이 놓인 자리를 셰이더에 알려 준다. turn은 자동차가 돌아선 각도, unit은 모델 1단위의 px
func place(sheet: String, cells: Vector2, cell: Vector2, turn: float, unit: float, lift: float) -> void:
	var key := "%s %.3f" % [sheet, turn]
	if key == _placed:
		return
	_placed = key
	_send("cells", cells)
	var tilt := deg_to_rad(World.LAYOUT.data.elevation)
	var spot := func(v: Vector3) -> Vector2:      # 모델 좌표 → 칸 안 비율(0~1)
		return Vector2(0.5, 0.5) + _project(v - Vector3(0, 0, lift), turn, tilt) * unit / cell
	for part: String in ["eyes", "mouth"]:
		var at: Array = _shape[part]
		var back := deg_to_rad(at[2])
		var from: Vector2 = spot.call(Vector3(0, at[0], at[1]))
		var right: Vector2 = spot.call(Vector3(1, at[0], at[1])) - from
		var up: Vector2 = spot.call(Vector3(0, at[0] + sin(back), at[1] + cos(back))) - from
		var flat := Transform2D(right, up, from)
		var seen := right.cross(up) < -0.0004            # 뒤로 돌아서면 그리지 않는다
		var inverse := flat.affine_inverse() if seen else Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2(9, 9))
		_send(part + "_x", Vector3(inverse.x.x, inverse.y.x, inverse.origin.x))
		_send(part + "_y", Vector3(inverse.x.y, inverse.y.y, inverse.origin.y))
	_send("screen", Vector2(_shape.eyes[3], _shape.eyes[4]))
	_send("grille", Vector2(_shape.mouth[3], _shape.mouth[4]))
	var a: Array = _shape.antenna
	var foot: Vector2 = spot.call(Vector3(a[0], a[1], a[2]))
	var tip: Vector2 = spot.call(Vector3(a[0], a[1], a[2] + a[3]))
	_send("mast", Vector3(foot.x, foot.y, maxf(0.001, foot.y - tip.y)))
	var m: Array = _shape.mirror
	var left: Vector2 = spot.call(Vector3(-m[0], m[1], m[2]))
	var other: Vector2 = spot.call(Vector3(m[0], m[1], m[2]))
	_send("mirrors", Vector4(left.x, left.y, other.x, other.y))
	var c: Array = _shape.cheek
	left = spot.call(Vector3(-c[0], c[1], c[2]))
	other = spot.call(Vector3(c[0], c[1], c[2]))
	_send("cheeks", Vector4(left.x, left.y, other.x, other.y))
	_send("reach", unit / cell.x)
	_send("ear_size", 1.0 / pow(0.24 * unit / cell.x, 2.0))


static func _project(v: Vector3, turn: float, tilt: float) -> Vector2:
	var y := v.x * sin(turn) + v.y * cos(turn)
	return Vector2(v.x * cos(turn) - v.y * sin(turn), -(v.z * cos(tilt) + y * sin(tilt)))


## 매 프레임 부른다. on은 자동차, unit은 화면에서 모델 1단위의 px, push는 이번 프레임에 몸이 쏠린 정도, side는 그림을 뒤집었으면 -1
func update(delta: float, on: CanvasItem, unit: float, push: float, side := 1.0, ahead := false) -> void:
	_time += delta
	var goal: Dictionary = Data.MOODS[mood]
	var step := minf(1.0, delta * Data.MORPH)
	for key: String in now:
		now[key] = goal[key] if absf(goal[key] - now[key]) < 0.004 else lerpf(now[key], goal[key], step)      # 다 왔으면 더 보내지 않는다
	_blinking(delta)
	var spot := on.get_global_transform_with_canvas()
	_looking(delta, spot.origin, side, ahead)
	var shown := unit * spot.y.length() * on.get_viewport().get_final_transform().get_scale().y
	_send("dot_size", snappedf(clampf(1.6 / maxf(shown, 1.0), 0.004, 0.1), 0.001))
	# 안테나는 용수철처럼 흔들리고, 옆거울은 기쁘거나 놀라면 쫑긋, 졸리면 처진다
	_swing += (-push * 420.0 - antenna * 160.0 - _swing * 5.0) * minf(delta, 0.033)
	antenna = clampf(antenna + _swing * minf(delta, 0.033), -1.0, 1.0)
	var perk: float = {"happy": 0.9 + sin(_time * 14.0) * 0.35, "wow": 1.1, "sleepy": -0.8}.get(mood, sin(_time * 1.7) * 0.12)
	_ear_swing += ((perk - ears) * 260.0 - _ear_swing * 14.0) * minf(delta, 0.033)
	ears = clampf(ears + _ear_swing * minf(delta, 0.033), -1.5, 1.5)
	var smile: float = now.smile + self_kind.smile
	var open: float = now.open
	var ring: float = now["round"]
	var wide: float = now.wide
	if talking:                          # 말하는 동안 입 모양이 바뀐다
		var beat := _time * Data.TALK
		var from := Data.MOUTHS[posmod(hash(int(beat)), Data.MOUTHS.size())]
		var to := Data.MOUTHS[posmod(hash(int(beat) + 1), Data.MOUTHS.size())]
		var shape := from.lerp(to, smoothstep(0.2, 0.8, fmod(beat, 1.0)))
		wide = shape.x
		open = shape.y
		ring = shape.z
		smile *= 0.5
	var lid: float = lerpf(clampf(now.lid + self_kind.lid * (1.0 - now.cheek), -0.1, 1.0), 1.0, blink)
	_send("lids", Vector4(lid, now.cheek, now.eye * self_kind.eye, now.pupil))
	_send("look", gaze * Data.LOOK_FAR)
	_send("brow", Vector4(now.brow + self_kind.brow - blink * 0.02, now.slant + self_kind.slant, self_kind.raise, self_kind.thick))
	_send("lips", Vector4(wide, open, ring, smile))
	_send("extra", Vector2(self_kind.teeth, self_kind.tilt))
	_send("bend", snappedf(antenna * Data.ANTENNA, 0.002))
	_send("perk", snappedf(ears * Data.EARS, 0.002))


func _blinking(delta: float) -> void:
	_next_blink -= delta / self_kind.calm
	if _next_blink <= 0.0:
		_next_blink = randf_range(Data.BLINK_EVERY.x, Data.BLINK_EVERY.y)
		_blink_left = Data.BLINK
	_blink_left = maxf(0.0, _blink_left - delta)
	blink = sin(_blink_left / Data.BLINK * PI) if mood in ["", "wow"] else 0.0


## 아이가 막 누른 곳을 바라보고, 달릴 때는 앞을, 심심하면 여기저기를 본다
func _looking(delta: float, at: Vector2, side: float, ahead: bool) -> void:
	_next_look -= delta / self_kind.calm
	if clock - touched_at < Data.WATCH and touched != Vector2.INF:
		var way := (touched - at) / Vector2(620.0, 420.0)
		_goal = Vector2(way.x * side, -way.y).limit_length(1.0)
		_next_look = 0.8
	elif ahead:
		_goal = Vector2(0.55, 0.0)
	elif _next_look <= 0.0:
		_next_look = randf_range(Data.LOOK_EVERY.x, Data.LOOK_EVERY.y)
		_goal = Vector2.ZERO if randf() < 0.45 else Vector2(randf_range(-1.0, 1.0), randf_range(-0.5, 0.5))
	gaze = _goal if gaze.distance_to(_goal) < 0.01 else gaze.lerp(_goal, minf(1.0, delta * 12.0))


## 바뀐 값만 셰이더로 보낸다
func _send(what: String, value: Variant) -> void:
	if _sent.get(what) != value:
		_sent[what] = value
		material.set_shader_parameter(what, value)


## 만화풍의 굵은 윤곽선을 두른다(레이싱마을)
func outline() -> void:
	_send("ink", 1.0)


## 그림을 좌우로 뒤집어 쓰는지
func turned(flip: bool) -> void:
	_send("turned", -1.0 if flip else 1.0)


func cheek(how_much: float) -> void:
	_send("cheek", how_much)


func sent(what: String) -> Variant:
	return _sent.get(what)
