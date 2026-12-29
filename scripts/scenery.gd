extends Node2D
## 살아 있는 배경: 하늘과 흐르는 구름, 나는 새, 거리 그림, 그 앞에 날리는 꽃잎과 창문 불빛.
## 원점은 1920x1080 화면의 왼쪽 위. 자리는 모두 시간에서 계산해, 개수가 늘거나 쌓이지 않는다.

const Data := preload("res://data/scenery_data.gd")
const CLOUD := preload("res://assets/sprites/cloud.webp")
const BIRD := preload("res://assets/sprites/bird.webp")
const STAR := preload("res://assets/sprites/star.svg")
const VIEW := Rect2(-320, -180, 2560, 1440)      # 넓은 폰 화면까지 덮는 그림 크기
const HORIZON := 560.0

var place := "plain"
var _time := randf() * 20.0
var _spec: Dictionary
var _back := Node2D.new()
var _front := Node2D.new()
var _lights := Node2D.new()
var _glow := GradientTexture2D.new()
var _sky := GradientTexture2D.new()


## picture가 false면 하늘만(경주 트랙처럼 앞 그림이 따로 있을 때)
func _init(where: String, picture := true) -> void:
	place = where
	_spec = Data.PLACES[where]
	_sky.gradient = _shade(Color(_spec.sky[0]), Color(_spec.sky[1]))
	_sky.width = 4
	_sky.height = 128
	_sky.fill_to = Vector2(0, 1)
	_back.draw.connect(_draw_back)
	add_child(_back)
	if picture:
		var street := Sprite2D.new()
		street.texture = load("res://assets/sprites/street_%s.webp" % where)
		street.position = Vector2(960, 540)
		add_child(street)
	_glow.gradient = _shade(Color.WHITE, Color(1, 1, 1, 0))
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_front.draw.connect(_draw_front)
	add_child(_front)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_lights.material = add
	_lights.draw.connect(_draw_lights)
	add_child(_lights)


## 움직이는 그림의 수
func count() -> int:
	return _spec.get("clouds", 0) + _spec.get("birds", 0) + _spec.get("stars", 0) + _spec.get("drift", ["", 0])[1] + Data.LIGHTS.get(place, []).size()


func _process(delta: float) -> void:
	_time += delta
	_back.queue_redraw()
	_front.queue_redraw()
	_lights.queue_redraw()


func _draw_back() -> void:
	_back.draw_texture_rect(_sky, Rect2(VIEW.position, Vector2(VIEW.size.x, HORIZON - VIEW.position.y)), false)
	for i: int in _spec.get("stars", 0):         # 밤하늘 별이 깜박인다
		var at := Vector2(fposmod(i * 397.0, 2400.0) - 240.0, 20.0 + fposmod(i * 151.0, 330.0))
		_back.draw_texture_rect(STAR, Rect2(at, Vector2.ONE * (14.0 + i % 4 * 6.0)), false, Color(1, 1, 1, 0.45 + 0.45 * sin(_time * (1.2 + i % 5 * 0.4) + i * 2.0)))
	for i: int in _spec.get("clouds", 0):
		var far := 0.5 + fposmod(i * 0.37, 0.6)          # 멀수록 작고 느리다
		var wide := 440.0 * far
		var x := fposmod(i * 641.0 + _time * 26.0 * far, VIEW.size.x + wide) + VIEW.position.x - wide
		_back.draw_texture_rect(CLOUD, Rect2(x, 40.0 + fposmod(i * 113.0, 260.0) + sin(_time * 0.4 + i) * 6.0, wide, wide * 0.5625), false, Color(1, 1, 1, 0.92))
	birds(_back, _spec.get("birds", 0), _time, 150.0, 78.0)


## 새들이 물결치듯 날아 화면을 지나간다. 한 번 지나가면 잠시 쉬었다 온다.
static func birds(on: CanvasItem, many: int, time: float, top: float, how_big: float) -> void:
	for i in many:
		var x := fposmod(time * 120.0 + 700.0 - i * 105.0, 3600.0) - 400.0
		var y := top + absf(i - 1.0) * 46.0 + sin(time * 1.3 + i) * 22.0
		var frame := int(time * 9.0 + i * 1.7) % 4
		on.draw_texture_rect_region(BIRD, Rect2(x, y, how_big, how_big), Rect2(frame * 256, 0, 256, 256))


func _draw_front() -> void:
	if not _spec.has("drift"):
		return
	var kind: String = _spec.drift[0]
	var colors: Array = _spec.drift[2]
	for i: int in _spec.drift[1]:
		var color := Color(colors[i % colors.size()])
		var t := fposmod(_time * (0.055 + i % 4 * 0.012) + i * 0.618, 1.0)
		if kind == "glow":               # 반딧불
			var at := Vector2(fposmod(i * 311.0, 2200.0) - 140.0 + sin(_time * 0.5 + i) * 90.0, 560.0 + fposmod(i * 97.0, 260.0) + cos(_time * 0.7 + i * 2.0) * 50.0)
			var r := 24.0
			_front.draw_texture_rect(_glow, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(color, 0.5 + 0.45 * sin(_time * 2.2 + i * 1.9)))
			continue
		var at := Vector2(fposmod(i * 283.0, 2300.0) - 300.0 + t * 520.0 + sin(_time * 1.4 + i) * 40.0, -60.0 + t * 1080.0)
		var flip := cos(_time * (2.0 + i % 3) + i)       # 팔랑팔랑 뒤집힌다
		_front.draw_set_transform(at, _time * 0.8 + i, Vector2(1.0, 0.25 + 0.75 * absf(flip)))
		color.a = 0.95 * minf(1.0, (1.0 - t) * 6.0)
		if kind == "petal":
			_front.draw_circle(Vector2.ZERO, 11.0, color)
			_front.draw_circle(Vector2(9, 0), 7.0, color)
		else:
			_front.draw_rect(Rect2(-10, -7, 20, 14), color)
	_front.draw_set_transform(Vector2.ZERO)


func _draw_lights() -> void:
	var lights: Array = Data.LIGHTS.get(place, [])
	for i in lights.size():
		var r: float = lights[i][2] * (1.0 + 0.06 * sin(_time * 2.0 + i * 1.3))
		var color := Color(lights[i][3])
		color.a *= 0.75 + 0.25 * sin(_time * 1.7 + i * 2.1)
		_lights.draw_texture_rect(_glow, Rect2(Vector2(lights[i][0], lights[i][1]) - Vector2(r, r), Vector2(r, r) * 2.0), false, color)


static func _shade(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([from, to])
	return g
