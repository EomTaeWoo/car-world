extends "res://scripts/mission.gd"
## 레이싱마을 게임 공통: 옆으로 흘러가는 트랙, 내 자동차와 친구들, 결승선.
## 위치는 트랙 위의 거리(px)로 다루고, 내 자동차가 늘 화면의 같은 자리에 오게 트랙을 민다.

const TRACK := preload("res://assets/sprites/track.webp")
const HILLS := preload("res://assets/sprites/track_hills.webp")
const GATE := preload("res://assets/sprites/gate.webp")
const PERIOD := 2400.0                   # 트랙 그림 한 장의 폭
const Scenery := preload("res://scripts/scenery.gd")
const Light := preload("res://data/light_data.gd")
const Podium := preload("res://scripts/podium.gd")
const PODIUM_AT := Vector2(960, 930)
const BLUR := preload("res://scripts/speed_blur.gdshader")
const HILLS_SEEN := 410.0
const HILL_DRIFT := 0.25                 # 먼 언덕은 천천히 흐른다
const HOME_X := 620.0                    # 화면에서 내 자동차 자리
const LANES: Array[float] = [722.0, 846.0, 972.0]
const OVERSCAN := 3000.0
const PICK := 0.72                       # 자동차 크기

var place := 0.0                         # 내 자동차가 달린 거리
var velocity := 0.0
var finish := 0.0                        # 결승선까지 거리
var finished := false
var slowed := -1.0                       # 느린 순간이 시작된 뒤 흐른 진짜 시간(초). 아직이면 음수
var car := Car.new(true)
var friends: Array[NpcCar] = []
var button := PictureButton.new(preload("res://assets/sprites/icon_next.svg"), Vector2(1560, 690), Vector2(310, 310))

var _tiles: Array[Sprite2D] = []
var _hills: Array[Sprite2D] = []
var _blur := ShaderMaterial.new()        # 달리는 동안 트랙만 옆으로 흐리다. 자동차와 천천히 흐르는 먼 언덕은 또렷하다
var _gate := Sprite2D.new()
var _marks := Node2D.new()               # 도로 위 결승선 무늬
var _grid := Node2D.new()                # 도로 위 출발 그리드
var podium: Podium


func _backdrop() -> void:
	add_child(Scenery.new("race", false))
	_blur.shader = BLUR
	_blur.set_shader_parameter("streaks", preload("res://assets/sprites/track_blur.webp"))
	for i in 4:                          # 넓은 폰 화면도 다 덮는다
		_hills.append(_strip(HILLS, 80.0))
		_hills[i].region_enabled = true  # 트랙 뒤에 가려지는 아래쪽은 그리지 않는다
		_hills[i].region_rect = Rect2(0, 0, PERIOD, HILLS_SEEN)
	for i in 4:
		_tiles.append(_strip(TRACK, 0.0, _blur))
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_grid.draw.connect(_draw_grid)
	add_child(_grid)
	_gate.texture = GATE
	_gate.offset = Vector2(0, -346)
	_gate.scale = Vector2(0.9, 0.9)
	add_child(_gate)


func _build() -> void:
	guide.position = Vector2(190, 610)
	guide.scale = Vector2(0.55, 0.55)
	guide.look_right()
	say_at = Vector2(250, 455)
	say_lean = 190.0
	car.scale = Vector2(PICK, PICK)
	car.position = Vector2(HOME_X, LANES[1])
	car.z_index = 2
	add_child(car)
	button.fill = Color("5cc94a")
	button.margin = 70.0
	button.pulse = true
	button.silent = true
	button.z_index = 6
	button.button_down.connect(_push)    # 누르는 순간 바로 반응한다
	add_child(button)
	button.grab_focus()


## 자식이 채운다: 큰 버튼을 눌렀을 때
func _push() -> void:
	pass


func add_friend(who: String, lane: int) -> NpcCar:
	var friend := NpcCar.new(who, Vector2(HOME_X, LANES[lane]), PICK * 1.04)
	friend.look_right()
	friend.z_index = lane + 1
	add_child(friend)
	friends.append(friend)
	return friend


func screen_x(at: float) -> float:
	return HOME_X + at - place


## 트랙을 내 자동차 위치에 맞춘다. 자식의 _process가 끝에 부른다.
func scroll() -> void:
	_pace()
	for i in _tiles.size():
		_tiles[i].position.x = -fposmod(place, PERIOD) + (i - 1) * PERIOD
		_hills[i].position.x = -fposmod(place * HILL_DRIFT, PERIOD) + (i - 1) * PERIOD
	_gate.position = Vector2(screen_x(finish), 652)
	_marks.position.x = screen_x(finish)
	_grid.position.x = screen_x(0.0)
	_grid.visible = place < 1600.0
	if absf(_marks.position.x - 960.0) < 1500.0:
		_marks.queue_redraw()
	_blur.set_shader_parameter("amount", blur_at(velocity))
	car.speed = velocity
	car.trail = trail_at(velocity)
	if velocity > 30.0:
		Sound.engine(car.kind(), clampf(velocity / 950.0, 0.0, 1.0))
	queue_redraw()


## 빠를수록 배경이 흐려지는 정도. 느리거나 서 있으면 0
static func blur_at(speed: float) -> float:
	return Light.BLUR_MOST * smoothstep(Light.BLUR_FROM, Light.BLUR_FULL, speed)


## 잔상의 세기. 빨리 달릴 때만 보인다
static func trail_at(speed: float) -> float:
	return smoothstep(Feel.TRAIL_FROM, Feel.TRAIL_FULL, speed)


## 결승선에서 시간이 잠깐 느려진다. 진짜 시간 SLOW_TIME초 안에 부드럽게 돌아온다. 한 번만 한다
func slow_motion() -> void:
	if slowed < 0.0:
		slowed = 0.0
		Engine.time_scale = Feel.SLOW


func _pace() -> void:
	if slowed < 0.0 or slowed >= Feel.SLOW_TIME:
		return
	slowed += get_process_delta_time() / Engine.time_scale      # 느려진 시간을 진짜 시간으로 되돌려 잰다
	Engine.time_scale = lerpf(Feel.SLOW, 1.0, smoothstep(Feel.SLOW_TIME * 0.4, Feel.SLOW_TIME, slowed))


func _exit_tree() -> void:
	Engine.time_scale = 1.0              # 느린 순간에 나가도 다른 화면은 제 빠르기다


## 모두 결승선을 지났다: 순위 없이 다 같이 축하한다
func party() -> void:
	button.hide()
	bubble.dismiss()
	velocity = 0.0
	Sound.layer("party")
	sparks.spray("star", car.position - Vector2(0, 160), 12, 60.0)
	Burst.fire(self, Vector2(HOME_X, 560), 40)
	car.cheer()
	for friend in friends:
		friend.moving = false
		friend.cheer()
	await wait(0.6)
	await _climb()
	complete()


## 시상대가 올라오고 다 같이 올라선다. 내가 가운데
func _climb() -> void:
	podium = Podium.new()
	podium.position = PODIUM_AT + Vector2(0, 620)
	podium.z_index = 5
	add_child(podium)
	var team: Array[Node2D] = [car]
	team.append_array(friends)
	if team.size() < Podium.TOPS.size():
		team.append(guide)
	Sound.layer("lift_up")
	await create_tween().tween_property(podium, "position", PODIUM_AT, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).finished
	say_at = Vector2(330, 470)
	say(preload("res://assets/sprites/star.svg"), "모두 멋지게 달렸어요!")
	for i in team.size():
		var one := team[i]
		one.z_index = 7 if i == 0 else 6
		var from := one.position
		var to := PODIUM_AT + Podium.top(i)
		var big := one.scale
		create_tween().tween_method(func(t: float) -> void:
			one.position = from.lerp(to, t) - Vector2(0, sin(t * PI) * 170.0)
			one.scale = big.lerp(Vector2(0.66, 0.66), t)
		, 0.0, 1.0, 0.5).set_trans(Tween.TRANS_SINE)
		await wait(0.12)
	await wait(0.45)
	Sound.layer("land")
	for one in team:
		one.cheer()
	Burst.fire(self, PODIUM_AT - Vector2(0, 520), 40, 900.0)
	sparks.spray("star", PODIUM_AT - Vector2(0, 420), 12, 260.0)
	await wait(1.3)


func _strip(texture: Texture2D, top: float, blur: ShaderMaterial = null) -> Sprite2D:
	var s := Sprite2D.new()
	s.material = blur
	s.texture = texture
	s.centered = false
	s.position.y = top
	add_child(s)
	return s


func _draw() -> void:
	# 화면 밖까지 넓게 칠하되, 하늘·언덕·트랙 그림에 가려지는 가운데는 비워 둔다
	draw_rect(Rect2(-OVERSCAN, -OVERSCAN, World.SIZE.x + OVERSCAN * 2.0, OVERSCAN + Scenery.VIEW.position.y + 2.0), Color("9fdcfa"))
	draw_rect(Rect2(-OVERSCAN, World.SIZE.y - 2.0, World.SIZE.x + OVERSCAN * 2.0, OVERSCAN), Color("8fd654"))


func _draw_marks() -> void:
	for i in 3:
		for j in 9:
			_marks.draw_rect(Rect2(-60 + i * 40, 664 + j * 40.6, 40, 40.6), Color("35333f") if (i + j) % 2 else Color.WHITE)
	# 깃발을 흔들며 맞아 준다
	Podium.wave(_marks, Vector2(-190, 690), 300.0, Time.get_ticks_msec() / 1000.0, -1.0)


## 출발 그리드: 차선마다 어긋난 하얀 자리와 출발선
func _draw_grid() -> void:
	for i in LANES.size():
		var x := 210.0 + i * 26.0
		var y := LANES[i] + 6.0
		_grid.draw_polyline(PackedVector2Array([Vector2(x - 70, y - 52), Vector2(x, y - 52), Vector2(x, y + 44), Vector2(x - 70, y + 44)]), Color(1, 1, 1, 0.92), 10.0)
	_grid.draw_rect(Rect2(300, 664, 16, 366), Color(1, 1, 1, 0.92))
