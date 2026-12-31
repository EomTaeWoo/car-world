extends Node2D
## 짧은 영상: 큰 스크린에서 자동차들이 춤추고, 달리고, 별빛 아래에서 인사한다. 끝나거나 건너뛰면 `completed`.
## 스크린 안은 1920x1080 장면을 줄여서 보여 주고, 움직임은 모두 음악 박자(BEAT)에 맞춘다.

signal completed

const World := preload("res://data/world_data.gd")
const Snacks := preload("res://data/snack_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const Burst := preload("res://scripts/burst.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const TRACK := preload("res://assets/sprites/track.webp")
const Scenery := preload("res://scripts/scenery.gd")
const HILLS := preload("res://assets/sprites/track_hills.webp")
const DOT := preload("res://assets/sprites/dot.svg")
const SCREEN := Rect2(400, 165, 1120, 630)
const PERIOD := 2400.0
const FADE := 0.35
const CURTAIN := 1.5                     # 시작할 때 커튼이 열리는 시간(초)
const FOLDS := 7
const LIGHTS: Array[Color] = [Color("ff7fa6"), Color("5cb8ff"), Color("ffd93d"), Color("7ed957")]
const CAST: Array[String] = ["friend_bus", "friend_fire", "friend_police"]

var scene := -1                          # 지금 장면 번호
var done := false
var skip := PictureButton.new(preload("res://assets/sprites/icon_skip.svg"), Vector2(1660, 440), Vector2(190, 190))

var _time := 0.0                         # 지금 장면의 시간
var _music := 0.0                        # 다음 음악까지
var _fired := 0
var _stage := Control.new()              # 스크린 안(밖으로 나간 그림은 잘린다)
var _set: Node2D                         # 지금 장면의 무대
var _back: Array[Sprite2D] = []
var _actors: Array[Node2D] = []
var _homes: Array[Vector2] = []
var _front := Node2D.new()               # 조명, 음표, 글자, 어두워짐
var _crowd := Sprite2D.new()
var curtain := 0.0                       # 커튼이 열린 정도(0 닫힘, 1 열림)
var _drape := Node2D.new()


func _ready() -> void:
	add_child(Scenery.new("night"))
	var frame := Node2D.new()
	frame.draw.connect(_draw_frame.bind(frame))
	add_child(frame)
	_stage.position = SCREEN.position
	_stage.size = SCREEN.size
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_front.scale = Vector2.ONE * SCREEN.size.x / World.SIZE.x
	_front.draw.connect(_draw_front)
	_front.z_index = 16
	_stage.add_child(_front)
	_drape.draw.connect(_draw_curtain)
	add_child(_drape)
	_crowd.texture = preload("res://assets/sprites/audience.webp")
	_crowd.position = Vector2(960, 930)
	add_child(_crowd)
	skip.fill = Color("ffd93d")
	skip.margin = 42.0
	skip.pressed.connect(finish)
	add_child(skip)
	skip.grab_focus()
	Sound.layer("curtain")
	Sound.speak("영화가 시작돼요!")
	create_tween().tween_property(self, "curtain", 1.0, CURTAIN).set_delay(0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_next()


func _exit_tree() -> void:
	Sound.stop("movie")


func finish() -> void:
	if done:
		return
	done = true
	Sound.stop("movie")
	completed.emit()


func _next() -> void:
	scene += 1
	_time = 0.0
	_fired = 0
	if scene >= Snacks.MOVIE.size():
		finish()
		return
	if _set:
		_set.queue_free()
	_set = Node2D.new()
	_set.scale = _front.scale
	_stage.add_child(_set)
	_stage.move_child(_set, 0)
	_back.clear()
	_actors.clear()
	_homes.clear()
	match Snacks.MOVIE[scene].id:
		"dance":
			_set.add_child(Scenery.new("plain"))
			_cast([Vector2(330, 780), Vector2(1590, 780), Vector2(1190, 900), Vector2(740, 900)], 0.95)
		"race":
			var sky := ColorRect.new()
			sky.color = Color("9fdcfa")
			sky.size = World.SIZE
			sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_set.add_child(sky)
			_set.add_child(Scenery.new("race", false))
			for i in 6:                  # 언덕 세 장을 먼저 깔고 그 앞에 트랙 세 장
				_back.append(_paint(HILLS if i < 3 else TRACK, Vector2.ZERO))
			_cast([Vector2(1250, 722), Vector2(560, 770), Vector2(1330, 972), Vector2(800, 850)], 0.72)
			for actor in _actors:
				if actor is NpcCar:
					actor.look_right()
		"stars":
			_set.add_child(Scenery.new("night"))
			_cast([Vector2(320, 800), Vector2(1610, 800), Vector2(1190, 900), Vector2(740, 900)], 0.9)


func _paint(texture: Texture2D, at: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = texture
	s.centered = at != Vector2.ZERO
	s.position = at
	_set.add_child(s)
	return s


## 친구 자동차 셋과 내 자동차
func _cast(at: Array[Vector2], how_big: float) -> void:
	for i in at.size():
		var actor: Node2D
		if i < CAST.size():
			actor = NpcCar.new(CAST[i], at[i], how_big)
		else:
			actor = Car.new(true)
			actor.position = at[i]
			actor.scale = Vector2(how_big, how_big)
		_set.add_child(actor)
		_actors.append(actor)
		_homes.append(at[i])


func _process(delta: float) -> void:
	if done:
		return
	Idle.stay_awake()
	_music -= delta
	if _music <= 0.0:
		_music += Snacks.MUSIC_TIME
		Sound.play("movie")
	_time += delta
	var length: float = Snacks.MOVIE[scene].time
	if _time >= length:
		_next()
		return
	var beat := _time / Snacks.BEAT
	_crowd.position.y = 930.0 - absf(sin(beat * PI / 2.0)) * 12.0      # 구경하는 자동차들도 들썩인다
	match Snacks.MOVIE[scene].id:
		"dance":
			for i in _actors.size():
				var turn := beat + i % 2
				_actors[i].position = _homes[i] + Vector2(sin(turn * PI / 2.0) * 45.0, -absf(sin(beat * PI)) * (55.0 if int(beat) % 4 == 3 else 26.0))
				_actors[i].rotation = sin(turn * PI) * 0.1
				if int(beat) % 4 == 3:
					_actors[i].smile(0.2)
		"race":
			var place := _time * 1100.0
			for i in _back.size():
				var drift := place * (0.25 if i < 3 else 1.0)
				_back[i].position = Vector2(-fposmod(drift, PERIOD) + (i % 3) * PERIOD - 240.0, 80.0 if i < 3 else 0.0)
			for i in _actors.size():
				_actors[i].position = _homes[i] + Vector2(sin(_time * 0.9 + i * 1.7) * 230.0, 0)
				if _actors[i] is Car:
					_actors[i].speed = 1100.0
				else:
					_actors[i].moving = true
		"stars":
			for i in _actors.size():
				var wave := maxf(0.0, sin((beat - i * 0.5) * PI / 2.0))      # 차례로 폴짝
				_actors[i].position = _homes[i] - Vector2(0, wave * 90.0)
				_actors[i].smile(0.2)
			if _time > _fired * 1.0 + 0.5 and _time < length - 1.0:
				Burst.fire(_set, Vector2(400 + (_fired * 733) % 1200, 330), 22, 700.0)
				_fired += 1
	_front.queue_redraw()
	_drape.queue_redraw()


func _draw_frame(on: Node2D) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("2a3e9a")
	box.border_color = Color("22327f")
	box.set_border_width_all(12)
	box.set_corner_radius_all(56)
	box.corner_detail = 16
	on.draw_style_box(box, SCREEN.grow(48))
	on.draw_rect(SCREEN.grow(10), Color("d9dcee"))
	for i in 15:                         # 전구
		var x := SCREEN.position.x + SCREEN.size.x * i / 14.0
		for y: float in [SCREEN.position.y - 28.0, SCREEN.end.y + 28.0]:
			on.draw_circle(Vector2(x, y), 9.0, Color("ffe9a0"), true, -1.0, true)


## 붉은 커튼: 가운데에서 양옆으로 열리고, 열린 뒤에는 옆에 모여 하늘거린다
func _draw_curtain() -> void:
	var half := SCREEN.size.x / 2.0
	var wide := lerpf(half + 6.0, 92.0, curtain)
	var fold := wide / FOLDS
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for side: float in [-1.0, 1.0]:
		var edge := SCREEN.get_center().x + side * (half + 14.0)
		for i in FOLDS:
			for k in 2:                  # 주름 하나는 밝은 면과 어두운 면
				var first := points.size()
				for c: Vector2 in [Vector2(k, 0), Vector2(k + 1, 0), Vector2(k + 1, 1), Vector2(k, 1)]:
					var x := (i + c.x * 0.5) * fold
					var sway := sin(_time * 1.6 + (i + c.x * 0.5) * 0.8) * 5.0 * c.y * float(i + c.x * 0.5) / FOLDS
					points.append(Vector2(edge - side * (x + sway), SCREEN.position.y - 14.0 + c.y * (SCREEN.size.y + 28.0)))
					colors.append(Color("f0554a") if int(c.x) == 1 else Color("b52a2e"))
				order.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	RenderingServer.canvas_item_add_triangle_array(_drape.get_canvas_item(), order, points, colors)
	for i in 14:                         # 위에 늘어진 장식
		var x := SCREEN.position.x - 14.0 + (i + 0.5) * (SCREEN.size.x + 28.0) / 14.0
		_drape.draw_texture_rect(DOT, Rect2(x - 43.0, SCREEN.position.y - 53.0, 86, 86), false, Color("c93234") if i % 2 else Color("e0463f"))
	_drape.draw_rect(Rect2(SCREEN.position - Vector2(16, 60), Vector2(SCREEN.size.x + 32.0, 50.0)), Color("ffc93d"))


func _draw_front() -> void:
	var length: float = Snacks.MOVIE[scene].time if scene < Snacks.MOVIE.size() else 1.0
	var beat := _time / Snacks.BEAT
	match Snacks.MOVIE[mini(scene, Snacks.MOVIE.size() - 1)].id:
		"dance":
			for i in 4:                  # 흔들리는 무대 조명
				var top := Vector2(240 + i * 480, -20)
				var foot := top.x + sin(beat * PI / 4.0 + i) * 260.0
				_front.draw_colored_polygon(PackedVector2Array([top - Vector2(30, 0), top + Vector2(30, 0), Vector2(foot + 210, 1080), Vector2(foot - 210, 1080)]),
					Color(LIGHTS[(i + int(beat / 2.0)) % 4], 0.2))
			for i in 7:                  # 떠오르는 음표
				var t := fposmod(_time * 0.22 + i / 7.0, 1.0)
				_note(Vector2(180 + i * 260 + sin(t * 9.0 + i) * 40.0, 620.0 - t * 560.0), LIGHTS[i % 4], sin(t * PI))
		"stars":
			if _time > 1.5:
				var big := minf(1.0, (_time - 1.5) * 3.0)
				_front.draw_string_outline(FONT, Vector2(0, 330), "또 만나요!", HORIZONTAL_ALIGNMENT_CENTER, 1920, int(170 * big), 44, Color("2a3e9a"))
				_front.draw_string(FONT, Vector2(0, 330), "또 만나요!", HORIZONTAL_ALIGNMENT_CENTER, 1920, int(170 * big), Color("ffd93d"))
	var dark := maxf(1.0 - _time / FADE, 1.0 - (length - _time) / FADE)
	if dark > 0.0:
		_front.draw_rect(Rect2(-20, -20, 1960, 1120), Color(0.08, 0.1, 0.3, minf(1.0, dark)))


func _note(at: Vector2, color: Color, alpha: float) -> void:
	var c := Color(color, alpha)
	_front.draw_circle(at, 24.0, c, true, -1.0, true)
	_front.draw_line(at + Vector2(20, 0), at + Vector2(20, -90), c, 10.0, true)
	_front.draw_line(at + Vector2(18, -88), at + Vector2(52, -62), c, 14.0, true)
