extends "res://tests/flow_helper.gd"
## v1.5 완료 기준: 둥근 차체와 탄성, 바퀴 자국, 물보라, 장난감 질감, 배경 지형과 계절.
## 그리는 양의 상한과 3세 기준(과한 흐림·기울기 금지)도 함께 본다.

const Light := preload("res://data/light_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Motion := preload("res://scripts/car_motion.gd")
const Tracks := preload("res://scripts/tracks.gd")
const Splash := preload("res://scripts/splash.gd")
const Iso := preload("res://scripts/iso.gd")
const Car := preload("res://scripts/car.gd")
const Cars := preload("res://data/car_data.gd")
const SAVE := '{"version":1,"coins":9,"stickers":8,"unlocked":["garage","racing","tuning","cinema","study"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"trophies":[],"stories":["garage","racing","tuning","cinema","study"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st12"
	SaveStore.key = "test-stage12"
	SaveStore.write(SAVE)
	GameState.load_game()
	Scenery.pretend = "spring"
	Scenery.pretend_rain = 0
	spring()
	pictures()
	await start()
	await map()
	await lane()
	await winter()
	await water()
	await seasons()
	Scenery.pretend = ""
	Scenery.pretend_rain = -1
	finish_test()


## 용수철만 따로 돌려 본다: 출발하면 젖혀지고, 멈추면 쏠리고, 돌면 바깥으로 기울고, 모두 제자리로 돌아온다
func spring() -> void:
	var m := Motion.new()
	var at := Vector2.ZERO
	var back := 0.0
	var ahead := 0.0
	var side := 0.0
	var press := 0.0
	var most := 0.0
	for f in 300:
		var going := f < 120
		var way := Vector2(1, 0) if f < 60 else Vector2(0, 1)
		if going:
			at += way * 10.0
		m.update(at, 600.0 if going else 0.0, 1.0 / 60.0, way)
		if f < 30:
			back = maxf(back, m.lean)
		if f in range(60, 80):
			side = maxf(side, m.roll)
		if f in range(120, 150):
			ahead = minf(ahead, m.lean)
		press = minf(press, m.squash)
		most = maxf(most, maxf(absf(m.lean), absf(m.roll)))
	check(back > 0.05 and ahead < -0.05, "출발하면 뒤로 젖혀지고(%.2f) 멈추면 앞으로 쏠린다(%.2f)" % [back, ahead])
	check(side > 0.02 and press < -0.02, "돌 때 바깥으로 기울고(%.2f) 말랑하게 눌린다(%.0f%%)" % [side, press * 100.0])
	check(most <= Motion.MOST_LEAN and absf(m.lean) + absf(m.roll) + absf(m.squash) < 0.01, "너무 기울지 않고(%.2f까지) 곧 제자리로 돌아온다" % most)
	var one := Node2D.new()
	m.lean = 0.1
	m.squash = 0.05
	m.pose(one, 1.0)
	check(one.transform.origin == Vector2.ZERO and one.transform.y.y > 1.0, "바퀴는 땅에 붙은 채 몸만 움직인다")
	one.free()


## 자동차 일곱 종류와 친구들의 그림이 모두 있고, 광택이 있다
func pictures() -> void:
	var missing: Array[String] = []
	var dull: Array[String] = []
	for kind: String in ["car", "truck", "bus", "police", "fire", "sports", "camper"]:
		for sheet in ["big", "map", "dir"]:
			for part in ["", "_mask"]:
				if not ResourceLoader.exists("res://assets/sprites/%s_%s%s.webp" % [kind, sheet, part]):
					missing.append("%s_%s%s" % [kind, sheet, part])
		var im: Image = load("res://assets/sprites/%s_big.webp" % kind).get_image()
		var mask: Image = load("res://assets/sprites/%s_big_mask.webp" % kind).get_image()
		if im.is_compressed():
			im.decompress()
		if mask.is_compressed():
			mask.decompress()
		var shine := 0
		for y in range(0, 640, 4):
			for x in range(0, 640, 4):
				var c := im.get_pixel(x, y)
				if mask.get_pixel(x, y).r > 0.9 and minf(c.r, minf(c.g, c.b)) > 0.9:
					shine += 1
		if shine < 12:
			dull.append("%s %d" % [kind, shine])
	var cut: Array[String] = []
	for name: String in Scenery.TRIMS.data:
		var im: Image = load("res://assets/sprites/%s.webp" % name).get_image()
		if im.is_compressed():
			im.decompress()
		var boxes: Array = Scenery.TRIMS.data[name]
		var wide := im.get_width() / boxes.size()
		for i in boxes.size():
			var used := Rect2i(boxes[i][0], boxes[i][1], boxes[i][2], boxes[i][3])
			for y in range(0, im.get_height(), 5):
				for x in range(i * wide, (i + 1) * wide, 5):
					if not used.has_point(Vector2i(x, y)) and im.get_pixel(x, y).a > 0.05 and not cut.has(name):
						cut.append(name)
	for name: String in Car.Face.TRIMS.data:
		var im: Image = load("res://assets/sprites/%s.webp" % name).get_image()
		if im.is_compressed():
			im.decompress()
		var cells: Vector2 = Car.CELLS[name.get_slice("_", name.get_slice_count("_") - 1)] if not name.begins_with("friend_") and not name.begins_with("guide_") else Vector2(3 if name.ends_with("_big") else 4, 2)
		var seen: Array = Car.Face.TRIMS.data[name]
		for y in range(0, im.get_height(), 7):
			for x in range(0, im.get_width(), 7):
				var at := (Vector2(x, y) * cells / Vector2(im.get_size())).posmod(1.0)
				if im.get_pixel(x, y).a > 0.05 and (at.x < seen[0] or at.y < seen[1] or at.x > seen[2] or at.y > seen[3]) and not cut.has(name):
					cut.append(name)
	check(cut.is_empty() and Car.Face.TRIMS.data.size() == 32 and Scenery.TRIMS.data.size() >= 30, "비어 있는 둘레만 잘라 그리고 그림은 잘리지 않는다 %s" % str(cut))
	check(missing.is_empty(), "자동차 7종의 방향·표정 그림이 모두 있다 %s" % str(missing))
	check(dull.is_empty(), "차체마다 플라스틱의 흰 광택이 있다 %s" % str(dull))


func tracks_of(where: Node) -> Tracks:
	return where.get_children().filter(func(n: Node) -> bool: return n is Tracks)[0]


## 월드맵: 위아래는 흐리고 가운데는 또렷하다. 길에 바퀴 자국이 남는다
func map() -> void:
	var im: Image = load("res://assets/sprites/map.webp").get_image()
	if im.is_compressed():
		im.decompress()
	var edge := func(y0: int, y1: int) -> float:
		var sum := 0.0
		for y in range(y0, y1, 5):
			for x in range(400, 2160, 3):
				sum = maxf(sum, absf(im.get_pixel(x, y).get_luminance() - im.get_pixel(x + 2, y).get_luminance()))
		return sum
	var middle: float = edge.call(600, 900)
	var bottom: float = edge.call(1210, 1260)
	check(bottom < middle * 0.8, "월드맵의 위아래만 약하게 흐리다(또렷함 가운데 %.2f, 아래 %.2f)" % [middle, bottom])
	await wait(0.8)
	var t := tracks_of(main.screen)
	main.screen.choose("tuning")
	await wait(1.6)
	check(t.count() > 10 and t.count() <= Tracks.MOST, "월드맵 길에도 바퀴 자국이 남는다(%d개)" % t.count())
	await shot("map")
	await until(func() -> bool: return main.in_village() and not main.switching, 8.0)
	await wait(1.4)
	await shot("village")


func go_lane(id: String) -> void:
	main.village_id = id
	main.go_street()
	await until(func() -> bool: return main.place == "street" and not main.switching and main.screen.village == id, 4.0)
	await wait(1.8)


## 산책길: 자국은 달린 자리에 남고, 상한을 넘지 않고, 서면 사라진다
func lane() -> void:
	await go_lane("garage")
	var s: Node2D = main.screen
	var t: Tracks = s.scenery.tracks
	check(t.get_index() < s.scenery.get_child_count() and s.scenery.get_index() < s.stage.get_index() and t.scene == "lane", "자국은 땅 위, 자동차 아래에 그려진다")
	var most := 0
	for k in 8:
		s.drive(Iso.to_screen([Vector2(0, 4), Vector2(-4, 0)][k % 2]))
		await wait(1.1)
		most = maxi(most, t.count())
	check(most > 30 and most <= Tracks.MOST and t.laid > most and t.multimesh.instance_count == Tracks.MOST, "한참 달려도 자국은 %d개를 넘지 않는다(가장 많을 때 %d개, 모두 %d개)" % [Tracks.MOST, most, t.laid])
	check(t._ground(Iso.to_screen(Vector2(0, 0))) == Color(Light.TRACK.road) and t._ground(Iso.to_screen(Vector2(6, 6))) == Color(Light.TRACK.grass), "길에는 흙빛, 풀밭에는 눌린 풀빛 자국")
	await shot("tracks")
	for plan: Dictionary in s.friends._plans.values():
		plan.rest = 60.0
	await wait(Light.TRACK_LIFE + 3.0)
	check(t.count() == 0 and not t.visible, "멈추면 자국이 %.0f초 안에 모두 사라진다" % Light.TRACK_LIFE)


func winter() -> void:
	Scenery.pretend = "winter"
	await go_lane("tuning")
	var s: Node2D = main.screen
	check(s.scenery._street.texture is ViewportTexture and Scenery.dressing() == 1 and s.scenery.meadow.multimesh.instance_count <= Light.MEADOW_WINTER, "겨울에는 땅에 눈이 덮이고 꽃 대신 풀만 보인다")
	s.drive(Iso.to_screen(Vector2(-5, 0)))
	await wait(1.4)
	check(s.scenery.tracks.snowy and s.scenery.tracks.count() > 10, "눈 위에 푸르스름한 바퀴 자국이 남는다(%d개)" % s.scenery.tracks.count())
	await shot("snow")


## 웅덩이를 지나면 물보라, 빗길에서는 물방울
func water() -> void:
	Scenery.pretend = "spring"
	await go_lane("cinema")
	var s: Node2D = main.screen
	var sp: Splash = s.scenery.splash
	var most := 0
	for k in 3:
		s.drive(Iso.to_screen([Vector2(-5, 0.5), Vector2(-1, 0.5)][k % 2]))
		for i in 60:
			most = maxi(most, sp.drops.size())
			await get_tree().process_frame
			if k == 2 and sp.drops.size() > 10 and shooting():
				await shot("splash")
	check(most > 4 and most <= Splash.MOST, "웅덩이를 지나면 물이 튄다(%d개, 상한 %d개)" % [most, Splash.MOST])
	check(s.scenery.count() <= Scenery.Data.MOST, "밤 산책길의 움직이는 그림 %d개" % s.scenery.count())
	Scenery.pretend_rain = 1
	await go_lane("racing")
	s = main.screen
	most = 0
	s.drive(Iso.to_screen(Vector2(4, 0)))
	for i in 50:
		most = maxi(most, s.scenery.splash.drops.size())
		await get_tree().process_frame
	check(s.scenery.rain > 0.0 and most > 0 and s.scenery.count() <= Scenery.Data.MOST, "비 오는 날 달리면 물방울이 튄다(%d개, 움직이는 그림 %d개)" % [most, s.scenery.count()])
	await shot("rain")
	Scenery.pretend_rain = 0


## 계절마다 땅과 나무가 달라지고, 공부마을의 초록 지붕은 그대로다
func seasons() -> void:
	var worn := {}
	for season in ["spring", "summer", "autumn", "winter"]:
		Scenery.pretend = season
		worn[season] = Scenery.dressing()
	check(worn == {"spring": 0, "summer": 0, "autumn": 2, "winter": 1}, "봄과 여름은 그림 그대로, 가을과 겨울만 계절 옷을 입는다")
	Scenery.pretend = "autumn"
	main.go_village("study")
	await until(func() -> bool: return main.in_village() and not main.switching and main.screen.village.id == "study", 4.0)
	await wait(1.4)
	var guarded := false
	for one in main.screen.stage.get_children():
		if one.get_child_count() > 0 and one.get_child(0) is Sprite2D and one.get_child(0).texture is ViewportTexture:
			guarded = one.get_child(0).get_child(0).get_child(0).material.get_shader_parameter("leaf") == 0.0
	check(guarded, "공부마을의 대표색 초록은 계절에 바뀌지 않는다")
	await shot("autumn")
