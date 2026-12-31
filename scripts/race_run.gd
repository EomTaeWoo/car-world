extends "res://scripts/race_track.gd"
## 달리기 두 가지(무지개 레이싱 mission_run, 씽씽 레이싱 mission_cup)의 공통: 셋 둘 하나 출발, 길 따라 방향 잡기, 위쪽 진행 막대, 손 그림, 결승선.

const Races := preload("res://data/race_data.gd")
const Cars := preload("res://data/car_data.gd")
const Iso := preload("res://scripts/iso.gd")
const SIGNAL := preload("res://assets/sprites/signal.webp")
const SignalRun := preload("res://scripts/mission_signal.gd")
const HAND := preload("res://assets/sprites/icon_press.svg")
const BAR_ART := preload("res://assets/sprites/race_bar.svg")
const BAR := Rect2(700, 178, 780, 40)
const GUIDE_AT := 190.0
const GUIDE_AWAY := -480.0
const PURSE := Vector2(1090, 92)         # 위쪽 가운데 세 칸(코인 주머니, 트로피)
const PURSE_GAP := 116.0

var started := false
var light := "red"

var _friend_at: Array[float] = []
var _friend_speed: Array[float] = []
var _fingers := {}                       # 버튼을 누르고 있는 손가락들
var _time := 0.0
var _idle := 0.0
var _count := ""                         # 출발 전 3, 2, 1
var _paper := Node2D.new()               # 손, 셋 둘 하나
var _frame := Node2D.new()               # 진행 막대의 틀. 한 번만 그린다
var _meter := Node2D.new()               # 막대와 그 위 세 칸. 바뀌었을 때만 다시 그린다
var _shown: Variant
var _pole := Sprite2D.new()              # 출발 신호등: 셋, 둘에 빨강, 하나에 노랑, 출발에 초록


func _build() -> void:
	super()
	_pole.texture = SIGNAL
	_pole.offset = Vector2(0, -327)
	_pole.scale = Vector2(0.62, 0.62)
	_pole.draw.connect(func() -> void: SignalRun.draw_lamp(_pole, light, _time))
	add_child(_pole)
	for part: Node2D in [_frame, _meter]:
		part.z_index = 8
		add_child(part)
	_frame.draw.connect(_draw_frame)
	_meter.draw.connect(_draw_meter)
	_paper.z_index = 8
	_paper.draw.connect(_draw_paper)
	add_child(_paper)


## 그림으로 하는 법을 알려 주고, 셋 둘 하나를 센 뒤 출발한다
func count_down(hint: Texture2D, words: String) -> void:
	button.pulse = false
	bubble.show_picture(say_at, hint, words, say_lean)
	await wait(1.3)
	for n: String in ["3", "2", "1"]:
		_count = n
		light = "yellow" if n == "1" else "red"
		car.crouch({"3": 0.4, "2": 0.7, "1": 1.0}[n])      # 셀수록 더 웅크린다
		Sound.speak({"3": "셋", "2": "둘", "1": "하나"}[n])
		Sound.play("beep")
		await wait(0.65)
	_count = "출발!"
	light = "green"
	Sound.speak(_count)
	Sound.layer("launch")
	car.launch()
	_kick_dust()
	started = true
	_go()
	await wait(0.8)
	_count = ""


func _kick_dust() -> void:
	sparks.spray("dust", car.position - Vector2(150, 10), 7, 30.0, Vector2(-260, 0))


## 자식이 채운다: 막 출발했을 때
func _go() -> void:
	pass


## 자식이 채운다: 이 값이 바뀌면 위쪽 표시를 다시 그린다
func _meter_now() -> Variant:
	return null


## 위쪽 표시와 출발 신호등. 자식의 _process가 끝에 부른다
func show_signs() -> void:
	_stand_pole()
	if _pole.visible:
		_pole.queue_redraw()
	var busy := _count != "" or _needs_hand()
	if busy or _paper.has_meta("drawn"):
		_paper.queue_redraw()
		if busy:
			_paper.set_meta("drawn", true)
		else:
			_paper.remove_meta("drawn")
	var now: Variant = _meter_now()
	if now != _shown:
		_shown = now
		_meter.queue_redraw()


func _stand_pole() -> void:
	_pole.position = Vector2(screen_x(560.0), 634)
	_pole.visible = place < 2400.0


## 길을 따라 방향을 잡아 준다(auto-steer): 내 자동차가 굽이를 따라 오르내리며 몸을 튼다.
## 안내자는 신나게 달리는 동안 화면 밖으로 물러났다가, 느려지거나 멈추면 곁으로 온다(화면이 덜 붐비고 가볍다)
func _steer(delta: float) -> void:
	car.position.y = LANES[1] + bend(place)
	car.rotation = slope(place)
	var beside := place + guide.position.x - HOME_X
	guide.position.y = 606.0 + bend(beside)
	guide.position.x = move_toward(guide.position.x, GUIDE_AWAY if velocity > 450.0 and not finished else GUIDE_AT, 420.0 * delta)
	guide.visible = guide.position.x > GUIDE_AWAY
	guide.set_process(guide.visible)
	guide.moving = velocity > 30.0 or guide.position.x < GUIDE_AT
	if guide.moving:
		guide.look_right()


## 결승선 바로 앞에서 시간이 느려지고, 넘으면 별과 폭죽
func watch_line() -> void:
	if place >= finish - Feel.SLOW_AHEAD:
		velocity = maxf(velocity, 620.0)         # 느리게 들어와도 결승선을 다 지나간다
		slow_motion()
	if place >= finish:
		finished = true
		Sound.layer("cross")
		sparks.spray("star", Vector2(car.position.x + 60.0, 560), 14, 80.0)
		Burst.fire(self, Vector2(car.position.x + 60.0, 420), 30)
		_cross()


func _cross() -> void:
	await wait(1.5)
	create_tween().tween_property(car, "rotation", 0.0, 0.2)
	party()


func _slot(i: int) -> Vector2:
	return PURSE + Vector2((i - 1) * PURSE_GAP, 0)


func _draw_paper() -> void:
	if _needs_hand():
		_draw_hand()
	if _count != "":
		var font := PictureBubble.FONT
		_paper.draw_string_outline(font, Vector2(460, 540), _count, HORIZONTAL_ALIGNMENT_CENTER, 1000, 260, 50, Color.WHITE)
		_paper.draw_string(font, Vector2(460, 540), _count, HORIZONTAL_ALIGNMENT_CENTER, 1000, 260, Color("f04a3c") if _count != "출발!" else Color("3fae4a"))


## 자식이 채운다: 손 그림이 필요한 때, 손과 위쪽 표시 그리기
func _needs_hand() -> bool:
	return false


func _draw_hand() -> void:
	pass


func _draw_frame() -> void:
	pass


func _draw_meter() -> void:
	pass


## 초록 막대가 차오르고, 색 점이 나아간다. dots는 [거리, 색, 반지름]
func draw_bar(dots: Array) -> void:
	var wide := maxf(BAR.size.y, BAR.size.x * clampf(place / finish, 0.0, 1.0))
	_part(_meter, Rect2(10, 202, wide, 40), Rect2(BAR.position, Vector2(wide, 40)))
	for dot: Array in dots:
		var at := BAR.position + Vector2(maxf(20.0, BAR.size.x * clampf(dot[0] / finish, 0.0, 1.0)), 20)
		for ring: Array in [[dot[2], Color.WHITE], [dot[2] * 0.75, dot[1]]]:
			_part(_meter, Rect2(3, 251, 94, 94), Rect2(at - Vector2(ring[0], ring[0]), Vector2(ring[0], ring[0]) * 2.0), ring[1])


## 위쪽 표시는 그림 한 장(race_bar)에서 잘라 그린다. 도형을 따로따로 그리는 것보다 훨씬 가볍다
func _part(on: Node2D, from: Rect2, to: Rect2, tint := Color.WHITE) -> void:
	on.draw_texture_rect_region(BAR_ART, to, Rect2(from.position * 1.5, from.size * 1.5), tint)
