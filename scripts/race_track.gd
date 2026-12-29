extends "res://scripts/mission.gd"
## 레이싱마을 게임 공통: 옆으로 흘러가는 트랙, 내 자동차와 친구들, 결승선.
## 위치는 트랙 위의 거리(px)로 다루고, 내 자동차가 늘 화면의 같은 자리에 오게 트랙을 민다.

const TRACK := preload("res://assets/sprites/track.webp")
const HILLS := preload("res://assets/sprites/track_hills.webp")
const GATE := preload("res://assets/sprites/gate.webp")
const PERIOD := 2400.0                   # 트랙 그림 한 장의 폭
const Scenery := preload("res://scripts/scenery.gd")
const Light := preload("res://data/light_data.gd")
const BLUR := preload("res://scripts/speed_blur.gdshader")
const HILL_DRIFT := 0.25                 # 먼 언덕은 천천히 흐른다
const HOME_X := 620.0                    # 화면에서 내 자동차 자리
const LANES: Array[float] = [722.0, 846.0, 972.0]
const OVERSCAN := 3000.0
const PICK := 0.72                       # 자동차 크기

var place := 0.0                         # 내 자동차가 달린 거리
var velocity := 0.0
var finish := 0.0                        # 결승선까지 거리
var finished := false
var car := Car.new(true)
var friends: Array[NpcCar] = []
var button := PictureButton.new(preload("res://assets/sprites/icon_next.svg"), Vector2(1560, 690), Vector2(310, 310))

var _tiles: Array[Sprite2D] = []
var _hills: Array[Sprite2D] = []
var _blur := ShaderMaterial.new()        # 달리는 동안 트랙과 언덕만 옆으로 흐리다. 자동차는 또렷하다
var _far_blur := ShaderMaterial.new()
var _gate := Sprite2D.new()
var _marks := Node2D.new()               # 도로 위 결승선 무늬


func _backdrop() -> void:
	add_child(Scenery.new("race", false))
	_blur.shader = BLUR
	_far_blur.shader = BLUR
	for i in 4:                          # 넓은 폰 화면도 다 덮는다
		_hills.append(_strip(HILLS, 80.0, _far_blur))
	for i in 4:
		_tiles.append(_strip(TRACK, 0.0, _blur))
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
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
	for i in _tiles.size():
		_tiles[i].position.x = -fposmod(place, PERIOD) + (i - 1) * PERIOD
		_hills[i].position.x = -fposmod(place * HILL_DRIFT, PERIOD) + (i - 1) * PERIOD
	_gate.position = Vector2(screen_x(finish), 652)
	_marks.position.x = screen_x(finish)
	var blur := blur_at(velocity)
	_blur.set_shader_parameter("length_px", blur)
	_far_blur.set_shader_parameter("length_px", blur * HILL_DRIFT)
	car.speed = velocity
	if velocity > 30.0:
		Sound.engine(car.kind(), clampf(velocity / 950.0, 0.0, 1.0))
	queue_redraw()


## 빠를수록 길어지는 흐림(px). 느리거나 서 있으면 0
static func blur_at(speed: float) -> float:
	return Light.BLUR_MOST * smoothstep(Light.BLUR_FROM, Light.BLUR_FULL, speed)


## 모두 결승선을 지났다: 순위 없이 다 같이 축하한다
func party() -> void:
	button.hide()
	bubble.dismiss()
	velocity = 0.0
	Sound.play("success")
	Burst.fire(self, Vector2(HOME_X, 560), 40)
	car.cheer()
	for friend in friends:
		friend.moving = false
		friend.cheer()
	await wait(1.1)
	complete()


func _strip(texture: Texture2D, top: float, blur: ShaderMaterial) -> Sprite2D:
	var s := Sprite2D.new()
	s.material = blur
	s.texture = texture
	s.centered = false
	s.position.y = top
	add_child(s)
	return s


func _draw() -> void:
	draw_rect(Rect2(-OVERSCAN, -OVERSCAN, World.SIZE.x + OVERSCAN * 2.0, OVERSCAN + 540.0), Color("9fdcfa"))
	draw_rect(Rect2(-OVERSCAN, 540, World.SIZE.x + OVERSCAN * 2.0, OVERSCAN), Color("8fd654"))


func _draw_marks() -> void:
	for i in 3:
		for j in 9:
			_marks.draw_rect(Rect2(-60 + i * 40, 664 + j * 40.6, 40, 40.6), Color("35333f") if (i + j) % 2 else Color.WHITE)
