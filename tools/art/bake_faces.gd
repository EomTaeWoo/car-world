extends Node
## 카드 앨범과 안내 말풍선에 쓰는 친구 얼굴 그림(face_<이름>.webp)과 앱 아이콘(icon.png)을 게임의 자동차로 찍는다.
## 자동차 그림(tools/art/build_3d.py)이나 얼굴(scripts/car_face.gd)을 바꾸면 다시 실행한다. 화면이 필요하다:
##   xvfb-run godot --path . --rendering-driver opengl3 res://tools/art/bake_faces.tscn

const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const Cars := preload("res://data/car_data.gd")
const FRIENDS: Array[String] = ["friend_bus", "friend_fire", "friend_police", "friend_baby"]


func _ready() -> void:
	for who in FRIENDS:
		var npc := NpcCar.new(who, Vector2(360, 520), 1.0)
		var im := await _shoot(npc, Vector2i(720, 720))
		im = im.get_region(im.get_used_rect().grow(4).intersection(Rect2i(0, 0, 720, 720)))
		im.resize(int(im.get_width() * 0.62), int(im.get_height() * 0.62), Image.INTERPOLATE_LANCZOS)
		im.save_webp("res://assets/sprites/face_%s.webp" % who.trim_prefix("friend_"), true, 0.92)
	var car := Car.new(true)
	car.position = Vector2(245, 372)
	car.scale = Vector2(0.86, 0.86)
	car.look = Cars.PLAIN.merged({"car": Cars.FIRST_CAR, "color": "red"}, true)
	(await _shoot(car, Vector2i(512, 512), Color("6fd3ea"), true)).save_png("res://assets/sprites/icon.png")
	get_tree().quit()


func _shoot(what: Node2D, size: Vector2i, back := Color.TRANSPARENT, small := false) -> Image:
	var room := SubViewport.new()
	room.size = size
	room.transparent_bg = true
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if back.a > 0.0:
		var fill := ColorRect.new()
		fill.color = back
		fill.size = size
		room.add_child(fill)
	room.add_child(what)
	add_child(room)
	what.smile(9.0)
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var im := room.get_texture().get_image()
	room.queue_free()
	if small:
		im.resize(256, 256, Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGB8)
	return im
