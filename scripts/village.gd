extends Node2D
## 마을 화면(임시). 단계 1부터 마을마다 미션 화면으로 바뀐다.
## 지금은 건물과 내 자동차, 저장을 눈으로 확인할 코인 하나만 있다.

signal coin_taken(from: Vector2)         # 화면 좌표

const World := preload("res://data/world_data.gd")
const Car := preload("res://scripts/car.gd")
const GROUND := 965.0                     # 자동차 바퀴가 닿는 길의 높이
const TRIAL_COINS := 1                   # 임시 코인. 단계 1에서 미션 보상으로 바꾼다

var village: Dictionary = World.VILLAGES[0]
var car := Car.new(true)
var coin := Button.new()

var _time := 0.0


func _ready() -> void:
	var street := Sprite2D.new()
	street.texture = load("res://assets/sprites/street_%s.webp" % village.id)
	street.position = World.SIZE / 2.0
	add_child(street)
	car.position = Vector2(-620, GROUND)
	add_child(car)
	_add_touch(car, Rect2(-210, -320, 420, 340), car.cheer)
	coin.icon = preload("res://assets/sprites/coin.svg")
	coin.flat = true
	coin.expand_icon = true
	coin.size = Vector2(170, 170)
	coin.position = Vector2(1330, 790)
	coin.pivot_offset = coin.size / 2.0
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		coin.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	coin.pressed.connect(_take_coin)
	add_child(coin)
	coin.grab_focus()
	car.speed = 900.0
	var tween := create_tween()
	tween.tween_property(car, "position:x", 700.0, 1.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void:
		car.speed = 0.0
		Sound.play("arrive"))


func _process(delta: float) -> void:
	_time += delta
	coin.scale = Vector2.ONE * (1.0 + sin(_time * 4.0) * 0.05)


func _take_coin() -> void:
	coin.hide()
	coin_taken.emit(coin.get_global_transform_with_canvas() * (coin.size / 2.0))
	Sound.play("coin")
	GameState.add_coins(TRIAL_COINS)


## 그림 위에 보이지 않는 누름 영역을 붙인다
static func _add_touch(parent: Node, rect: Rect2, action: Callable) -> void:
	var touch := Button.new()
	touch.flat = true
	touch.focus_mode = Control.FOCUS_NONE
	touch.position = rect.position
	touch.size = rect.size
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	touch.pressed.connect(action)
	parent.add_child(touch)
