extends Node2D
## 살아 있는 배경: 하늘과 흐르는 구름, 나는 새, 비스듬히 내려다본 땅, 그 위에 날리는 꽃잎과 창문 불빛.
## 산책길은 땅이 화면을 다 덮어서, 하늘 대신 구름 그림자가 땅 위로 지나간다. 건물과 나무는 furnish()가 무대에 세운다.
## 원점은 1920x1080 화면의 왼쪽 위. 자리는 모두 시간에서 계산해, 개수가 늘거나 쌓이지 않는다.

const Streets := preload("res://data/street_data.gd")
const Data := preload("res://data/scenery_data.gd")
const Iso := preload("res://scripts/iso.gd")
const CLOUD := preload("res://assets/sprites/cloud.webp")
const BIRD := preload("res://assets/sprites/bird.webp")
const STAR := preload("res://assets/sprites/star.svg")
const VIEW := Rect2(-320, -180, 2560, 1440)      # 넓은 폰 화면까지 덮는 그림 크기
const HORIZON := 560.0
const VILLAGE_BIG := 2.01                # 마을 그림의 판이 타일 여덟 장에 꼭 맞는 크기
const SHADES := 4                        # 산책길 위를 지나는 구름 그림자

static var pretend := ""                 # 테스트가 계절을 정할 때

var place := "plain"
var art := "street"
var _time := randf() * 20.0
var _spec: Dictionary
var _back := Node2D.new()
var _front := Node2D.new()
var _lights := Node2D.new()
var _glow := GradientTexture2D.new()
var _sky := GradientTexture2D.new()


## picture가 false면 하늘만(경주 트랙처럼 앞 그림이 따로 있을 때)
func _init(where: String, picture := true, view := "street") -> void:
	place = where
	art = view
	_spec = Data.PLACES[where].duplicate()
	var now: Dictionary = Data.SEASONS[season()]
	if _spec.get("drift", [""])[0] == "petal" and now.has("drift"):
		_spec.drift = now.drift
	_sky.gradient = _shade(Color(_spec.sky[0]), Color(_spec.sky[1]))
	_sky.width = 4
	_sky.height = 128
	_sky.fill_to = Vector2(0, 1)
	_back.draw.connect(_draw_back)
	add_child(_back)
	if picture:
		var street := Sprite2D.new()
		street.texture = load("res://assets/sprites/%s_%s.webp" % [art, where])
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


## 건물, 나무, 벤치처럼 서 있는 것을 무대(iso_stage.gd)에 세운다. 자동차와 함께 앞뒤 순서대로 그려진다.
static func furnish(stage: Node2D, where: String, view: String) -> void:
	var night := Color(0.62, 0.62, 0.85) if where in ["cinema", "night"] else Color.WHITE
	if view == "lane":
		for i in Streets.HOUSES.size():
			var house := _stand(load("res://assets/sprites/houses_%s.webp" % where), Iso.to_screen(Streets.HOUSES[i], view), 100.0, 1.45, 1.0)
			var picture: Sprite2D = house.get_child(0)
			picture.hframes = 3
			picture.frame = i
			stage.add_child(house)
	else:
		stage.add_child(_stand(load("res://assets/sprites/village_%s.webp" % where), Iso.to_screen(Vector2(-0.5, -0.5), "village"), 200.0, 0.8, VILLAGE_BIG))
	for p: Array in Streets.TREES[view] + Streets.PROPS[view].get(where, []):
		var shape: Dictionary = Streets.SHAPES.data[p[0]]
		var one := _stand(Streets.thing(p[0]), Iso.to_screen(p[1], "lane" if view == "lane" else "village"), shape.size[0] / shape.view, shape.lift, p[2])
		one.modulate = night
		stage.add_child(one)


## 바닥에 닿는 가운데가 원점인 그림 하나. unit은 모델 1단위의 그림 px, lift는 그림 가운데의 높이, big은 모델을 키우는 정도
static func _stand(texture: Texture2D, at: Vector2, unit: float, lift: float, big: float) -> Node2D:
	var spot := Node2D.new()
	spot.position = at
	var picture := Sprite2D.new()
	picture.texture = texture
	picture.scale = Vector2.ONE * Iso.UNIT * big / unit
	picture.offset = Vector2(0, -lift * cos(deg_to_rad(30.0)) * unit)
	spot.add_child(picture)
	return spot


## 지금 계절. 봄은 꽃잎, 여름은 초록 잎, 가을은 단풍, 겨울은 눈이 날린다
static func season() -> String:
	return pretend if pretend != "" else ["winter", "spring", "summer", "autumn"][Time.get_datetime_dict_from_system().month % 12 / 3]


func _my_lights() -> Array:
	return Data.LANE_LIGHTS[Data.PLACES[place].has("stars")] if art == "lane" else Data.LIGHTS.get(place, [])


## 움직이는 그림의 수
func count() -> int:
	if art == "lane":
		return (SHADES if _spec.get("clouds", 0) > 0 else 0) + _spec.get("drift", ["", 0])[1] + _my_lights().size()
	return _spec.get("clouds", 0) + _spec.get("birds", 0) + _spec.get("stars", 0) + _spec.get("drift", ["", 0])[1] + _my_lights().size()


func _process(delta: float) -> void:
	_time += delta
	_back.queue_redraw()
	_front.queue_redraw()
	_lights.queue_redraw()


func _draw_back() -> void:
	if art == "lane":
		return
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
	if art == "lane":
		for i in SHADES if _spec.get("clouds", 0) > 0 else 0:
			var wide := 460.0 + i * 70.0
			var x := fposmod(i * 760.0 + _time * 30.0, VIEW.size.x + wide) + VIEW.position.x - wide
			_front.draw_texture_rect(CLOUD, Rect2(x, 120.0 + i * 230.0, wide, wide * 0.4), false, Color(0.05, 0.2, 0.15, 0.1))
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
		if kind == "snow":
			_front.draw_circle(at, 6.0 + i % 3 * 3.0, Color(color, 0.85 * minf(1.0, (1.0 - t) * 6.0)))
			continue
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
	var lights := _my_lights()
	for i in lights.size():
		var at := Iso.to_screen(Vector2(lights[i][0], lights[i][1]), "lane" if art == "lane" else "village") - Vector2(0, lights[i][2])
		var r: float = lights[i][3] * (1.0 + 0.06 * sin(_time * 2.0 + i * 1.3))
		var color := Color(lights[i][4])
		color.a *= 0.75 + 0.25 * sin(_time * 1.7 + i * 2.1)
		_lights.draw_texture_rect(_glow, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, color)


static func _shade(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([from, to])
	return g
