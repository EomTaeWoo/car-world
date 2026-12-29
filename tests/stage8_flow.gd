extends "res://tests/flow_helper.gd"
## v1.1 완료 기준: 자동차마다 다른 소리, 말하는 이마다 다른 목소리, 살아 있는 배경과 자동차 움직임, 그리는 양의 상한.

const Cars := preload("res://data/car_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const MapSky := preload("res://scripts/map_sky.gd")
const Motion := preload("res://scripts/car_motion.gd")
const Burst := preload("res://scripts/burst.gd")
const SAVE := '{"version":1,"coins":4,"stickers":3,"unlocked":["garage","racing"],"car":"%s","garage":{"basic":{},"truck":{},"bus":{},"police":{},"fire":{},"sports":{},"camper":{}},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"trophies":[],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st8"
	SaveStore.key = "test-stage8"
	SaveStore.write(SAVE % "truck")
	GameState.load_game()
	files()
	await start()
	await map()
	await village()
	await race()
	await mute()
	await fireworks()
	finish_test()


func files() -> void:
	var bad: Array[String] = []
	var kinds: Array = Cars.CARS.map(func(c: Dictionary) -> String: return c.id) + ["guide"]
	for kind: String in kinds:
		for what: String in ["drive", "start", "brake", "horn"]:
			var s := load("res://assets/cars/%s_%s.ogg" % [kind, what]) as AudioStream
			if s == null or s.get_length() < 0.2 or s.get_length() > 2.2:
				bad.append("%s_%s" % [kind, what])
	check(bad.is_empty(), "자동차 %d종마다 출발·시동·브레이크·경적 소리가 있다 %s" % [kinds.size(), str(bad)])
	var tune: Dictionary = Sound.Data.ENGINE_TUNE
	check(tune.values().all(func(t: float) -> bool: return tune.values().count(t) == 1) and tune.truck < tune.basic and tune.bus < tune.basic and tune.sports > tune.basic,
		"엔진 높이가 종류마다 다르다: 트럭·버스는 낮고 스포츠카는 높다")
	var who := {}
	for line: Dictionary in Sound.LINES.data:
		who[line.who] = who.get(line.who, 0) + 1
	check(who.keys().size() == 6 and Sound._chats.keys().size() == 4, "목소리 여섯: 안내자, 내 자동차, 친구 셋, 아기 자동차 %s" % str(who))
	for place: String in Scenery.Data.PLACES:
		var s := Scenery.new(place, false)
		if s.count() > Scenery.Data.MOST:
			bad.append(place)
		s.free()
	var sky := MapSky.new()
	check(bad.is_empty() and sky.count() <= Scenery.Data.MOST, "배경에서 움직이는 그림은 화면마다 %d개까지 %s" % [Scenery.Data.MOST, str(bad)])
	sky.free()


func map() -> void:
	await wait(0.5)
	tap(main.screen.get_global_transform_with_canvas() * World.plot("racing"))
	await wait(0.7)
	check(Sound.counts.get("truck_drive", 0) == 1 and Sound._engine.playing and Sound._engine.pitch_scale < 0.8, "월드맵을 달리는 동안 트럭의 낮은 엔진음이 이어진다")
	await shot("map")
	await until(func() -> bool: return main.in_village() and not main.switching, 8.0)
	check(Sound.counts.get("truck_brake", 0) == 1 and Sound.counts.get("truck_horn", 0) == 1, "도착하면 브레이크와 트럭 경적")


func village() -> void:
	var v: Node2D = main.screen
	var most := 0.0
	var dust := 0
	while v.car.speed > 0.0:
		most = maxf(most, absf(v.car._motion.lean))
		dust = maxi(dust, v.car._motion.puffs.size())
		if most > 0.03 and dust == 5:
			await shot("drive")
		await get_tree().process_frame
	for i in 20:
		most = maxf(most, absf(v.car._motion.lean))
		await get_tree().process_frame
	check(most > 0.02 and dust > 2 and dust <= Motion.PUFFS, "달려와 멈출 때 차체가 기울고(%.3f) 먼지가 인다(%d개)" % [most, dust])
	await wait(1.6)
	check(absf(v.car._motion.lean) < 0.005 and v.car._motion.puffs.is_empty(), "멈추면 다시 바로 선다")
	Sound._speaker.stop()
	tap(v.car.get_global_transform_with_canvas().origin - Vector2(0, 120))
	await wait(0.2)
	check(Sound._speaker.playing and Sound._speaker.stream.resource_path.contains("chat") and Sound.spoken == v.bubble.text, "내 자동차를 누르면 아이 목소리로 한마디 한다")
	Sound._speaker.stop()
	tap(v.guide.get_global_transform_with_canvas().origin - Vector2(0, 120))
	await wait(0.1)
	check(Sound.counts.get("guide_horn", 0) == 1 and Sound._speaker.stream.resource_path.contains("guide"), "안내자는 경적도 목소리도 다르다")


func race() -> void:
	await enter("run")
	await until(func() -> bool: return main.screen.started, 6.0)
	var m: Node2D = main.screen
	for i in 8:
		tap(center(m.button))
		await wait(0.12)
	check(Sound._engine.playing and Sound._engine.volume_db > -30.0, "달리는 동안 엔진음이 난다")
	var turned := {}
	for i in 20:
		turned[m.friends[0]._sprite.frame] = m.friends[0]._sprite.texture == m.friends[0]._run
		await get_tree().process_frame
	check(turned.size() == 4 and turned.values().all(func(ok: bool) -> bool: return ok), "친구 자동차의 바퀴도 구른다")
	await shot("race")
	Sound._speaker.stop()
	tap(m.friends[1].get_global_transform_with_canvas().origin - Vector2(0, 100))
	await wait(0.1)
	check(Sound.counts.get("police_horn", 0) == 1 and Sound._speaker.playing, "경찰차를 누르면 사이렌과 경찰차 목소리")
	while not m.finished:
		tap(center(m.button))
		await wait(0.12)
	await until(func() -> bool: return m.done, 5.0)
	await wait(0.5)
	await shot("party")
	check(Burst.alive > 60 and Burst.alive <= Burst.MOST, "성공 폭죽: 조각 %d개" % Burst.alive)
	await wait(1.0)
	await shot("coins")
	await until(func() -> bool: return main.in_village() and not main.switching, 8.0)
	await wait(1.0)
	check(main.hud.coin_label.text == str(GameState.coins) and GameState.coins == 9, "코인이 모두 날아와 숫자가 맞는다")
	check(not Sound._engine.playing, "멈추면 엔진음도 잦아든다")


func mute() -> void:
	var v: Node2D = main.screen
	v.car.cheer()
	Sound.engine("truck", 1.0)
	press(KEY_M)
	await wait(0.1)
	check(not Sound._engine.playing and Sound._car_voices.all(func(p: AudioStreamPlayer) -> bool: return not p.playing) and not Sound.chat("me"), "소리 끄기: 엔진·경적·한마디도 꺼진다")
	press(KEY_M)
	for i in 5:
		Sound.car("bus", "horn")
	check(Sound._car_voices.filter(func(p: AudioStreamPlayer) -> bool: return p.playing).size() <= Sound.CROWD, "여럿이 한꺼번에 울려도 두 개까지만 난다")


func fireworks() -> void:
	for i in 12:
		Burst.fire(main.screen, Vector2(200 + i * 130, 400), 40)
	await wait(0.4)
	await shot("cap")
	check(Burst.alive <= Burst.MOST, "폭죽을 아무리 많이 쏴도 조각은 %d개까지" % Burst.MOST)
	if shooting():
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		print("그리기 호출(폭죽이 가장 많을 때): %d" % RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		RenderingServer.render_loop_enabled = false
	await wait(Burst.LIFE + 0.2)
	check(Burst.alive == 0, "다 떨어지면 모두 사라진다")
