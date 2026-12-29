extends Node2D
## 거리에 놓인, 누를 수 있는 그림 하나(주울 것, 꽃, 가로등, 덤불). 원점은 바닥 가운데.

signal tapped

const Village := preload("res://scripts/village.gd")
const LEAST := 150.0                     # 작은 것도 이만큼은 누를 수 있다(px)

var pulse := false                       # "이걸 눌러요" 하고 통통 튄다
var picture: Texture2D:
	set(value):
		picture = value
		queue_redraw()
var tall := 0.0

var foot := 0.0                          # 그림의 맨 아래에서 바닥 가운데까지(그림 높이에 대한 비율)
var _wide := 100.0
var _touch: Button
var _time := randf() * 3.0


func _init(with: Texture2D, at: Vector2, wide: float, stands := 0.0) -> void:
	picture = with
	position = at
	_wide = wide
	tall = wide * with.get_height() / with.get_width()
	foot = stands


func _ready() -> void:
	var reach := Vector2(maxf(LEAST, _wide), maxf(LEAST, tall))
	_touch = Village._add_touch(self, Rect2(-reach.x / 2.0, -tall * (0.5 - foot) - reach.y / 2.0, reach.x, reach.y), func() -> void: tapped.emit())


## 앞을 지나가는 친구 자동차에 가려도 눌리게, 누르는 자리만 맨 위로 올린다
func touch_above() -> void:
	var over := get_parent().get_parent()        # 무대는 앞뒤 순서를 계속 바꾸므로, 그 바깥에 붙인다
	_touch.reparent(over)
	over.move_child(_touch, get_parent().get_index() + 1)
	tree_exiting.connect(_touch.queue_free)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


## 살랑 흔들린다
func shake() -> void:
	var t := create_tween()
	for angle: float in [0.12, -0.12, 0.07, 0.0]:
		t.tween_property(self, "rotation", angle, 0.09).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, _wide * 0.36, Color(0.25, 0.2, 0.1, 0.16))
	var big := 1.0 + (absf(sin(_time * 4.0)) * 0.12 if pulse else 0.0)
	draw_set_transform(Vector2(0, -absf(sin(_time * 4.0)) * 16.0 if pulse else 0.0), 0.0, Vector2(big, big))
	draw_texture_rect(picture, Rect2(-_wide / 2.0, -tall * (1.0 - foot), _wide, tall), false)
	draw_set_transform(Vector2.ZERO)
