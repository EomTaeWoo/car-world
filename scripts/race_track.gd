extends "res://scripts/mission.gd"
## 레이싱마을 게임 공통: 옆으로 흘러가는 풀밭과 그 위의 굽은 길, 내 자동차와 친구들, 결승선.
## 길은 띠 그림(track_road)을 세로로 잘게 나눠 굽이(bend)만큼 위아래로 밀어 그린다.
## 위치는 트랙 위의 거리(px)로 다루고, 내 자동차가 늘 화면의 같은 자리에 오게 트랙을 민다.

const TRACK := preload("res://assets/sprites/track.webp")
const HILLS := preload("res://assets/sprites/track_hills.webp")
const GATE := preload("res://assets/sprites/gate.webp")
const PERIOD := 2400.0                   # 트랙 그림 한 장의 폭
const COPIES := 3                        # 이어 붙이는 장수
const ROAD := preload("res://assets/sprites/track_road.webp")
const ROAD_TOP := 596.0                  # 곧은 길에서 띠 그림의 위쪽 끝
const ROAD_FAR := 638.0                  # 아스팔트의 위와 아래 끝
const ROAD_NEAR := 1018.0
const SLICE := 120.0                     # 길 띠를 나누는 폭
const PIECE := 1200.0                    # 길 띠 한 토막의 길이
const ROAD_SPARE := Vector2(1600, 3400)  # 출발선 앞과 결승선 너머로 더 만들어 두는 길이
const SEEN := Vector2(-480, 2400)        # 넓은 폰 화면까지 덮는 가로 범위
const PROPS := Rect2(0, 60, PERIOD, 372)                            # 풀밭 그림 가운데 하늘이 비치는 위쪽(나무, 관중석)
## 아래는 [위, 아래, 위가 굽이를 따르는지, 아래가 따르는지]. 빈틈없는 풀밭은 길에 가려지지 않는 곳까지만 그린다
const GRASS := [[432.0, 640.0, 0.0, 1.0], [1012.0, 1080.0, 1.0, 0.0]]
## 길 띠의 줄. 둥근 연석의 끝만 뒤와 섞고, 무늬 없는 아스팔트는 그림을 읽지 않고 단색으로 그려 가볍다
const KERB := [[0.0, 41.0, 1.0, 1.0], [420.0, 440.0, 1.0, 1.0]]
const LINED := [[41.0, 92.0, 1.0, 1.0], [148.0, 180.0, 1.0, 1.0], [272.0, 308.0, 1.0, 1.0], [370.0, 420.0, 1.0, 1.0]]
const PLAIN := [[92.0, 148.0, 1.0, 1.0], [180.0, 272.0, 1.0, 1.0], [308.0, 370.0, 1.0, 1.0]]
const PLAIN_COLOR := Color8(151, 152, 200)
const MOST_TILT := 0.2                   # 굽이를 따라 자동차가 기우는 상한(라디안)
const Scenery := preload("res://scripts/scenery.gd")
const Light := preload("res://data/light_data.gd")
const Podium := preload("res://scripts/podium.gd")
const PODIUM_AT := Vector2(960, 930)
const BLUR := preload("res://scripts/speed_blur.gdshader")
const BLUR_SOLID := preload("res://scripts/speed_blur_solid.gdshader")
const HILLS_AT := 80.0
const HILLS_FULL := 256.0                # 먼 언덕 그림에서 이 아래로는 하늘이 비치지 않는다
const HILLS_SEEN := 360.0
const HILL_DRIFT := 0.25                 # 먼 언덕은 천천히 흐른다
const HOME_X := 620.0                    # 화면에서 내 자동차 자리
const LANES: Array[float] = [716.0, 842.0, 976.0]
const OVERSCAN := 3000.0
const PICK := 0.78                       # 자동차 크기

var place := 0.0                         # 내 자동차가 달린 거리
var velocity := 0.0
var finish := 0.0                        # 결승선까지 거리
var finished := false
var slowed := -1.0                       # 느린 순간이 시작된 뒤 흐른 진짜 시간(초). 아직이면 음수
var car := Car.new(true)
var friends: Array[NpcCar] = []
var button := PictureButton.new(preload("res://assets/sprites/icon_next.svg"), Vector2(1500, 650), Vector2(380, 380))

var _tiles: Array[Sprite2D] = []
var _hills: Array[Sprite2D] = []
var _ground := Node2D.new()              # 굽은 길과 풀밭의 토막들. 달리면 통째로 민다
var _solid: ShaderMaterial
var _blurs: Array[ShaderMaterial] = []    # 풀밭의 위쪽, 풀밭, 연석, 아스팔트
var _blur := ShaderMaterial.new()        # 달리는 동안 트랙만 옆으로 흐리다. 자동차와 천천히 흐르는 먼 언덕은 또렷하다
var _gate := Sprite2D.new()
var _marks := Node2D.new()               # 도로 위 결승선 무늬
var _grid := Node2D.new()                # 도로 위 출발 그리드
var podium: Podium
var engine_top := 950.0                  # 엔진 소리가 가장 높아지는 빠르기
var party_words := "모두 멋지게 달렸어요!"
var prizes: Array[int] = []              # 겨루기에서 시상대의 자리마다 받는 트로피 개수
var _blurred := 0.0
var _tap_at := -1
var _tap_touch := false


func _backdrop() -> void:
	var sky := Scenery.new("race", false)
	sky.sky_until = HILLS_AT + HILLS_FULL + 2.0
	add_child(sky)
	var solid := ShaderMaterial.new()
	solid.shader = preload("res://scripts/solid.gdshader")
	for i in COPIES:                     # 넓은 폰 화면도 다 덮는다
		for part: Rect2 in [Rect2(0, 0, PERIOD, HILLS_FULL), Rect2(0, HILLS_FULL, PERIOD, HILLS_SEEN - HILLS_FULL)]:
			var hill := _strip(HILLS, HILLS_AT + part.position.y, solid if part.position.y > 0.0 else null)
			hill.region_enabled = true   # 트랙 뒤에 가려지는 아래쪽은 그리지 않는다
			hill.region_rect = part
			_hills.append(hill)
	var streaks := preload("res://assets/sprites/track_blur.webp")
	var road_streaks := preload("res://assets/sprites/track_road_blur.webp")
	for look: Array in [[_blur, BLUR, streaks], [ShaderMaterial.new(), BLUR_SOLID, streaks], [ShaderMaterial.new(), BLUR, road_streaks], [ShaderMaterial.new(), BLUR_SOLID, road_streaks]]:
		look[0].shader = look[1]
		look[0].set_shader_parameter("streaks", look[2])
		look[0].set_shader_parameter("amount", 0.0)
		_blurs.append(look[0])
	for i in COPIES:
		var tile := _strip(TRACK, PROPS.position.y, _blurs[0])
		tile.region_enabled = true
		tile.region_rect = PROPS
		_tiles.append(tile)
	_solid = solid
	add_child(_ground)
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
	button.button_up.connect(_release)
	car.face.outline()
	guide.face.outline()
	add_child(button)
	button.grab_focus()


## 자식이 채운다: 큰 버튼을 눌렀을 때
func _push() -> void:
	pass


## 톡톡 누르는 게임: 한 번의 터치는 마우스로도 들어온다(emulate_mouse_from_touch). 같은 프레임에 다른 쪽에서 이미 셌으면 거짓.
## 터치를 따로 보는 덕분에 두 손가락으로 번갈아 눌러도 모두 센다
func is_new_tap(by_touch: bool) -> bool:
	var now := Engine.get_process_frames()
	var same := by_touch != _tap_touch and now == _tap_at
	_tap_touch = by_touch
	_tap_at = now
	return not same


func is_on_button(event: InputEvent) -> bool:
	return event is InputEventScreenTouch and event.pressed and button.visible and Rect2(button.position, button.size).has_point(make_input_local(event).position)


## 자식이 채운다: 누르던 손을 뗐을 때
func _release() -> void:
	pass


## 자식이 채운다: 이 거리에서 길이 위아래로 벗어난 정도(px). 곧은 길은 0
func bend(_at: float) -> float:
	return 0.0


## 이 거리에서 길이 기운 각도. 자동차가 이만큼 몸을 튼다
func slope(at: float) -> float:
	return clampf(atan2(bend(at + 40.0) - bend(at - 40.0), 80.0), -MOST_TILT, MOST_TILT)


func add_friend(who: String, lane: int) -> NpcCar:
	var friend := NpcCar.new(who, Vector2(HOME_X, LANES[lane]), PICK * 1.04)
	friend.look_right()
	friend.face.outline()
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
	for i in _hills.size():
		_hills[i].position.x = -fposmod(place * HILL_DRIFT, PERIOD) + (i / 2 - 1) * PERIOD
	_gate.position = Vector2(screen_x(finish), 640)
	_marks.position.x = screen_x(finish)
	_grid.position.x = screen_x(0.0)
	_grid.visible = place < 1600.0
	if absf(_marks.position.x - 960.0) < 1500.0:
		_marks.queue_redraw()
	var blur := snappedf(blur_at(velocity), 0.01)
	if blur != _blurred:                 # 바뀌었을 때만 보낸다
		_blurred = blur
		for look in _blurs:
			look.set_shader_parameter("amount", blur)
	if _ground.get_child_count() == 0:
		_lay_ground()
	_ground.position.x = screen_x(0.0)
	car.speed = velocity
	car.trail = trail_at(velocity)
	if velocity > 30.0:
		Sound.engine(car.kind(), clampf(velocity / engine_top, 0.0, 1.0))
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


## 모두 결승선을 지났다: 다 같이 축하한다
func party() -> void:
	button.hide()
	bubble.dismiss()
	velocity = 0.0
	Sound.layer("party")
	sparks.spray("star", car.position - Vector2(0, 160), 12, 60.0)
	Burst.fire(self, Vector2(car.position.x, 560), 40)
	car.cheer()
	for friend in friends:
		friend.moving = false
		friend.cheer()
	await wait(0.6)
	await _climb()
	await _show_result()
	complete()


## 자식이 채운다: 시상대 다음, 보상을 받기 전에 보여 줄 것
func _show_result() -> void:
	pass


## 시상대에 서는 차례: 가운데, 왼쪽, 오른쪽. 겨루지 않는 게임에서는 내가 가운데
func _team() -> Array[Node2D]:
	var team: Array[Node2D] = [car]
	team.append_array(friends)
	if team.size() < Podium.TOPS.size():
		team.append(guide)
	return team


## 시상대가 올라오고 다 같이 올라선다
func _climb() -> void:
	podium = Podium.new()
	podium.position = PODIUM_AT + Vector2(0, 620)
	podium.z_index = 5
	add_child(podium)
	var team := _team()
	Sound.layer("lift_up")
	await create_tween().tween_property(podium, "position", PODIUM_AT, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).finished
	say_at = Vector2(330, 470)
	say(preload("res://assets/sprites/star.svg"), party_words)
	for i in team.size():
		var one := team[i]
		one.z_index = 7 if i == 0 else 6
		one.show()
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
	_give_prizes()
	Burst.fire(self, PODIUM_AT - Vector2(0, 520), 40, 900.0)
	sparks.spray("star", PODIUM_AT - Vector2(0, 420), 12, 260.0)
	await wait(1.3 if prizes.is_empty() else 2.2)      # 트로피를 볼 시간을 더 준다


## 시상대에 선 모두의 머리 위에 트로피가 자리마다 정해진 개수만큼 톡톡 나타난다
func _give_prizes() -> void:
	for i in prizes.size():
		for n in prizes[i]:
			var cup := Sprite2D.new()
			cup.texture = preload("res://assets/sprites/race_cups.svg")
			cup.region_enabled = true
			cup.region_rect = Rect2(300, 0, 150, 150)
			cup.position = PODIUM_AT + Podium.top(i) + Vector2((n - (prizes[i] - 1) / 2.0) * 92.0, -295.0)
			cup.scale = Vector2.ZERO
			cup.z_index = 8
			add_child(cup)
			var pop := create_tween()
			pop.tween_interval(0.15 + n * 0.18)
			pop.tween_callback(Sound.play.bind("plop", 1.0 + n * 0.15))
			pop.tween_property(cup, "scale", Vector2(0.62, 0.62), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 길과 풀밭의 띠를 굽이에 맞춰 출발선 앞부터 결승선 너머까지 토막으로 한 번만 만들어 둔다. 화면 밖의 토막은 고도가 그리지 않는다
func _lay_ground() -> void:
	var high := float(ROAD.get_height())
	for look: Array in [[_blurs[1], GRASS, TRACK, float(TRACK.get_height()), 0.0], [_solid, PLAIN, null, high, ROAD_TOP], [_blurs[3], LINED, ROAD, high, ROAD_TOP], [_blurs[2], KERB, ROAD, high, ROAD_TOP]]:
		var from := -ROAD_SPARE.x
		while from < finish + ROAD_SPARE.y:
			var piece := Node2D.new()
			piece.material = look[0]
			piece.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
			piece.position.x = from
			piece.draw.connect(_draw_bands.bind(piece, look[1], look[2], look[3], look[4]))
			_ground.add_child(piece)
			from += PIECE


## bands는 [그림에서의 위, 아래, 위가 굽이를 따르는지, 아래가 따르는지]. top은 그림이 놓이는 높이
func _draw_bands(on: Node2D, bands: Array, picture: Texture2D, high: float, top: float) -> void:
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var order := PackedInt32Array()
	for band: Array in bands:
		for i in int(PIECE / SLICE) + 1:
			var x := i * SLICE
			var shift := bend(on.position.x + x)
			var k := points.size()
			for side in 2:
				var y: float = top + band[side] + shift * band[2 + side]
				points.append(Vector2(x, y))
				uvs.append(Vector2((on.position.x + x + HOME_X) / PERIOD, (y if bands == GRASS else band[side]) / high))      # 풀밭 무늬는 굽지 않는다
			if i > 0:
				order.append_array([k - 2, k, k + 1, k - 2, k + 1, k - 1])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), order, points, PackedColorArray([Color.WHITE if picture else PLAIN_COLOR]), uvs, PackedInt32Array(), PackedFloat32Array(), picture.get_rid() if picture else RID())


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
	draw_rect(Rect2(-OVERSCAN, World.SIZE.y - 2.0, World.SIZE.x + OVERSCAN * 2.0, OVERSCAN), Color("9af551"))


func _draw_marks() -> void:
	var size := (ROAD_NEAR - ROAD_FAR - 36.0) / 7.0
	for i in 3:
		for j in 7:
			_marks.draw_rect(Rect2(-75 + i * size, ROAD_FAR + 18.0 + j * size, size, size), Color("4a3a52") if (i + j) % 2 else Color.WHITE)
	# 깃발을 흔들며 맞아 준다
	Podium.wave(_marks, Vector2(-190, 640), 300.0, Time.get_ticks_msec() / 1000.0, -1.0)


## 출발 그리드: 차선마다 어긋난 하얀 자리와 출발선
func _draw_grid() -> void:
	for i in LANES.size():
		var x := 230.0
		var y := LANES[i] + 6.0
		_grid.draw_polyline(PackedVector2Array([Vector2(x - 70, y - 52), Vector2(x, y - 52), Vector2(x, y + 44), Vector2(x - 70, y + 44)]), Color(1, 1, 1, 0.92), 10.0)
	_grid.draw_rect(Rect2(296, ROAD_FAR + 18.0, 20, ROAD_NEAR - ROAD_FAR - 36.0), Color(1, 1, 1, 0.92))
