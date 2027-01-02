extends Node
## 안드로이드 앱 아이콘과 플레이 스토어 그림(store/*.png)을 게임의 자동차로 찍는다. 화면이 필요하다:
##   xvfb-run godot --path . --rendering-driver opengl3 res://tools/art/bake_store.tscn
## 적응형 아이콘은 전경과 배경이 따로이고, 폰마다 다른 모양으로 잘린다. 전경은 가운데 지름 264px 원 안에 둔다(432px 가운데).

const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const Cars := preload("res://data/car_data.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const OUT := "res://store/"
const SKY := """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d 432" width="%d" height="%d" preserveAspectRatio="xMidYMid slice">
<defs><linearGradient id="a" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3fb4ec"/><stop offset=".72" stop-color="#a9e6f7"/></linearGradient>
<linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8ddb5c"/><stop offset="1" stop-color="#4fae3f"/></linearGradient></defs>
<rect width="%d" height="432" fill="url(#a)"/>%s</svg>"""
const HILLS := """<path d="M-20 300Q90 222 216 268T460 246V432H-20Z" fill="#b7ea8a"/><path d="M-20 322Q120 268 250 300T460 290V432H-20Z" fill="url(#b)"/>"""
const WIDE := """<g fill="#fff" opacity=".92"><ellipse cx="470" cy="76" rx="56" ry="17"/><circle cx="452" cy="62" r="22"/><circle cx="484" cy="58" r="27"/><ellipse cx="846" cy="96" rx="44" ry="13"/><circle cx="836" cy="84" r="18"/><circle cx="858" cy="82" r="20"/></g>
<path d="M-20 300Q200 190 420 262T920 226V432H-20Z" fill="#b7ea8a"/><path d="M-20 330Q240 262 500 304T920 286V432H-20Z" fill="url(#b)"/>"""


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var car := await _car(1024)
	# 적응형 아이콘
	var front := Image.create_empty(432, 432, false, Image.FORMAT_RGBA8)
	_paste(front, car, Vector2(214, 218), 238)
	_save(front, "icon_foreground_432", true)
	_save(_back(432, 432, 432, HILLS), "icon_background_432")
	_save(_mono(front), "icon_monochrome_432", true)
	# 스토어 아이콘(모서리는 스토어가 둥글린다)과 옛 안드로이드 아이콘
	var icon := _back(432, 512, 512, HILLS)
	_paste(icon, car, Vector2(256, 268), 424)
	_save(icon, "icon_512", true)
	icon.resize(192, 192, Image.INTERPOLATE_LANCZOS)
	_save(icon, "icon_192")
	# 대표 이미지 1024x500
	var wide := _back(885, 1024, 500, WIDE)
	for friend: Array in [["friend_police", Vector2(606, 286), 180], ["friend_fire", Vector2(918, 268), 190], ["friend_bus", Vector2(492, 398), 205]]:
		var npc := NpcCar.new(friend[0], Vector2(512, 700), 1.3)
		_paste(wide, _cut(await _shoot(npc, Vector2i(1024, 1024))), friend[1], friend[2])
	_paste(wide, car, Vector2(752, 372), 285)
	_paste(wide, _cut(await _title()), Vector2(258, 196), 410)
	_save(wide, "feature_1024x500")
	get_tree().quit()


## 웃는 첫 자동차, 배경은 투명
func _car(size: int) -> Image:
	var car := Car.new(true)
	car.position = Vector2(size * 0.48, size * 0.73)
	car.scale = Vector2.ONE * size * 0.00168
	car.look = Cars.PLAIN.merged({"car": Cars.FIRST_CAR, "color": "red"}, true)
	return _cut(await _shoot(car, Vector2i(size, size)))


func _title() -> Image:
	var text := Label.new()
	text.text = "자동차\n월드"
	text.add_theme_font_override("font", FONT)
	text.add_theme_font_size_override("font_size", 250)
	text.add_theme_constant_override("line_spacing", -40)
	text.add_theme_color_override("font_color", Color.WHITE)
	text.add_theme_color_override("font_outline_color", Color("2b2733"))
	text.add_theme_constant_override("outline_size", 44)
	text.position = Vector2(60, 40)
	return await _shoot(text, Vector2i(1024, 800))


func _shoot(what: CanvasItem, size: Vector2i) -> Image:
	var room := SubViewport.new()
	room.size = size
	room.transparent_bg = true
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	room.add_child(what)
	add_child(room)
	if what.has_method("smile"):
		what.smile(9.0)
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := room.get_texture().get_image()
	room.queue_free()
	return im


func _cut(im: Image) -> Image:
	return im.get_region(im.get_used_rect())


func _back(view: int, width: int, height: int, more: String) -> Image:
	var im := Image.new()
	im.load_svg_from_string(SKY % [view, width, height, view, more])
	im.convert(Image.FORMAT_RGBA8)
	return im


## 가운데를 at에 두고, 너비를 wide로 줄여 얹는다
func _paste(on: Image, what: Image, at: Vector2, wide: int) -> void:
	var im: Image = what.duplicate()
	im.convert(Image.FORMAT_RGBA8)
	im.fix_alpha_edges()
	im.resize(wide, int(wide * what.get_height() / float(what.get_width())), Image.INTERPOLATE_LANCZOS)
	on.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(at) - im.get_size() / 2)


## 안드로이드 13의 한 가지 색 아이콘: 자동차 모양에서 창문과 눈의 밝은 곳을 오려 낸다
func _mono(front: Image) -> Image:
	var im: Image = front.duplicate()
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			var cut := smoothstep(0.62, 0.8, minf(c.g, c.b))
			im.set_pixel(x, y, Color(1, 1, 1, smoothstep(0.55, 0.95, c.a) * (1.0 - cut)))
	return im


func _save(im: Image, name: String, clear := false) -> void:
	im.convert(Image.FORMAT_RGBA8 if clear else Image.FORMAT_RGB8)
	im.save_png(OUT + name + ".png")
	print("저장 ", name, " ", im.get_size())
