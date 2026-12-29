extends Node
## 단계 1 완료 기준을 실제 터치 입력으로 확인한다: 시작 의식 → 미션 3종 → 레이싱마을 해금.
## PASS/FAIL과 종료 코드로 판정한다. OUT_DIR을 주면 화면마다 st1_*.png도 남긴다(화면이 있을 때만).

const SaveStore := preload("res://scripts/save_store.gd")
const World := preload("res://data/world_data.gd")
const Data := preload("res://data/mission_data.gd")
const MAIN := preload("res://scenes/main.tscn")

var main: Node
var failed := 0


func _ready() -> void:
	SaveStore.key = "test-stage1"
	SaveStore.write("")
	GameState.load_game()
	await start()
	await intro()
	await tire()
	await fuel()
	await wash()
	await opened()
	await keyboard()
	await saves()
	SaveStore.write("")
	print("결과: %s" % ("PASS" if failed == 0 else "FAIL %d" % failed))
	get_tree().quit(1 if failed else 0)


func start() -> void:
	if main:
		main.queue_free()
		await wait(0.1)
	main = MAIN.instantiate()
	add_child(main)
	await wait(0.2)


func intro() -> void:
	check(main.place == "intro" and not main.hud.back.visible, "처음 켜면 시작 의식이 나온다")
	await wait(1.8)
	check(main.screen.colors.size() >= 6, "색 버튼이 6개 이상")
	tap(center(main.screen.colors.red))
	await wait(0.2)
	check(GameState.car_color == "red" and "\"car_color\":\"red\"" in SaveStore.read(), "고른 색이 바로 저장된다")
	await shot("intro_color")
	tap(center(main.screen.next_button))
	await wait(0.3)
	tap(center(main.screen.next_button))       # 보이지 않는 동안 눌러도 건너뛰지 않는다
	check(main.screen.step == "friends", "친구 자동차와 인사로 이어진다")
	await until(func() -> bool: return main.screen.ready_for_next, 12.0)
	check(main.screen.friends.size() == 3, "친구 자동차 3대가 온다")
	await shot("intro_friends")
	tap(center(main.screen.next_button))
	await wait(0.3)
	await until(func() -> bool: return main.screen.ready_for_next, 8.0)
	check(main.screen.step == "garage" and main.screen.home.position.y > 400.0, "내 차고를 받는다")
	await shot("intro_garage")
	tap(center(main.screen.next_button))
	await wait(1.8)
	check(main.place == "map" and GameState.intro_done, "월드맵으로 이어진다")
	check(main.screen.bubble.visible, "정비소마을로 가라고 안내한다")
	check(paint(main.screen.car) == World.CAR_COLORS.red, "월드맵 자동차가 고른 색이다")
	await shot("map_invite")
	tap(main.screen.get_global_transform_with_canvas() * World.plot("garage"))
	await until(func() -> bool: return main.in_village(), 5.0)
	await wait(1.7)
	check(main.screen.cards.size() == 3 and main.screen.bubble.visible, "미션 카드 3장과 안내자 말풍선")
	check(paint(main.screen.car) == World.CAR_COLORS.red, "마을 자동차도 고른 색이다")
	await shot("village")


func tire() -> void:
	await enter("tire")
	for i in Data.TIRE_CHOICES.size():
		await until(func() -> bool: return main.screen.choices.size() == Data.TIRE_CHOICES[i] and not main.screen._busy, 8.0)
		var m: Node2D = main.screen
		if i == Data.TIRE_CHOICES.size() - 1:
			await shot("tire")
		for b: Button in m.choices.duplicate():
			if b.get_meta("shape") != m.target:
				tap(center(b))
				await wait(0.5)
		check(m.round_index == i and m.choices.size() == Data.TIRE_CHOICES[i] and GameState.coins == 0, "타이어 %d: 틀려도 그대로 다시 고른다" % (i + 1))
		for b: Button in m.choices.duplicate():
			if b.get_meta("shape") == m.target:
				tap(center(b))
	await reward("tire", Data.FIRST_COINS, Data.FIRST_STICKERS)

	await enter("tire")
	await wait(1.5)
	tap(center(main.hud.back))
	await wait(0.8)
	check(main.in_village() and GameState.coins == Data.FIRST_COINS, "하다가 나가도 잃는 것이 없다")


func fuel() -> void:
	await enter("fuel")
	for i in Data.FUEL_CARS:
		await until(func() -> bool: return main.screen._ready_to_fill, 6.0)
		var m: Node2D = main.screen
		touch(center(m.button), true)
		await wait(0.8)
		if i == 0:
			await shot("fuel")
		touch(center(m.button), false)
		await wait(0.1)
		var before: float = m.level
		await wait(0.8)
		check(before > 0.2 and before < Data.FUEL_GREEN and m.level == before and m.bubble.visible, "기름 %d: 일찍 떼도 줄지 않고 다시 안내한다" % (i + 1))
		if i == 0:
			touch(center(m.button), true)      # 끝까지 누르고 있기
			await until(func() -> bool: return m.level >= 1.0, Data.FUEL_TIME + 0.3)
			touch(center(m.button), false)
		else:
			for k in 12:                       # 톡톡 누르기만 해도 찬다
				tap(center(m.button))
				await wait(0.05)
		check(m.level == 1.0, "기름 %d: 가득 찬다" % (i + 1))
	await reward("fuel", Data.FIRST_COINS * 2, Data.FIRST_STICKERS * 2)
	check(not GameState.is_unlocked("racing"), "미션 두 개로는 레이싱마을이 열리지 않는다")


func wash() -> void:
	await enter("wash")
	await until(func() -> bool: return main.screen._ready_to_wash, 5.0)
	var m: Node2D = main.screen
	var to: Transform2D = m.get_global_transform_with_canvas()
	touch(to * (m.STOP + m.DIRT[0]), true)
	for i in m.DIRT.size():
		for k in 14:
			drag(to * (m.STOP + m.DIRT[i] + Vector2(70 if k % 2 else -70, 0)))
			await get_tree().process_frame
		if i == 3:
			touch(to * (m.STOP + m.DIRT[i]), false)
			await wait(0.4)
			check(not m.done and m.dirt.max() == 1.0 and m.dirt[0] == 0.0, "세차: 손을 떼도 지운 자리는 그대로다")
			await shot("wash")
			touch(to * (m.STOP + m.DIRT[i]), true)
	touch(to * m.STOP, false)
	check(m.rinsing, "세차: 다 문지르면 물로 헹군다")
	await until(func() -> bool: return m.done, 5.0)
	await wait(1.0)
	await shot("reward")
	await until(func() -> bool: return main.place != "mission", 5.0)


func opened() -> void:
	check(GameState.is_unlocked("racing") and not GameState.is_unlocked("tuning"), "미션 3종을 깨면 레이싱마을만 열린다")
	check(main.place == "map" and main.screen.icons.racing.locked, "월드맵으로 와서 자물쇠가 풀리는 연출을 한다")
	await until(func() -> bool: return not main.screen.icons.racing.locked, 5.0)
	await wait(0.5)
	check(main.screen.bubble.visible and GameState.to_celebrate == "", "축하 연출은 한 번만 한다")
	check(main.hud.coin_label.text == str(GameState.coins) and GameState.coins == Data.FIRST_COINS * 3 and GameState.stickers == 3, "코인과 별 스티커가 모두 올랐다")
	await shot("opened")
	await wait(0.5)
	tap(main.screen.get_global_transform_with_canvas() * World.plot("racing"))
	await until(func() -> bool: return main.in_village(), 6.0)
	await wait(1.6)
	check(main.screen.village.id == "racing" and main.screen.cards.is_empty() and main.screen.bubble.visible, "레이싱마을에 들어가면 곧 열린다고 안내한다")
	await shot("racing")
	tap(center(main.hud.back))
	await wait(0.9)
	tap(main.screen.get_global_transform_with_canvas() * World.plot("garage"))
	await until(func() -> bool: return main.in_village(), 6.0)
	await wait(1.6)
	await enter("fuel")
	for i in Data.FUEL_CARS:
		await until(func() -> bool: return main.screen._ready_to_fill, 6.0)
		for k in 14:
			tap(center(main.screen.button))
			await wait(0.03)
	await reward("fuel", Data.FIRST_COINS * 3 + Data.AGAIN_COINS, 3)


func keyboard() -> void:
	main.screen.cards.fuel.grab_focus()
	key(KEY_ENTER, true)
	key(KEY_ENTER, false)
	await until(func() -> bool: return main.place == "mission" and not main.switching, 3.0)
	await until(func() -> bool: return main.screen._ready_to_fill, 6.0)
	var m: Node2D = main.screen
	key(KEY_SPACE, true)
	await until(func() -> bool: return m.level >= 1.0, Data.FUEL_TIME + 0.5)
	key(KEY_SPACE, false)
	check(m.level == 1.0, "키보드: Space를 누르고 있으면 기름이 찬다")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	await enter("wash")
	await until(func() -> bool: return main.screen._ready_to_wash, 5.0)
	m = main.screen
	for i in m.DIRT.size():
		key(KEY_SPACE, true)
		key(KEY_SPACE, false)
	check(m.rinsing, "키보드: Space로 때를 하나씩 닦는다")
	await reward("wash", Data.FIRST_COINS * 3 + Data.AGAIN_COINS * 2, 3)


func saves() -> void:
	var saved := SaveStore.read()
	GameState.cleared = []
	GameState.intro_done = false
	GameState.load_game()
	check(GameState.intro_done and GameState.cleared.size() == 3 and GameState.car_color == "red", "다시 켜도 의식·미션·색이 남아 있다")
	await start()
	check(main.place == "map" and main.screen.icons.racing.locked == false, "다시 켜면 월드맵에서 바로 시작한다")
	SaveStore.write('{"version":1,"coins":3,"stickers":0,"unlocked":["garage"],"car_color":"blue"}')
	GameState.load_game()
	await start()
	check(main.place == "intro" and GameState.coins == 3 and GameState.car_color == "blue", "단계 0의 저장도 이어진다(의식만 한 번)")
	SaveStore.write('{"intro_done":1,"cleared":"x","to_celebrate":"study","coins":7}')
	GameState.load_game()
	check(not GameState.intro_done and GameState.cleared.is_empty() and GameState.to_celebrate == "" and GameState.coins == 7, "깨진 항목만 처음 값이 된다")
	SaveStore.write(saved)


func enter(id: String) -> void:
	tap(center(main.screen.cards[id]))
	await until(func() -> bool: return main.place == "mission" and not main.switching, 3.0)


func reward(id: String, coins: int, stickers: int) -> void:
	await until(func() -> bool: return main.screen.get("done") == true, 8.0)
	await until(func() -> bool: return main.in_village() and not main.switching, 6.0)
	await wait(1.4)
	check(GameState.is_cleared("garage", id) and GameState.coins == coins and GameState.stickers == stickers
		and main.hud.coin_label.text == str(coins) and main.hud.sticker_label.text == str(stickers), "%s 보상: 코인 %d, 별 %d" % [id, coins, stickers])


func paint(car: Node2D) -> Color:
	return (car._sprite.material as ShaderMaterial).get_shader_parameter("paint")


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	failed += 0 if ok else 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func until(done: Callable, limit: float) -> void:
	var left := limit
	while not done.call():
		left -= get_process_delta_time()
		if left < 0.0:
			check(false, "시간 안에 되지 않았다 (%s줄)" % get_stack()[1].line if get_stack().size() > 1 else "시간 안에 되지 않았다")
			return
		await get_tree().process_frame


func center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2.0)


func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = get_viewport().get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func tap(at: Vector2) -> void:
	touch(at, true)
	touch(at, false)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func shot(title: String) -> void:
	if not OS.has_environment("OUT_DIR") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/st1_%s.png" % [OS.get_environment("OUT_DIR"), title])
