extends Node
## 레이싱마을 입구의 카드 그림(race_card_run, race_card_cup)을 게임의 자동차와 트랙 그림으로 찍는다.
## 자동차나 얼굴, 무지개 문을 바꾸면 다시 실행한다. 화면이 필요하다:
##   xvfb-run godot --path . --rendering-driver opengl3 res://tools/art/bake_race_cards.tscn

const NpcCar := preload("res://scripts/npc_car.gd")
const SIZE := Vector2i(720, 560)


func _ready() -> void:
	await _bake("run", [["pic", "kids_arch.webp", Vector2(360, 262), 0.72], ["pic", "race_sticker_balloon.svg", Vector2(120, 170), 0.72], ["car", "friend_bus", Vector2(372, 470), 0.98]])
	await _bake("cup", [["pic", "race_cups.svg", Vector2(360, 118), 1.55], ["car", "friend_fire", Vector2(255, 372), 0.8], ["car", "friend_police", Vector2(440, 490), 0.92]])
	get_tree().quit()


func _bake(id: String, things: Array) -> void:
	var room := SubViewport.new()
	room.size = SIZE
	room.transparent_bg = true
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(room)
	for t: Array in things:
		if t[0] == "car":
			var npc := NpcCar.new(t[1], t[2], t[3])
			npc.look_right()
			room.add_child(npc)
			npc.face.outline()
			npc.smile(9.0)
		else:
			var s := Sprite2D.new()
			s.texture = load("res://assets/sprites/" + t[1])
			if t[1] == "race_cups.svg":      # 그림판에서 트로피만
				s.region_enabled = true
				s.region_rect = Rect2(300, 0, 150, 150)
			s.position = t[2]
			s.scale = Vector2(t[3], t[3])
			room.add_child(s)
	for i in 40:
		await get_tree().process_frame
	var im := room.get_texture().get_image()
	im.convert(Image.FORMAT_RGBA8)
	im = im.get_region(im.get_used_rect())
	im.resize(im.get_width() * 320 / im.get_height(), 320, Image.INTERPOLATE_LANCZOS)
	im.save_webp("res://assets/sprites/race_card_%s.webp" % id, true, 0.92)
	room.queue_free()
