extends "res://scripts/mission.gd"
## 실제 순서대로 한 단계씩 하는 미션 공통. 할 일 자리에 동그라미와 손가락이 보이고, 누르면 그 일을 한다.
## 다른 곳을 눌러도 벌칙 없이 지금 할 일을 다시 알려 준다. 위에는 순서 그림이 있어 어디까지 했는지 보인다.
## 자식은 steps를 채우고 next()로 시작한다. 단계 하나는
##   id, icon(순서 그림), words(말), at(할 일 자리를 돌려주는 함수), do(누르면 하는 일. 다 했으면 true를 돌려준다),
##   ring(동그라미의 크기. 없으면 92), hand(false면 손가락을 보이지 않는다)

const HAND := preload("res://assets/sprites/icon_press.svg")
const CHECK := preload("res://assets/sprites/badge_check.svg")
const Face := preload("res://scripts/car_face.gd")
const Cars := preload("res://data/car_data.gd")
const ROW := Vector2(1255, 74)           # 순서 그림의 가운데
const ROW_STEP := 112.0

var steps: Array[Dictionary] = []
var step := -1                           # 지금 하는 단계
var busy := true                         # 움직이는 중이라 누르기를 받지 않는다
var pointing := true                     # 손가락으로 할 일 자리를 가리킨다
var strayed := 0                         # 다른 곳을 누른 횟수(테스트가 본다)
var order: Array[String] = []            # 한 차례대로(테스트가 본다)

var _clock := 0.0
var _still := 0.0
var _said := -10.0
var _over := Node2D.new()                # 순서 그림과 손가락


func _ready() -> void:
	super()
	_over.z_index = 12
	_over.draw.connect(_draw_over)
	add_child(_over)


func _process(delta: float) -> void:
	_clock += delta
	_still = 0.0 if busy else _still + delta
	if _still > Data.STEP_REMIND:
		_tell()
	_over.queue_redraw()


func now() -> Dictionary:
	return steps[step] if step >= 0 and step < steps.size() else {}


## 지금 할 일 자리
func spot() -> Vector2:
	return now().at.call()


## 다음 단계로. 다 했으면 끝낸다
func next() -> void:
	if step >= 0:
		order.append(steps[step].id)
	step += 1
	if step == steps.size():
		complete()
		return
	pointing = true
	busy = false
	_tell()


func _tell() -> void:
	_still = 0.0
	_said = _clock
	say(now().icon, now().words)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(_here(event.position))
		else:
			release()
	elif event.is_action("ui_accept") and not event.is_echo() and step >= 0 and step < steps.size():
		if event.is_pressed():
			press(spot())
		else:
			release()


## 화면 좌표 → 이 화면의 좌표
func _here(at: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * at


func press(at: Vector2) -> void:
	if busy or now().is_empty():
		return
	_still = 0.0
	if at.distance_to(spot()) > Data.STEP_REACH:
		_stray(at)
		return
	busy = true
	if await now().do.call():
		next()
	else:
		busy = false


## 자식이 채운다: 누르던 손을 뗐을 때
func release() -> void:
	pass


## 다른 곳을 눌렀다: 살짝 통 소리를 내고, 안내자가 지금 할 일을 다시 말한다
func _stray(at: Vector2) -> void:
	strayed += 1
	Sound.play("boing", 1.0, -6.0)
	sparks.spray("dust", at, 3, 20.0)
	guide.surprise()
	if _clock - _said > Data.STEP_QUIET:
		_tell()


func _draw_over() -> void:
	_draw_row()
	if busy or not pointing or now().is_empty():
		return
	var at := spot()
	var beat := sin(_clock * 5.0)
	var size: float = now().get("ring", 92.0) + beat * 9.0
	_over.draw_arc(at, size, 0.0, TAU, 64, Color(1, 1, 1, 0.95), 17.0, true)
	_over.draw_arc(at, size, 0.0, TAU, 64, Color("ff9f2e"), 9.0, true)
	if not now().get("hand", true):
		return
	var hand: Vector2 = at + Vector2(20.0 + beat * 7.0, 26.0 + beat * 12.0) + Vector2.ONE * (now().get("ring", 92.0) - 92.0) * 0.6
	_over.draw_texture_rect(HAND, Rect2(hand, Vector2(120, 120)), false)


## 순서 그림: 한 것은 초록 바탕에 체크, 지금 할 것은 크게
func _draw_row() -> void:
	var left := ROW.x - (steps.size() - 1) * ROW_STEP / 2.0
	for i in steps.size() - 1:
		var from := Vector2(left + i * ROW_STEP, ROW.y)
		_over.draw_line(from, from + Vector2(ROW_STEP, 0), Color("7fd067") if i < step else Color(1, 1, 1, 0.8), 12.0)
	for i in steps.size():
		var at := Vector2(left + i * ROW_STEP, ROW.y)
		var r := 54.0 + sin(_clock * 5.0) * 2.5 if i == step else 42.0
		_over.draw_circle(at, r + 5.0, Color(0.25, 0.2, 0.3, 0.14), true, -1.0, true)
		_over.draw_circle(at, r, Color("d9f5cd") if i < step else Color.WHITE, true, -1.0, true)
		if i == step:
			_over.draw_arc(at, r, 0.0, TAU, 40, Color("ff9f2e"), 7.0, true)
		var icon: Texture2D = steps[i].icon
		var wide := icon.get_size() * r * 1.36 / maxf(icon.get_width(), icon.get_height())
		_over.draw_texture_rect(icon, Rect2(at - wide / 2.0, wide), false, Color(1, 1, 1, 1.0 if i <= step else 0.5))
		if i < step:
			_over.draw_texture_rect(CHECK, Rect2(at + Vector2(8, 4), Vector2(42, 42)), false)


## 비스듬히 선 물건(왼쪽 옆과 앞이 보인다)의 한 점 → 화면에서 원점부터의 거리(모델 단위)
static func iso(at: Vector3) -> Vector2:
	return Face._project(at, TAU / 8.0, PI / 6.0)
