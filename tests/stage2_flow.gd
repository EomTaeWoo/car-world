extends "res://tests/flow_helper.gd"
## 단계 2 완료 기준을 실제 터치·키 입력으로 확인한다: 달리기, 신호등 출발, 트로피, 튜닝마을 해금.
## 단계 1까지 마친 저장(트로피 항목이 없던 때의 것)에서 시작한다.

const STAGE1_SAVE := '{"version":1,"coins":15,"stickers":3,"unlocked":["garage","racing"],"car_color":"blue","intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st2"
	SaveStore.key = "test-stage2"
	SaveStore.write(STAGE1_SAVE)
	GameState.load_game()
	await start()
	check(main.place == "map" and GameState.coins == 15 and GameState.trophies.is_empty(), "단계 1의 저장에서 이어진다")
	await visit("racing")
	check(main.screen.cards.size() == 3 and main.screen.bubble.visible, "레이싱마을: 카드 3장(달리기 둘, 신호등)과 안내자 말풍선")
	await shot("village")
	await shelf(0)
	await run()
	await signals()
	await opened()
	await again()
	await saves()
	finish_test()


func shelf(count: int) -> void:
	tap(center(main.screen.shelf_button))
	await wait(0.6)
	check(is_instance_valid(main.screen.shelf) and GameState.trophies.size() == count, "트로피 진열장이 열린다 (모은 것 %d개)" % count)
	await shot("shelf_%d" % count)
	if count == 2 and DisplayServer.get_name() != "headless":
		# 두 트로피가 제 색으로 보이는지 화면에서 읽는다(금색, 하늘색 컵)
		var picture := get_viewport().get_texture().get_image()
		var gold := pixel(picture, Vector2(780 + 62, 560))
		var blue := pixel(picture, Vector2(1140 + 62, 560))
		check(gold.r > gold.b + 0.3 and blue.b > blue.r + 0.2, "진열장에 두 트로피가 제 색으로 보인다")
	tap(center(main.screen.cards.run))         # 진열장 뒤의 카드는 눌리지 않고 진열장만 닫힌다
	await wait(0.3)
	check(not is_instance_valid(main.screen.shelf) and main.place == "village" and not main.switching, "아무 데나 누르면 진열장이 닫힌다")


func pixel(picture: Image, at: Vector2) -> Color:
	return picture.get_pixelv(Vector2i(get_viewport().get_screen_transform() * main.screen.get_global_transform_with_canvas() * at))


func run() -> void:
	await enter("run")
	var m: Node2D = main.screen
	tap(center(m.button))
	await wait(0.1)
	check(m.place == 0.0 and not m.started, "달리기: 출발 전에는 눌러도 그대로 기다린다")
	await until(func() -> bool: return m.started, 6.0)
	touch(center(m.button), true)
	await wait(1.4)
	check(m.velocity > 600.0 and m.place > 400.0, "달리기: 꾹 누르면 앞으로 달린다")
	await shot("run")
	touch(center(m.button), false)
	await wait(0.4)
	check(m.velocity > 300.0 and m.velocity < 600.0, "달리기: 떼면 바로 서지 않고 천천히 느려진다")
	await until(func() -> bool: return m.velocity == 0.0, 4.0)
	var stopped: float = m.place
	await wait(3.0)
	var near: bool = m.friends.all(func(f: Node2D) -> bool: return f.position.x > 200.0 and f.position.x < 1100.0)
	check(m.place == stopped and not m.done and near and m.bubble.visible, "달리기: 쉬면 친구들이 곁에서 기다리고 다시 안내한다")
	var ahead := false
	var behind := false
	touch(center(m.button), true)
	while not m.finished:
		await wait(0.2)
		for f: Node2D in m.friends:
			ahead = ahead or f.position.x > m.HOME_X + 20.0
			behind = behind or f.position.x < m.HOME_X - 20.0
	touch(center(m.button), false)
	check(m.finished and ahead and behind, "달리기: 친구들과 앞서거니 뒤서거니 결승선에 닿는다")
	await wait(0.5)
	await shot("run_finish")
	var cheering := func() -> bool: return m.friends.all(func(f: Node2D) -> bool: return f._happy > 0.0)
	await until(cheering, 5.0)
	check(cheering.call() and not m.done, "달리기: 순위 없이 모두가 축하한다")
	await until(func() -> bool: return m.done, 5.0)
	await wait(1.0)
	await shot("trophy")
	await home()
	check(rewards(20, 4) and GameState.trophies == ["trophy_run"], "달리기 보상: 코인 5, 별 1, 트로피")
	check(not GameState.is_unlocked("tuning"), "게임 하나로는 튜닝마을이 열리지 않는다")


func signals() -> void:
	await enter("signal")
	var m: Node2D = main.screen
	check(m.light == "red", "신호등: 빨간불에서 시작한다")
	await wait(0.4)
	await shot("signal_red")
	tap(center(m.button))
	await wait(0.2)
	check(m.early == 1 and m.place == 0.0 and not m.driving and m.light == "red" and m.bubble.visible and GameState.coins == 20,
		"신호등: 빨간불에 눌러도 벌칙 없이 다시 기다린다")
	for i in 40:                               # 마구 눌러도 언젠가 초록불이 켜진다
		if m.light == "green" or m.driving:
			break
		tap(center(m.button))
		await wait(0.2)
	check(m.light == "green" or m.driving, "신호등: 계속 눌러도 초록불이 켜진다")
	for i in Data.SIGNAL_COUNT:
		await until(func() -> bool: return m.stop_index == i and (m.light == "green" or m.driving), 8.0)
		if i == 1:
			await wait(4.0)
			check(m.light == "green" and not m.driving, "신호등: 늦게 눌러도 초록불이 기다려 준다")
			await shot("signal_green")
		if not m.driving:
			tap(center(m.button))
		await wait(0.3)
		check(m.driving, "신호등 %d: 초록불에 누르면 출발한다" % (i + 1))
		if i < Data.SIGNAL_COUNT - 1:
			await until(func() -> bool: return not m.driving, 6.0)
			check(m.light == "red" and m.place == (i + 1) * Data.SIGNAL_GAP, "신호등 %d: 다음 빨간불 앞에서 멈춘다" % (i + 1))
	await until(func() -> bool: return m.done, 8.0)
	check(m.friends[0].position.x < m.PODIUM_AT.x - 200.0 and m.guide.position.x > m.PODIUM_AT.x + 200.0, "신호등: 친구와 안내자도 시상대의 제자리에 선다")
	await shot("signal_podium")
	await until(func() -> bool: return main.place != "mission" and not main.switching, 6.0)


func opened() -> void:
	check(GameState.is_unlocked("tuning") and not GameState.is_unlocked("cinema"), "두 게임을 깨면 튜닝마을만 열린다")
	check(main.place == "map" and main.screen.icons.tuning.locked, "월드맵으로 와서 자물쇠가 풀리는 연출을 한다")
	await until(func() -> bool: return not main.screen.icons.tuning.locked, 5.0)
	await wait(0.5)
	check(main.screen.bubble.visible and GameState.to_celebrate == "", "축하 연출은 한 번만 한다")
	check(rewards(25, 5) and GameState.trophies == ["trophy_run", "trophy_signal"], "신호등 보상: 코인 5, 별 1, 트로피")
	await shot("opened")
	await visit("tuning")
	check(main.screen.shelf_button == null and main.screen.bubble.visible, "새로 열린 튜닝마을에 들어간다")
	tap(center(main.hud.back))
	await wait(0.9)


## 다시 하기: 코인만 받는다. 키보드로 끝까지 한다.
func again() -> void:
	await visit("racing")
	await shelf(2)
	main.screen.cards.run.grab_focus()
	press(KEY_ENTER)
	await until(func() -> bool: return main.place == "mission" and not main.switching, 3.0)
	var m: Node2D = main.screen
	await until(func() -> bool: return m.started, 6.0)
	key(KEY_SPACE, true)
	await until(func() -> bool: return m.finished, 60.0)
	key(KEY_SPACE, false)
	check(m.finished, "키보드: Space로 끝까지 달린다")
	await home()
	check(rewards(25 + Data.AGAIN_COINS, 5) and GameState.trophies.size() == 2, "다시 하면 반복 보상만 받고, 별과 트로피는 그대로")
	await enter("signal")
	await wait(0.5)
	press(KEY_ESCAPE)
	await wait(0.9)
	check(main.in_village() and GameState.coins == 25 + Data.AGAIN_COINS, "하다가 나가도 잃는 것이 없다")


func saves() -> void:
	GameState.trophies = []
	GameState.unlocked = []
	GameState.load_game()
	check(GameState.trophies == ["trophy_run", "trophy_signal"] and GameState.is_unlocked("tuning") and GameState.coins == 25 + Data.AGAIN_COINS, "다시 켜도 트로피·해금·코인이 남아 있다")
	SaveStore.write('{"trophies":["trophy_run","없는것",3],"coins":2}')
	GameState.load_game()
	check(GameState.trophies == ["trophy_run"] and GameState.coins == 2, "모르는 트로피는 무시한다")


func home() -> void:
	await until(func() -> bool: return main.in_village() and not main.switching, 12.0)
	await wait(1.4)


func rewards(coins: int, stickers: int) -> bool:
	return GameState.coins == coins and GameState.stickers == stickers \
		and main.hud.coin_label.text == str(coins) and main.hud.sticker_label.text == str(stickers)
