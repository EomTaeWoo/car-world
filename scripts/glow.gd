extends Node2D
## 번지는 불빛(블룸): 빛나는 점마다 부드러운 원을 더해 그린다. 무대에 선 물건의 자식으로 붙여 앞뒤 순서를 함께 따른다.
## 원 하나가 큰 번짐과 밝은 심지로 이루어진다. 모든 불빛이 한 그림과 한 재질을 함께 써서 그리기 호출이 늘지 않는다.

const Data := preload("res://data/light_data.gd")

static var _soft: GradientTexture2D
static var _disc: GradientTexture2D
static var _shade: GradientTexture2D
static var _add: CanvasItemMaterial

var spots: Array = []                    # [자리, 반지름, 색(알파가 세기)]
var steady := false                      # true면 한 번만 그린다

var _time := randf() * 10.0


func _init(lights: Array = [], power := 1.0) -> void:
	material = adding()
	for l: Array in lights:
		spots.append([l[0], l[1], Color(Color(l[2]), l[3] * power)])


## 가운데가 밝고 가장자리로 갈수록 옅은 원
static func soft() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.18, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.62), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 128
		_soft.height = 128
	return _soft


## 테두리가 매끈한 동그라미. draw_circle은 하나마다 따로 그려지지만, 같은 그림을 쓰면 여럿이 한 번에 그려진다
static func disc() -> GradientTexture2D:
	if _disc == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.94, 1.0])
		g.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
		_disc = GradientTexture2D.new()
		_disc.gradient = g
		_disc.fill = GradientTexture2D.FILL_RADIAL
		_disc.fill_from = Vector2(0.5, 0.5)
		_disc.fill_to = Vector2(1.0, 0.5)
		_disc.width = 128
		_disc.height = 128
	return _disc


static func dot(on: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	on.draw_texture_rect(disc(), Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## 자동차 발밑의 그림자. 가운데가 짙고 가장자리로 갈수록 옅은 원 한 장이라, 겹쳐 그리는 것보다 가볍다
static func shade() -> GradientTexture2D:
	if _shade == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.62, 0.86, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
		_shade = GradientTexture2D.new()
		_shade.gradient = g
		_shade.fill = GradientTexture2D.FILL_RADIAL
		_shade.fill_from = Vector2(0.5, 0.5)
		_shade.fill_to = Vector2(1.0, 0.5)
		_shade.width = 128
		_shade.height = 128
	return _shade


static func shadow(on: CanvasItem, up: float, width: float, fade: float) -> void:
	on.draw_texture_rect(shade(), Rect2(-width, -up - width * 0.5, width * 2.0, width), false, Color(0.25, 0.2, 0.1, fade))


static func adding() -> CanvasItemMaterial:
	if _add == null:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _add


## 숨 쉬듯 천천히 변하는 밝기. 1을 넘지 않고, 1 - BREATH 아래로 내려가지 않는다
static func breath(time: float, i: int) -> float:
	return 1.0 - Data.BREATH * (0.5 + 0.5 * sin(time * 1.3 + i * 2.1))


func _process(delta: float) -> void:
	if steady:
		set_process(false)
	_time += delta
	queue_redraw()


func _draw() -> void:
	for i in spots.size():
		var r: float = spots[i][1]
		var color: Color = spots[i][2]
		color.a *= breath(_time, i)
		draw_texture_rect(soft(), Rect2(spots[i][0] - Vector2(r, r), Vector2(r, r) * 2.0), false, color)
