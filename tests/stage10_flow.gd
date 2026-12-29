extends "res://tests/flow_helper.gd"
## v1.3 완료 기준: 아이소메트릭 좌표, 여덟 방향 자동차, 앞뒤 가림 순서, 누른 자리로 정확히 가기.

const Iso := preload("res://scripts/iso.gd")
const Stage := preload("res://scripts/iso_stage.gd")
const Streets := preload("res://data/street_data.gd")
const Cars := preload("res://data/car_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const SAVE := '{"version":1,"coins":9,"stickers":3,"unlocked":["garage","racing","tuning","cinema","study"],"car":"sports","garage":{"basic":{},"sports":{"color":"blue","sticker":"star","wheel":"flower"}},"intro_done":true,"cleared":["garage/tire"],"trophies":[],"stories":["garage","racing","tuning","cinema","study"],"to_celebrate":""}'

var _late := 0


func _ready() -> void:
	prefix = "st10"
	SaveStore.key = "test-stage10"
	SaveStore.write(SAVE)
	GameState.load_game()
	layout()
	await turning()
	await start()
	await map()
	for v in World.VILLAGES:
		await village(v.id)
	await walk()
	finish_test()


## 좌표 변환과 배치
func layout() -> void:
	var worst := 0.0
	for scene: String in ["lane", "village"]:
		for i in range(-9, 10):
			for j in range(-9, 10):
				var at := Iso.to_screen(Vector2(i, j), scene)
				worst = maxf(worst, Iso.to_tile(at, scene).distance_to(Vector2(i, j)))
				for near: Vector2 in [Vector2(70, 0), Vector2(-70, 0), Vector2(0, 35), Vector2(0, -35)]:      # 마름모 모서리 바로 안쪽
					if Iso.tile_at(at + near, scene) != Vector2i(i, j):
						worst = 99.0
	check(worst < 0.001, "화면과 타일을 오가도 어긋나지 않고, 마름모 안 어디를 눌러도 그 타일이다")
	check(is_equal_approx(Iso.tile().x, Iso.tile().y * 2.0) and World.LAYOUT.data.tile[0] == World.LAYOUT.data.tile[1] * 2, "바닥 타일은 가로:세로 2:1 마름모다")
	var straight := true
	for road: Dictionary in World.LAYOUT.data.roads:
		var way := World._point(World.LAYOUT.data.nodes[road.to]) - World._point(World.LAYOUT.data.nodes[road.from])
		straight = straight and is_equal_approx(absf(way.x), absf(way.y) * 2.0)
	check(straight, "월드맵의 길은 모두 타일 줄을 따라간다")


## 종류마다 여덟 방향으로 돌고, 꾸민 것과 표정이 남는다
func turning() -> void:
	var bad: Array[String] = []
	for entry in Cars.CARS:
		var car := Car.new(true)
		car.look = {"car": entry.id, "color": "mint", "sticker": "heart", "wheel": "star"}
		add_child(car)
		await get_tree().process_frame
		var shown := {}
		for way in 8:
			car.heading = Iso.toward(way)
			await get_tree().process_frame
			shown["%s %d %s" % [car._sheet, car._sprite.frame, car._sprite.scale.x < 0.0]] = true
			if car._sprite.texture == null or (car._sprite.material as ShaderMaterial).get_shader_parameter("mask") == null or car._decor.sticker == null:
				bad.append("%s %d" % [entry.id, way])
		car.face_us()
		car.cheer()
		await get_tree().process_frame
		if shown.size() != 8 or car._sheet != "big" or car._sprite.frame != Car.HAPPY_FRAME:
			bad.append("%s %s %s %d" % [entry.id, shown.keys(), car._sheet, car._sprite.frame])
		car.queue_free()
	for who: String in ["guide", "friend_bus", "friend_fire", "friend_police", "friend_baby"]:
		var npc := NpcCar.new(who)
		add_child(npc)
		await get_tree().process_frame
		var shown := {}
		for way in 8:
			npc.heading = Iso.toward(way)
			await get_tree().process_frame
			shown["%s %d %s" % [npc._sprite.texture.resource_path, npc._sprite.frame, npc._sprite.flip_h]] = true
		if shown.size() != 8:
			bad.append(who)
		npc.queue_free()
	check(bad.is_empty(), "자동차 일곱과 친구 다섯이 여덟 방향으로 다르게 보이고, 색·스티커·바퀴·웃는 얼굴이 남는다 %s" % str(bad))


## 마을 그림의 네 귀퉁이 안쪽을 눌러도 그 마을이 눌린다
func map() -> void:
	var wrong: Array[String] = []
	var to_view: Transform2D = main.screen.get_global_transform_with_canvas()
	for v in World.VILLAGES:
		for off: Vector2 in [Vector2.ZERO, Vector2(-150, 0), Vector2(150, 0), Vector2(0, -100), Vector2(0, 90)]:
			var hit := ""
			for icon: Button in main.screen.icons.values():
				if Rect2(Vector2.ZERO, icon.size).has_point(icon.get_global_transform_with_canvas().affine_inverse() * (to_view * (World.plot(v.id) + off))):
					hit += icon.name
			if hit != v.id:
				wrong.append("%s %s → %s" % [v.id, off, hit])
	check(wrong.is_empty(), "월드맵: 마을 어디를 눌러도 그 마을 하나만 눌린다 %s" % str(wrong))
	await shot("map")
	var car: Node2D = main.screen.car
	tap(to_view * World.plot("study"))
	await until(func() -> bool: return main.in_village() and not main.switching, 8.0)
	check(not is_instance_valid(car) or car.frames_seen.size() >= 4, "월드맵 자동차가 길을 따라 방향을 튼다")


## 앞뒤 순서가 맞는가. 정렬은 매 프레임 한 번이라 막 지나치는 순간은 한 프레임 늦는다. 그다음 프레임에도 틀려 있으면 잘못이다
func sorted(stage: Node2D) -> bool:
	var last := -INF
	var right := true
	for one: Node in stage.get_children():
		right = right and Stage._depth(one) >= last - 0.01
		last = Stage._depth(one)
	_late = 0 if right else _late + 1
	return _late < 2


func village(id: String) -> void:
	main.go_village(id)
	await until(func() -> bool: return main.in_village() and not main.switching and main.screen.village.id == id, 4.0)
	var v: Node2D = main.screen
	var ok := true
	var behind := false
	for i in 90:
		await get_tree().process_frame
		await get_tree().process_frame
		ok = ok and sorted(v.stage)
	for who: String in v.friends.cars:               # 건물 뒤로 지나갈 때 건물에 가린다
		var plan: Dictionary = v.friends._plans[who]
		plan.at = plan.route.get_baked_length() * 0.5
		plan.rest = 1.0
		v.friends.cars[who].position = plan.route.sample_baked(plan.at)
		await get_tree().process_frame
		await get_tree().process_frame
		var building := v.stage.get_children().filter(func(n: Node2D) -> bool: return n.position == Iso.to_screen(Vector2(-0.5, -0.5), "village"))[0] as Node2D
		behind = v.friends.cars[who].get_index() < building.get_index() and v.car.get_index() > building.get_index()
	await wait(0.2)
	await shot("village_" + id)
	check(ok and behind, "%s 마을: 뒤로 가면 건물에 가리고 앞에 서면 건물을 가린다" % id)
	if id == "garage":
		check(v.car.position.distance_to(Iso.to_screen(v.CAR_AT, "village")) < 2.0, "내 자동차가 길의 타일 위에 선다")


## 산책길: 누른 타일로 정확히, 막힌 곳은 돌아서
func walk() -> void:
	main.village_id = "garage"
	main.go_street()
	await until(func() -> bool: return main.place == "street" and not main.switching, 3.0)
	var s: Node2D = main.screen
	await wait(1.8)
	var far: Array[String] = []
	var through: Array[String] = []
	var order := true
	for goal: Vector2 in [Vector2(-2, 6), Vector2(4, -1), Vector2(-3, -1), Vector2(-3, 5), Vector2(1, -5), Vector2(1, -2), Vector2(-5, 1)]:
		var spot := Iso.to_screen(goal) + Vector2(12, -6)
		for who: String in s.friends.cars:       # 친구를 누르면 인사하므로 화면 밖에 세워 둔다
			s.friends._plans[who].rest = 99.0
			s.friends.cars[who].position = Vector2(-900, 700)
		await get_tree().process_frame
		tap(s.get_global_transform_with_canvas() * spot)
		await get_tree().process_frame
		var left := 200
		while s.car.speed > 0.0 and left > 0:
			left -= 1
			await get_tree().process_frame
			order = order and sorted(s.stage)
			var here := Iso.tile_at(s.car.position)
			for house: Vector2 in Streets.HOUSES:
				if Rect2(house - Vector2(1.2, 1.2), Vector2(2.4, 2.4)).has_point(Iso.to_tile(s.car.position)):
					through.append(str(here))
		if s.car.position.distance_to(spot) > 3.0:
			far.append("%s에서 %.0fpx" % [goal, s.car.position.distance_to(spot)])
	check(far.is_empty(), "산책길: 누른 자리에 정확히 선다(일곱 곳) %s" % str(far))
	check(through.is_empty(), "집을 뚫고 지나가지 않고 돌아간다 %s" % str(through))
	check(order, "달리는 동안에도 앞뒤 순서가 맞다")
	check(s.car.ways_seen.size() >= 5, "가는 쪽을 보며 달린다(본 방향 %d가지)" % s.car.ways_seen.size())
	s.drive(Iso.to_screen(Streets.HOUSES[0]))
	await wait(2.2)
	check(not s.paths.is_point_solid(Iso.tile_at(s.car.position)) and Iso.to_tile(s.car.position).distance_to(Streets.HOUSES[0]) < 4.0, "집을 누르면 가장 가까운 빈 타일에 선다")
	var hidden: Array[String] = []
	for house: Vector2 in Streets.HOUSES:
		s.drive(Iso.to_screen(house) - Vector2(0, 160))      # 지붕을 눌러도
		await wait(2.4)
		var off := Iso.to_tile(s.car.position) - house
		if absf(off.x - off.y) <= 2.0 and off.x + off.y < 0.0:
			hidden.append(str(house))
	check(hidden.is_empty(), "지붕을 눌러도 자동차가 집 뒤로 숨지 않는다 %s" % str(hidden))
	await shot("street")
