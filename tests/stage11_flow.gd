extends "res://tests/flow_helper.gd"
## v1.4 완료 기준: 마을마다 다른 빛, 번지는 불빛과 전조등, 풀밭(한 번에 그리기), 비와 웅덩이 반사, 달리기의 모션 블러.
## 3세 기준(너무 어둡거나 번쩍이지 않기)과 그리는 양의 상한도 함께 본다.

const Light := preload("res://data/light_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Glow := preload("res://scripts/glow.gd")
const CarLights := preload("res://scripts/car_lights.gd")
const Meadow := preload("res://scripts/meadow.gd")
const Iso := preload("res://scripts/iso.gd")
const SAVE := '{"version":1,"coins":9,"stickers":8,"unlocked":["garage","racing","tuning","cinema","study"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"trophies":[],"stories":["garage","racing","tuning","cinema","study"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st11"
	SaveStore.key = "test-stage11"
	SaveStore.write(SAVE)
	GameState.load_game()
	Scenery.pretend = "spring"
	Scenery.pretend_rain = 0
	gentle()
	await start()
	for v in World.VILLAGES:
		await village(v.id)
	await night_walk()
	await rain()
	await race()
	Scenery.pretend = ""
	Scenery.pretend_rain = -1
	finish_test()


## 너무 어둡거나 번쩍이지 않는다
func gentle() -> void:
	var times := {}
	var dark: Array[String] = []
	for v in World.VILLAGES:
		var air: Dictionary = Light.AIR[v.id]
		var tint := Color(air.tint)
		times[air.time] = true
		if minf(tint.r, minf(tint.g, tint.b)) < Light.DARKEST:
			dark.append(v.id)
	check(times.size() == World.VILLAGES.size(), "마을마다 시간대가 다르다 %s" % str(times.keys()))
	check(dark.is_empty(), "어느 마을도 너무 어둡지 않다(자동차 색의 %d%% 넘게 남는다) %s" % [roundi(Light.DARKEST * 100), str(dark)])
	var most := 0.0
	for i in 8:
		for f in 600:
			most = maxf(most, absf(Glow.breath((f + 1) / 60.0, i) - Glow.breath(f / 60.0, i)) * 60.0)
	check(most < 0.1, "불빛은 번쩍이지 않고 천천히 숨 쉰다(1초에 %.0f%%까지)" % (most * 100.0))


func glows(stage: Node) -> int:
	var many := 0
	for one in stage.get_children():
		for part in one.get_children():
			many += part.spots.size() if part is Glow else 0
	return many


func planted_right(m: Meadow, view: String) -> bool:
	return m.spots.all(func(at: Vector2) -> bool: return Meadow.is_grass(Iso.to_tile(at, "lane" if view == "lane" else "village").round(), view))


func village(id: String) -> void:
	var air: Dictionary = Light.AIR[id]
	main.go_village(id)
	await until(func() -> bool: return main.in_village() and not main.switching and main.screen.village.id == id, 4.0)
	await wait(1.4)
	var s: Scenery = main.screen.get_children().filter(func(n: Node) -> bool: return n is Scenery)[0]
	var ok: bool = main.screen.stage.modulate == Color(air.tint) and s.air.get_child_count() == 2 + (1 if air.rays > 0 else 0) + (1 if s.splash else 0)
	ok = ok and s.air.get_index() > main.screen.stage.get_index() and s.air.get_index() < main.screen.cards.values()[0].get_index()
	await shot("village_" + id)
	var meadow := s.meadow.multimesh.instance_count
	var fine := planted_right(s.meadow, "street") and s.count() <= Scenery.Data.MOST
	main.village_id = id
	main.go_street()
	await until(func() -> bool: return main.place == "street" and not main.switching, 3.0)
	await wait(1.6)
	s = main.screen.scenery
	ok = ok and glows(main.screen.stage) == (14 if air.lamps > 0.0 else 0)
	check(ok, "%s: %s 빛, 불빛 %d개, 햇살 %d줄기" % [id, air.time, glows(main.screen.stage), air.rays])
	fine = fine and planted_right(s.meadow, "lane") and s.count() <= Scenery.Data.MOST
	fine = fine and s.meadow.multimesh.instance_count > 100 and s.meadow.multimesh.instance_count <= Light.MEADOW_MOST and meadow > 100
	check(fine, "%s: 꽃과 풀 %d·%d포기를 길이 아닌 곳에만, 그리기 호출 한 번으로 / 움직이는 그림 %d개" % [id, meadow, s.meadow.multimesh.instance_count, s.count()])
	await shot("lane_" + id)


## 영화마을 밤길: 전조등, 후미등, 웅덩이 반사
func night_walk() -> void:
	main.village_id = "cinema"
	main.go_street()
	await until(func() -> bool: return main.place == "street" and not main.switching and main.screen.village == "cinema", 3.0)
	var s: Node2D = main.screen
	await wait(1.8)
	var lit := func(car: Node) -> Array: return car.get_children().filter(func(n: Node) -> bool: return n is CarLights)
	var all: Array = [s.car, s.guide] + s.friends.cars.values()
	check(all.all(func(c: Node) -> bool: return lit.call(c).size() == 1 and lit.call(c)[0].shapes == 2), "밤에는 자동차 %d대가 모두 전조등을 켠다" % all.size())
	var beam: CarLights = lit.call(s.car)[0]
	var turned := true
	for way in 8:
		s.car.heading = Iso.toward(way)
		await get_tree().process_frame
		await get_tree().process_frame
		turned = turned and (beam._at(2.0, 0.0) - beam._at(1.0, 0.0)).normalized().dot(Iso.toward(way)) > 0.99
	check(turned, "빛줄기가 바라보는 여덟 방향을 따라 돈다")
	s.car.position = Iso.to_screen(Vector2(-2.9, 0.2))
	s.car.face_us()
	await wait(0.3)
	var image: Sprite2D = s.scenery.puddles._images[0]
	check(s.scenery.puddles.showing >= 1 and image.visible and image.texture != null and image.transform.y.y < 0.0, "웅덩이 옆에 서면 자동차가 거꾸로 비친다(%d대)" % s.scenery.puddles.showing)
	await shot("puddle")
	if shooting():
		var low := 1.0
		var high := 0.0
		RenderingServer.render_loop_enabled = true
		for i in 40:
			await RenderingServer.frame_post_draw
			if i % 4 == 0:
				var tiny := get_viewport().get_texture().get_image()
				tiny.resize(1, 1, Image.INTERPOLATE_LANCZOS)
				low = minf(low, tiny.get_pixel(0, 0).get_luminance())
				high = maxf(high, tiny.get_pixel(0, 0).get_luminance())
		RenderingServer.render_loop_enabled = false
		check(low > 0.22 and high - low < 0.05, "밤 화면의 밝기 %.2f, 깜박임 %.3f" % [low, high - low])


## 비가 내리다 그치면 웅덩이가 남는다
func rain() -> void:
	Scenery.pretend_rain = 1
	check(not Scenery.rainy("garage") and not Scenery.rainy("cinema"), "맑은 날씨와 별을 이야기하는 마을에는 비가 오지 않는다")
	main.village_id = "tuning"
	main.go_street()
	await until(func() -> bool: return main.place == "street" and not main.switching and main.screen.village == "tuning", 3.0)
	await wait(1.6)
	var s: Scenery = main.screen.scenery
	var small := s.puddles.fill
	check(s.rain > 0.0 and s.count() <= Scenery.Data.MOST and small < 0.4, "비가 내린다(빗방울 %d개, 움직이는 그림 %d개)" % [Light.RAIN_DROPS, s.count()])
	await wait(4.0)
	await shot("rain")
	await until(func() -> bool: return s.rain <= 0.0, 20.0)
	await wait(0.2)
	check(s.puddles.fill >= 1.0 and not s.puddles.raining, "비가 그치면 웅덩이가 남고 다시 꽃잎이 날린다")
	await shot("after_rain")
	Scenery.pretend = "winter"
	main.go_village("tuning")
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	var snow: Scenery = main.screen.get_children().filter(func(n: Node) -> bool: return n is Scenery)[0]
	check(snow.rain == 0.0 and snow.count() <= Scenery.Data.MOST and snow._spec.drift[0] == "snow", "겨울에는 비 대신 눈이 온다")
	await wait(1.0)
	await shot("snow")
	Scenery.pretend = "spring"
	Scenery.pretend_rain = 0


## 빠를수록 배경만 흐려진다
func race() -> void:
	main.go_village("racing")
	await until(func() -> bool: return main.in_village() and not main.switching and main.screen.village.id == "racing", 4.0)
	await wait(1.4)
	await enter("cup")
	await until(func() -> bool: return main.screen.started, 6.0)
	var m: Node2D = main.screen
	var still: float = m._blur.get_shader_parameter("amount")
	for i in 20:
		tap(center(m.button))
		await wait(0.08)
	var fast: float = m._blur.get_shader_parameter("amount")
	check(still == 0.0 and fast > 0.25 and fast <= Light.BLUR_MOST, "서 있으면 또렷하고 빨리 달리면 배경이 옆으로 흐른다(흐림 %.0f%%)" % (fast * 100.0))
	check(m._tiles.all(func(t: Sprite2D) -> bool: return t.material in m._blurs) and m._blurs.all(func(b: ShaderMaterial) -> bool: return b.get_shader_parameter("amount") == fast) and m.car.material == null and m.friends[0]._sprite.material == m.friends[0].face.material, "자동차와 친구들은 흐려지지 않는다")
	await shot("race")
