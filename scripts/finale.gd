extends Node2D
## 마을 5개를 모두 했을 때의 축하: 폭죽, 친구 자동차들, 마을 다섯 곳의 도장, 지금까지 모은 별 스티커 개수.
## 한 번만 저절로 나온다. 노란 버튼이나 뒤로 가기로 월드맵에 간다.

signal finished

const World := preload("res://data/world_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const Burst := preload("res://scripts/burst.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const STAR := preload("res://assets/sprites/star.svg")
const CHECK := preload("res://assets/sprites/badge_check.svg")
const TITLE := "마을을 모두 돌았어요!"
const CAST := {"friend_bus": Vector2(270, 930), "friend_fire": Vector2(640, 890), "friend_police": Vector2(1290, 890), "guide": Vector2(1640, 930)}

var stamps := 0                          # 도장 찍힌 마을 수
var stars := 0                           # 세어 올라가는 별 개수
var next := PictureButton.new(preload("res://assets/sprites/icon_next.svg"), Vector2(1700, 480), Vector2(180, 180))
var car := Car.new(true)

var _time := 0.0
var _friends: Array[Node2D] = []
var _villages: Array[Texture2D] = []
var _paper := Node2D.new()


func _ready() -> void:
	GameState.see_finale()
	var street := Sprite2D.new()
	street.texture = preload("res://assets/sprites/street_plain.webp")
	street.position = World.SIZE / 2.0
	add_child(street)
	for v in World.VILLAGES:
		_villages.append(load("res://assets/sprites/village_%s.webp" % v.id))
	_paper.draw.connect(_draw_paper)
	add_child(_paper)
	for who: String in CAST:
		_friends.append(NpcCar.new(who, CAST[who], 0.85))
		add_child(_friends[-1])
	_friends[0].look_right()
	_friends[1].look_right()
	car.position = Vector2(960, 1000)
	car.scale = Vector2(1.05, 1.05)
	add_child(car)
	next.fill = Color("ffd93d")
	next.margin = 40.0
	next.pressed.connect(func() -> void: finished.emit())
	next.hide()
	add_child(next)
	Sound.play("success")
	Sound.speak(TITLE)
	_play()


func _play() -> void:
	await _wait(0.6)
	for i in World.VILLAGES.size():
		stamps += 1
		Sound.play("fit")
		Burst.fire(self, _stamp(i), 14, 520.0)
		await _wait(0.4)
	var all := GameState.stickers
	for i in mini(all, 20):              # 많이 모았어도 금방 센다
		stars = ceili(all * float(i + 1) / mini(all, 20))
		Sound.play("coin")
		await _wait(0.12)
	stars = all
	Sound.play("success")
	car.cheer()
	for friend in _friends:
		friend.cheer()
	next.show()
	next.pulse = true
	next.grab_focus()
	while true:                          # 화면을 떠날 때까지 폭죽
		Burst.fire(self, Vector2(randf_range(250, 1670), randf_range(260, 520)), 26, 800.0)
		car.smile(0.6)
		_friends.pick_random().smile(1.0)
		await _wait(0.75)


func _process(delta: float) -> void:
	Idle.stay_awake()
	_time += delta
	for i in _friends.size():            # 차례로 들썩들썩
		_friends[i].position.y = CAST.values()[i].y - maxf(0.0, sin(_time * 5.0 - i * 0.9)) * 38.0
	_paper.queue_redraw()


func _wait(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout


static func _stamp(i: int) -> Vector2:
	return Vector2(960 + (i - 2) * 235.0, 390)


func _draw_paper() -> void:
	_paper.draw_string_outline(FONT, Vector2(0, 252), TITLE, HORIZONTAL_ALIGNMENT_CENTER, 1920, 104, 34, Color.WHITE)
	_paper.draw_string(FONT, Vector2(0, 252), TITLE, HORIZONTAL_ALIGNMENT_CENTER, 1920, 104, Color("e8553c"))
	for i in _villages.size():
		var at := _stamp(i)
		_paper.draw_circle(at, 106.0, Color.WHITE, true, -1.0, true)
		_paper.draw_circle(at, 96.0, Color(World.VILLAGES[i].color, 0.28), true, -1.0, true)
		var shown := _villages[i].get_size() * 210.0 / _villages[i].get_width()
		_paper.draw_texture_rect(_villages[i], Rect2(at - shown / 2.0, shown), false)
		if i < stamps:
			_paper.draw_texture_rect(CHECK, Rect2(at + Vector2(28, -118), Vector2(90, 90)), false)
	if stamps == _villages.size():
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.set_corner_radius_all(70)
		box.corner_detail = 16
		_paper.draw_style_box(box, Rect2(785, 510, 350, 140))
		_paper.draw_texture_rect(STAR, Rect2(805, 515, 130, 130), false)
		_paper.draw_string(FONT, Vector2(935, 620), str(stars), HORIZONTAL_ALIGNMENT_CENTER, 180, 110, Color("4a4458"))
