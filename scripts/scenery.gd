extends Node2D
## 살아 있는 배경: 하늘과 흐르는 구름, 나는 새, 비스듬히 내려다본 땅, 그 위에 날리는 꽃잎과 창문 불빛.
## 산책길은 땅이 화면을 다 덮어서, 하늘 대신 구름 그림자가 땅 위로 지나간다. 건물과 나무는 furnish()가 무대에 세운다.
## 마을마다 다른 시간대의 빛(data/light_data.gd): 땅과 물건의 색, 창문과 가로등의 번짐, 햇살 줄기, 전조등, 비와 웅덩이.
## 원점은 1920x1080 화면의 왼쪽 위. 자리는 모두 시간에서 계산해, 개수가 늘거나 쌓이지 않는다.

const Streets := preload("res://data/street_data.gd")
const Data := preload("res://data/scenery_data.gd")
const Iso := preload("res://scripts/iso.gd")
const Light := preload("res://data/light_data.gd")
const Glow := preload("res://scripts/glow.gd")
const Rays := preload("res://scripts/sun_rays.gd")
const Meadow := preload("res://scripts/meadow.gd")
const Puddles := preload("res://scripts/puddles.gd")
const Tracks := preload("res://scripts/tracks.gd")
const Splash := preload("res://scripts/splash.gd")
const SEASON := preload("res://scripts/season.gdshader")
const SEASON_ONCE := preload("res://scripts/season_once.gdshader")
const SOLID := preload("res://scripts/solid.gdshader")
const CarLights := preload("res://scripts/car_lights.gd")
const CLOUD := preload("res://assets/sprites/cloud.webp")
const BIRD := preload("res://assets/sprites/bird.webp")
const STAR := preload("res://assets/sprites/star.svg")
const VIEW := Rect2(-320, -180, 2560, 1440)      # 넓은 폰 화면까지 덮는 그림 크기
const TRIMS := preload("res://data/trims.json")
const HORIZON := 560.0
const SKY_TOP := 100.0                   # 마을 화면에서 이 위로는 하늘이 다 보일 수 있다
const SKY_SIDE := Vector2(900, 330)      # 그 아래에서 하늘이 보이는 양옆 모서리의 크기
const VILLAGE_BIG := 2.01                # 마을 그림의 판이 타일 여덟 장에 꼭 맞는 크기
const SHADES := 4                        # 산책길 위를 지나는 구름 그림자

static var pretend := ""                 # 테스트가 계절을 정할 때
static var pretend_rain := -1            # 테스트가 비를 정할 때(0 맑음, 1 비)

var sky_until := HORIZON                 # 하늘이 보이는 아래 끝
var place := "plain"
var art := "street"
var air: Node2D                           # 건물과 자동차보다 앞에 있는 빛과 날리는 것. 무대 다음에 화면에 넣는다
var meadow: Meadow
var puddles: Puddles
var tracks: Tracks
var splash: Splash
var rain := 0.0                          # 비가 그칠 때까지 남은 시간
var _light: Dictionary
var _street: Sprite2D
var _time := randf() * 20.0
var _spec: Dictionary
var _back := Node2D.new()
var _front := Node2D.new()
var _lights := Node2D.new()
var _sky := GradientTexture2D.new()


## picture가 false면 하늘만(경주 트랙처럼 앞 그림이 따로 있을 때)
func _init(where: String, picture := true, view := "street") -> void:
	place = where
	art = view
	_spec = Data.PLACES[where].duplicate()
	var now: Dictionary = Data.SEASONS[season()]
	_light = Light.air(where)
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
		street.modulate = Color(_light.tint)
		dress_once(street, 0.7, _light.time == "night")
		if art == "lane":
			street.material = solid()
		add_child(street)
		_street = street
	_front.draw.connect(_draw_front)
	add_child(_front)
	_lights.material = Glow.adding()
	_lights.draw.connect(_draw_lights)
	add_child(_lights)


## 건물, 나무, 벤치처럼 서 있는 것을 무대(iso_stage.gd)에 세운다. 자동차와 함께 앞뒤 순서대로 그려진다.
## 자동차와 건물 앞으로 지나가는 빛과 날씨는 air에 담아, 부른 쪽이 무대 다음에 화면에 넣는다.
func furnish(stage: Node2D) -> void:
	var where := place
	var view := art
	var scene := "lane" if view == "lane" else "village"
	var power: float = _light.lamps
	air = Node2D.new()
	stage.modulate = Color(_light.tint)
	if Light.MEADOW.has(where):
		meadow = Meadow.flowers(where, view, season() == "winter")
		meadow.modulate = Color(0.55, 0.58, 0.86) if _light.time == "night" else Color(_light.tint)
		_under(meadow)
		if season() == "winter":
			meadow.modulate = meadow.modulate.lerp(Color(0.95, 1.0, 1.0), 0.4)
	tracks = Tracks.new(stage, scene, season() == "winter")
	tracks.modulate = Color(0.6, 0.6, 0.85) if _light.time == "night" else Color.WHITE
	_under(tracks)
	var night := Color(0.62, 0.62, 0.85) if where in ["cinema", "night"] else Color.WHITE
	if view == "lane":
		for i in Streets.HOUSES.size():
			var house := _stand(load("res://assets/sprites/houses_%s.webp" % where), Iso.to_screen(Streets.HOUSES[i], view), 100.0, 1.45, 1.0, i, 3)
			if power > 0.0:
				var turn := deg_to_rad(-45.0 if i == 2 else 45.0)
				house.add_child(Glow.new(Light.HOUSE_LIGHTS.map(func(l: Array) -> Array: return _bulb(l, turn, Light.HOUSE_SCALE)), power))
			stage.add_child(house)
	else:
		var building := _stand(load("res://assets/sprites/village_%s.webp" % where), Iso.to_screen(Vector2(-0.5, -0.5), "village"), 200.0, 0.8, VILLAGE_BIG)
		dress_once(building.get_child(0), 0.4, false, where)
		building.add_child(Glow.new(Data.LIGHTS.get(where, []).map(func(l: Array) -> Array:
			var color := Color(l[4])
			return [Iso.to_screen(Vector2(l[0], l[1]), "village") - Vector2(0, l[2]) - building.position, l[3], Color(color, 1.0).to_html(false), color.a])))
		stage.add_child(building)
	for p: Array in Streets.TREES[view] + Streets.PROPS[view].get(where, []):
		var shape: Dictionary = Streets.SHAPES.data[p[0]]
		var one := _stand(Streets.thing(p[0]), Iso.to_screen(p[1], "lane" if view == "lane" else "village"), shape.size[0] / shape.view, shape.lift, p[2])
		one.modulate = night
		if p[0] in ["tree", "bush"]:
			dress(one.get_child(0))
		stage.add_child(one)
	var glints: Array = []               # 웅덩이에 비칠 불빛
	if where != "cinema" or view != "lane" or where in GameState.stories:      # 영화마을 산책길은 이야기에서 불을 켜 준다
		for spot: Vector2 in Light.LAMPS[view]:
			var shape: Dictionary = Streets.SHAPES.data.lamp
			var lamp := _stand(Streets.thing("lamp"), Iso.to_screen(spot, scene), shape.size[0] / shape.view, shape.lift, 1.0)
			if power > 0.0:
				lamp.add_child(Glow.new([_bulb(Light.LAMP_LIGHT, 0.0, 1.0)], power))
				glints.append([lamp.position, Color(Light.LAMP_LIGHT[4]) * power])
			stage.add_child(lamp)
	if view == "lane" and power > 0.0:
		for at: Vector2 in Streets.HOUSES:
			glints.append([Iso.to_screen(at), Color("ffd27a") * power])
	if _light.beams:
		stage.child_entered_tree.connect(_light_up)
		for one: Node in stage.get_children():
			_light_up(one)
	if rainy(where) and _spec.get("drift", [""])[0] != "snow":
		rain = Light.RAIN_SECONDS
	if _light.puddles or rain > 0.0:
		puddles = Puddles.new(Light.PUDDLES[view].map(func(p: Array) -> Array: return [Iso.to_screen(Vector2(p[0], p[1]), scene), float(p[2])]), Color("5b68c8") if _light.time == "night" else Color(_spec.sky[0]).lerp(Color("9fd8ff"), 0.6), glints)
		puddles.stage = stage
		_under(puddles)
	_move_front()
	if puddles:
		splash = Splash.new(puddles)
		air.add_child(splash)
	if _light.rays > 0:
		air.add_child(Rays.sky(_light.rays))
	var sun := Glow.new([[Vector2(1760, 60), 560.0, Color(Color(_light.sun), 1.0).to_html(false), Color(_light.sun).a]])
	sun.steady = true
	air.add_child(sun)


## 땅 그림 바로 위에 끼워 넣는다
func _under(what: Node) -> void:
	add_child(what)
	move_child(what, _lights.get_index() if _front.get_parent() != self else _front.get_index())


func _move_front() -> void:
	remove_child(_front)
	air.add_child(_front)


func _light_up(one: Node) -> void:
	if one.has_method("cheer") and one.get_children().all(func(n: Node) -> bool: return n.get_script() != CarLights):
		one.add_child.call_deferred(CarLights.new())


## 모델 좌표에 달린 전구 → 물건의 발밑에서 잰 화면 자리
static func _bulb(l: Array, turn: float, big: float) -> Array:
	var y: float = l[0] * sin(turn) + l[1] * cos(turn)
	return [Vector2(l[0] * cos(turn) - l[1] * sin(turn), -(l[2] * cos(deg_to_rad(30.0)) + y * Iso.DEPTH)) * Iso.UNIT * big, l[3], l[4], l[5]]


## 오늘 이 마을에 비가 오는가. 마을마다 다른 날에 온다
static func rainy(where: String) -> bool:
	if where in Light.DRY:
		return false
	if pretend_rain >= 0:
		return pretend_rain == 1
	var every: int = Light.RAIN_EVERY[season()]
	return every > 0 and (int(Time.get_unix_time_from_system() / 86400.0) + Data.PLACES.keys().find(where)) % every == 0




## 바닥에 닿는 가운데가 원점인 그림 하나. 그림이 parts칸이면 part번째 칸. 비어 있는 둘레는 그리지 않는다(data/trims.json). unit은 모델 1단위의 그림 px, lift는 그림 가운데의 높이, big은 모델을 키우는 정도
static func _stand(texture: Texture2D, at: Vector2, unit: float, lift: float, big: float, part := 0, parts := 1) -> Node2D:
	var spot := Node2D.new()
	spot.position = at
	var picture := Sprite2D.new()
	picture.texture = texture
	picture.scale = Vector2.ONE * Iso.UNIT * big / unit
	picture.offset = Vector2(0, -lift * cos(deg_to_rad(30.0)) * unit)
	var trims: Array = TRIMS.data.get(texture.resource_path.get_file().get_basename(), [])
	if not trims.is_empty():
		var r: Array = trims[part]
		var cell := Vector2(texture.get_width() / float(parts), texture.get_height())
		picture.region_enabled = true
		picture.region_rect = Rect2(r[0], r[1], r[2], r[3])
		picture.offset += picture.region_rect.get_center() - Vector2((part + 0.5) * cell.x, cell.y / 2.0)
	spot.add_child(picture)
	return spot


## 계절 옷의 번호(season.gdshaderinc): 0 그대로, 1 겨울, 2 가을
static func dressing() -> int:
	return {"winter": 1, "autumn": 2}.get(season(), 0)


## 계절 옷을 입힌다: 겨울에는 눈이 쌓이고 가을에는 물이 든다. 봄과 여름은 그림 그대로다
static func dress(picture: CanvasItem, road := 0.0, dark := false, where := "") -> void:
	if dressing() > 0:
		picture.material = _season_paint(SEASON, road, dark, where)


## 큰 그림은 계절 옷을 처음에 한 번만 입혀 두고 그 결과를 쓴다. 매번 계산하지 않아서 봄·여름과 똑같이 가볍다
static func dress_once(picture: Sprite2D, road := 0.0, dark := false, where := "") -> void:
	if dressing() == 0:
		return
	var room := SubViewport.new()
	room.size = picture.texture.get_size()
	room.transparent_bg = true
	room.disable_3d = true
	room.render_target_update_mode = SubViewport.UPDATE_ONCE
	var once := Sprite2D.new()
	once.centered = false
	once.texture = picture.texture
	once.material = _season_paint(SEASON_ONCE, road, dark, where)
	room.add_child(once)
	picture.add_child(room)
	picture.texture = room.get_texture()


static func solid() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SOLID
	return m


static func _season_paint(shader: Shader, road: float, dark: bool, where: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("season", dressing())
	m.set_shader_parameter("road", road)
	m.set_shader_parameter("light", 0.3 if dark else 0.62)
	theme_guard(m, where)
	return m


## 공부마을은 대표색이 초록이라, 건물의 짙은 초록은 바꾸지 않고 밝은 풀밭만 바꾼다
static func theme_guard(m: ShaderMaterial, where: String) -> void:
	if where == "study":
		m.set_shader_parameter("leaf", 0.0)
		m.set_shader_parameter("light", 0.82)


## 지금 계절. 봄은 꽃잎, 여름은 초록 잎, 가을은 단풍, 겨울은 눈이 날린다
static func season() -> String:
	return pretend if pretend != "" else ["winter", "spring", "summer", "autumn"][Time.get_datetime_dict_from_system().month % 12 / 3]


func _my_lights() -> Array:
	return Data.LANE_LIGHTS if art == "lane" and _light.lamps > 0.0 else []


## 움직이는 그림의 수
func count() -> int:
	var falls: int = Light.RAIN_DROPS if rain > 0.0 else _spec.get("drift", ["", 0])[1]
	falls += Splash.MOST if splash else 0
	if art == "lane":
		return (SHADES if _spec.get("clouds", 0) > 0 else 0) + falls + _my_lights().size()
	return _spec.get("clouds", 0) + _spec.get("birds", 0) + _spec.get("stars", 0) + falls + _my_lights().size()


func _process(delta: float) -> void:
	_time += delta
	if rain > 0.0:
		rain = maxf(0.0, rain - delta)
		if not _light.puddles:           # 비가 오는 동안 웅덩이가 차오른다
			puddles.fill = clampf(1.0 - rain / Light.RAIN_SECONDS, 0.0, 0.8) / 0.8
		puddles.raining = rain > 0.0
	_back.queue_redraw()
	_front.queue_redraw()
	_lights.queue_redraw()


func _draw_back() -> void:
	if art == "lane":
		return
	var high := HORIZON - VIEW.position.y
	if _street == null:                  # 하늘을 가리는 그림이 있으면(레이싱 트랙의 언덕) 그 위까지만
		_sky_part(Rect2(VIEW.position, Vector2(VIEW.size.x, minf(high, sky_until - VIEW.position.y))))
	else:                                # 마을에서는 땅 너머로 보이는 곳만: 맨 위 전체와 그 아래 양옆 모서리
		_sky_part(Rect2(VIEW.position, Vector2(VIEW.size.x, SKY_TOP - VIEW.position.y)))
		_sky_part(Rect2(VIEW.position.x, SKY_TOP, SKY_SIDE.x, SKY_SIDE.y))
		_sky_part(Rect2(VIEW.end.x - SKY_SIDE.x, SKY_TOP, SKY_SIDE.x, SKY_SIDE.y))
	for i: int in _spec.get("stars", 0):         # 밤하늘 별이 깜박인다
		var at := Vector2(fposmod(i * 397.0, 2400.0) - 240.0, 20.0 + fposmod(i * 151.0, 330.0))
		_back.draw_texture_rect(STAR, Rect2(at, Vector2.ONE * (14.0 + i % 4 * 6.0)), false, Color(1, 1, 1, 0.45 + 0.45 * sin(_time * (1.2 + i % 5 * 0.4) + i * 2.0)))
	for i: int in _spec.get("clouds", 0):
		var far := 0.5 + fposmod(i * 0.37, 0.6)          # 멀수록 작고 느리다
		var wide := 440.0 * far
		var x := fposmod(i * 641.0 + _time * 26.0 * far, VIEW.size.x + wide) + VIEW.position.x - wide
		_back.draw_texture_rect(CLOUD, Rect2(x, 40.0 + fposmod(i * 113.0, 260.0) + sin(_time * 0.4 + i) * 6.0, wide, wide * 0.5625), false, Color(1, 1, 1, 0.92))
	birds(_back, _spec.get("birds", 0), _time, 150.0, 78.0)


func _sky_part(where: Rect2) -> void:
	var k := _sky.height / (HORIZON - VIEW.position.y)
	_back.draw_texture_rect_region(_sky, where, Rect2(0, (where.position.y - VIEW.position.y) * k, _sky.width, where.size.y * k))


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
	if rain > 0.0:
		_draw_rain()
		return
	if not _spec.has("drift"):
		return
	var kind: String = _spec.drift[0]
	var colors: Array = _spec.drift[2]
	for i: int in _spec.drift[1]:
		var color := Color(colors[i % colors.size()])
		var t := fposmod(_time * (0.055 + i % 4 * 0.012) + i * 0.618, 1.0)
		if kind == "glow":               # 반딧불
			var at := Vector2(fposmod(i * 311.0, 2200.0) - 140.0 + sin(_time * 0.5 + i) * 90.0, 560.0 + fposmod(i * 97.0, 260.0) + cos(_time * 0.7 + i * 2.0) * 50.0)
			var r := 34.0
			_front.draw_texture_rect(Glow.soft(), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(color, 0.5 + 0.45 * sin(_time * 2.2 + i * 1.9)))
			continue
		var at := Vector2(fposmod(i * 283.0, 2300.0) - 300.0 + t * 520.0 + sin(_time * 1.4 + i) * 40.0, -60.0 + t * 1080.0)
		if kind == "snow":
			var r := (13.0 + i % 3 * 7.0)        # 가까운 눈송이일수록 크고 빠르며, 가장자리가 부드럽다
			_front.draw_texture_rect(Glow.soft(), Rect2(at - Vector2(r, r) * 1.5, Vector2(r, r) * 3.0), false, Color(color, minf(1.0, (1.0 - t) * 6.0)))
			Glow.dot(_front, at, r * 0.42, Color(color, 0.9 * minf(1.0, (1.0 - t) * 6.0)))
			continue
		var flip := cos(_time * (2.0 + i % 3) + i)       # 팔랑팔랑 뒤집힌다
		_front.draw_set_transform(at, _time * 0.8 + i, Vector2(1.0, 0.25 + 0.75 * absf(flip)))
		color.a = 0.95 * minf(1.0, (1.0 - t) * 6.0)
		if kind == "petal":
			Glow.dot(_front, Vector2.ZERO, 11.0, color)
			Glow.dot(_front, Vector2(9, 0), 7.0, color)
			Glow.dot(_front, Vector2(-3, -3), 4.5, Color(1, 1, 1, color.a * 0.45))
		else:
			_front.draw_rect(Rect2(-10, -7, 20, 14), color)
	_front.draw_set_transform(Vector2.ZERO)


## 빗줄기와, 땅에 닿아 튀는 물방울. 그칠 때가 되면 옅어진다
func _draw_rain() -> void:
	var fade := minf(1.0, rain / 3.0)
	for i in Light.RAIN_DROPS:
		var speed := 1.25 + i % 4 * 0.16
		var t := fposmod(_time * speed + i * 0.618, 1.0)
		var turn := floorf(_time * speed + i * 0.618)
		var land := Vector2(fposmod(i * 419.0 + turn * 733.0, 2300.0) - 190.0, 330.0 + fposmod(i * 257.0 + turn * 311.0, 700.0))
		if t < 0.82:
			var at := land - Vector2(-90.0, 640.0) * (1.0 - t / 0.82)
			_front.draw_line(at, at - Vector2(-12.0, 84.0), Color(0.88, 0.96, 1.0, 0.8 * fade), 6.0)
		else:
			var s := (t - 0.82) / 0.18
			_front.draw_set_transform(land, 0.0, Vector2(1.0, 0.5))
			_front.draw_arc(Vector2.ZERO, 10.0 + 30.0 * s, 0.0, TAU, 14, Color(0.95, 0.99, 1.0, 0.9 * (1.0 - s) * fade), 6.0)
			_front.draw_set_transform(Vector2.ZERO)


func _draw_lights() -> void:
	var lights := _my_lights()
	for i in lights.size():
		var at := Iso.to_screen(Vector2(lights[i][0], lights[i][1]), "lane" if art == "lane" else "village") - Vector2(0, lights[i][2])
		var r: float = lights[i][3] * 1.35
		var color := Color(lights[i][4])
		color.a *= Glow.breath(_time, i)
		_lights.draw_texture_rect(Glow.soft(), Rect2(at - Vector2(r, r * 0.5), Vector2(r * 2.0, r)), false, color)


static func _shade(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([from, to])
	return g
