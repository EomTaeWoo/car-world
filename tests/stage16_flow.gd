extends "res://tests/flow_helper.gd"
## v1.9 완료 기준을 확인한다: 레이싱마을 입구에서 두 가지 레이싱 고르기와 기억하기, 누르는 빠르기에 따라 바뀌는 순위,
## 져도 같은 보상, 트로피 개수로만 보이는 등수, 신호등 출발의 겨루기, 무지개 레이싱의 새 그림과 그대로인 조작.

const Races := preload("res://data/race_data.gd")
const Burst := preload("res://scripts/burst.gd")
const V18_SAVE := '{"version":1,"coins":30,"stickers":5,"unlocked":["garage","racing"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel"],"trophies":[],"stories":["garage","racing"],"race_stickers":{"flag":2},"to_celebrate":""}'


func _ready() -> void:
	prefix = "st16"
	SaveStore.key = "test-stage16"
	SaveStore.write(V18_SAVE)
	GameState.load_game()
	await start()
	await choose()
	await taps()
	await ranks()
	await lose()
	await win()
	await signals()
	await rainbow()
	saves()
	finish_test()


func cards_say(which: String) -> bool:
	var c: Dictionary = main.screen.cards
	return c.keys() == ["run", "cup", "signal"] and c[which].pulse and not c["cup" if which == "run" else "run"].pulse and c[which].fill != Color.WHITE


func leave() -> void:
	main.go_village("racing")
	await until(func() -> bool: return main.in_village() and not main.switching, 4.0)
	await wait(0.6)


## 입구의 카드 두 장과 기억하기
func choose() -> void:
	await visit("racing")
	check(cards_say("run") and GameState.race == "run", "입구에 두 레이싱의 그림 카드가 있고, 처음에는 무지개 레이싱이 골라져 있다")
	check(main.screen.bubble.pictures.size() == 2 and main.screen.bubble.either and Sound.spoken == "어떤 레이싱을 할까요?", "안내자가 두 카드의 그림을 나란히 보여 주며 묻는다")
	await shot("village")
	await enter("run")
	check(main.screen.get_script().resource_path.ends_with("mission_run.gd"), "왼쪽 카드: 꾹 누르는 무지개 레이싱")
	await leave()
	await enter("cup")
	check(main.screen.get_script().resource_path.ends_with("mission_cup.gd") and GameState.race == "cup", "가운데 카드: 톡톡 누르는 씽씽 레이싱")
	await leave()
	check(cards_say("cup"), "돌아오면 마지막에 고른 카드가 먼저 보인다")
	GameState.load_game()
	check(GameState.race == "cup", "마지막 선택이 저장된다")


## 실제 터치: 한 번에 한 번만 세고, 두 손가락으로 번갈아 눌러도 모두 센다
func taps() -> void:
	await enter("cup")
	var m: Node2D = main.screen
	check(m.button.size.x >= 360.0 and m.bubble.visible and not m.bubble.written, "큰 버튼(%.0fpx)과 글자 없는 그림 안내" % m.button.size.x)
	await until(func() -> bool: return m._count == "2", 4.0)
	tap(center(m.button))
	await shot("cup_guide")
	check(m.taps == 0 and m.velocity == 0.0, "출발 전에는 눌러도 들썩일 뿐이다")
	await until(func() -> bool: return m.started, 4.0)
	tap(center(m.button))
	await get_tree().process_frame
	check(m.taps == 1 and m.velocity > 150.0, "한 번 누르면 한 번만 세고, 바로 빨라진다")
	poke(1, center(m.button) + Vector2(-60, 0), true)
	await get_tree().process_frame
	poke(2, center(m.button) + Vector2(60, 0), true)
	await get_tree().process_frame
	poke(1, center(m.button), false)
	poke(2, center(m.button), false)
	poke(3, Vector2(300, 900), true)
	poke(3, Vector2(300, 900), false)
	press(KEY_SPACE)
	await get_tree().process_frame
	check(m.taps == 4, "두 손가락과 키보드도 모두 세고, 버튼 밖은 세지 않는다")
	var before: float = m.velocity
	var steps: Array[float] = []
	for i in 4:
		await wait(0.5)
		steps.append(m.velocity)
	check(steps[0] < before and steps[3] < steps[1] and steps[1] > before * 0.5, "쉬면 뚝 멈추지 않고 서서히 느려진다(2초 뒤 %.0f%%)" % (steps[3] / before * 100.0))
	await wait(6.0)
	check(m.velocity == 0.0 and m.bubble.visible and m.rank == 3 and not m.finished, "계속 쉬면 뒤처지고, 다시 알려 준다")
	await leave()


func poke(finger: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = get_viewport().get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## 한 판을 초마다 rate번 눌러 끝까지 달린다. rest를 주면 그 거리에서 4초 쉰다
func drive(rate: float, lucks: Array[float] = [1.0, 1.0], shots := {}, rest := INF) -> Dictionary:
	await enter("cup")
	var m: Node2D = main.screen
	m.luck = lucks
	await until(func() -> bool: return m.started, 6.0)
	var t := 0.0
	var due := 0.0
	var pitch := Vector2(9.0, 0.0)
	var hops := 0.0
	while not m.finished and t < 150.0:
		if m.place >= rest:
			rest = INF
			due = t + 4.0
		if t >= due:
			due += 1.0 / rate
			tap(center(m.button))
		await get_tree().process_frame
		t += get_process_delta_time()
		hops = maxf(hops, m.car._lift)
		pitch = Vector2(minf(pitch.x, Sound._engine.pitch_scale), maxf(pitch.y, Sound._engine.pitch_scale))
		for at: float in shots.keys():
			if m.place >= at:
				await shot(shots[at])
				shots.erase(at)
	return {"seconds": t, "rank": m.order.find(-1) + 1, "seen": m.ranks_seen.keys(), "pitch": pitch, "hops": hops, "m": m}


## 순위는 누르는 빠르기를 따른다. 친구들은 나에게 맞춰 주지 않는다
func ranks() -> void:
	var said := []
	var last := 999.0
	var places: Array[int] = []
	for rate: float in [1.0, 2.6, 5.0]:
		var r: Dictionary = await drive(rate)
		places.append(r.rank)
		said.append("초당 %.1f번 → %d째(%.0f초)" % [rate, r.rank, r.seconds])
		check(r.seconds < last, "더 빨리 누르면 더 빨리 닿는다: %.0f초" % r.seconds)
		last = r.seconds
		if rate == 5.0:
			check(r.pitch.y > r.pitch.x + 0.4 and r.hops > 20.0, "누르는 맛: 엔진 소리가 %.1f배에서 %.1f배로 높아지고 자동차가 통통 튄다" % [r.pitch.x, r.pitch.y])
		await leave()
	check(places == [3, 2, 1], "누르는 빠르기에 따라 순위가 바뀐다: %s" % ", ".join(said))
	var won := 0
	var paces := {}
	for i in 200:                        # 비슷한 실력이면 이길 때도 질 때도 있다
		var luck := randf_range(1.0 - Races.LUCK, 1.0 + Races.LUCK)
		paces[snappedf(luck, 0.01)] = true
		won += 1 if Races.RIVALS[0].pace * luck < 540.0 else 0
	check(won > 50 and won < 150 and paces.size() > 8, "친구의 빠르기는 판마다 달라서, 비슷하게 누르면 이길 때도 질 때도 있다")


func lose() -> void:
	var coins := GameState.coins
	var r: Dictionary = await drive(1.4, [1.0, 1.0], {5000.0: "cup_behind"})
	var m: Node2D = r.m
	check(r.rank == 3, "천천히 누르면 친구들이 먼저 들어온다")
	await until(func() -> bool: return m.prizes.size() == 3, 12.0)
	await wait(3.0)
	await shot("cup_third")
	await until(func() -> bool: return m.done, 4.0)
	check(m.prizes == [3, 2, 1] and m.podium != null and m.car.position.x > m.PODIUM_AT.x + 200.0, "셋째여도 시상대에서 트로피 하나를 받는다")
	await wait(0.2)
	check(GameState.coins == coins + Data.FIRST_COINS and GameState.trophies == ["trophy_run"] and GameState.race_stickers.size() == 2, "져도 보상은 같다: 코인 %d, 트로피, 완주 스티커" % Data.FIRST_COINS)
	check(Sound.spoken != "" and "racing/run" in GameState.cleared, "어느 레이싱을 해도 달리기를 깬 것이 된다")
	await until(func() -> bool: return main.in_village() and not main.switching, 12.0)
	await wait(1.4)


func win() -> void:
	var coins := GameState.coins
	var r: Dictionary = await drive(4.5, [1.0, 1.0], {900.0: "cup_start", 7000.0: "cup_race", 17750.0: "cup_line"}, 5000.0)
	var m: Node2D = r.m
	check(r.rank == 1 and r.seen.size() >= 2, "쉬어서 뒤처졌다가도(%d째) 다시 열심히 누르면 따라잡아 이긴다" % r.seen.max())
	await until(func() -> bool: return m.order.size() == 3, 8.0)
	check(m._friend_at.all(func(at: float) -> bool: return at >= m.finish), "뒤에 있던 친구도 끝까지 들어온 뒤에 축하한다")
	await until(func() -> bool: return m.prizes.size() == 3, 8.0)
	await wait(3.0)
	await shot("cup_first")
	await until(func() -> bool: return m.done, 4.0)
	check(m.prizes[0] == 3 and absf(m.car.position.x - m.PODIUM_AT.x) < 40.0, "첫째는 가운데에서 트로피 셋을 받는다")
	check(GameState.coins == coins + Data.AGAIN_COINS, "다시 하면 이겨도 져도 코인 %d개" % Data.AGAIN_COINS)
	await until(func() -> bool: return main.in_village() and not main.switching, 12.0)
	await wait(1.4)


## 신호등 출발: 초록불에 빨리 누르고 톡톡 누르면 버스를 이긴다
func signals() -> void:
	var fast: Array = await stoplights(0.1, 6.0)
	check(fast.count(-1) == 3, "신호등: 바로 누르고 톡톡 누르면 버스보다 먼저 닿는다")
	var slow: Array = await stoplights(1.6, 0.0)
	check(slow.count(0) == 3, "신호등: 늦게 누르고 쉬면 버스가 먼저 닿지만 끝까지 간다")


func stoplights(late: float, rate: float) -> Array:
	await enter("signal")
	var m: Node2D = main.screen
	for i in Data.SIGNAL_COUNT:
		await until(func() -> bool: return m.light == "green" and m.stop_index == i and not m.driving, 9.0)
		await wait(late)
		tap(center(m.button))
		var due := 0.0
		var t := 0.0
		while (m.driving or t < 0.1) and t < 9.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			if rate > 0.0 and t >= due and m.driving:
				due += 1.0 / rate
				tap(center(m.button))
			if i == 1 and t > 0.9 and rate > 0.0 and not m.has_meta("shot"):
				m.set_meta("shot", true)
				await shot("signal")
	await until(func() -> bool: return m.done, 9.0)
	check(m.prizes == [3, 2] and (m.car.position.x > m.PODIUM_AT.x - 40.0) == (m.legs.count(-1) > 1), "신호등: 많이 이긴 쪽이 가운데에 서고 모두 트로피를 받는다")
	var legs: Array = m.legs.duplicate()
	await until(func() -> bool: return main.place != "mission" and not main.switching, 9.0)
	if main.place == "map":
		await wait(3.0)
		await visit("racing")
	await wait(0.8)
	return legs


## 무지개 레이싱: 새 그림과 무지개 길. 조작과 규칙은 stage15_flow가 확인한다
func rainbow() -> void:
	await enter("cup")
	var plain: Texture2D = main.screen._track
	check(main.screen.look == main.screen.PLAIN_LOOK and main.screen._arches.is_empty(), "씽씽 레이싱은 경주장 그림 그대로다")
	await leave()
	await enter("run")
	var m: Node2D = main.screen
	check(m.look == m.KIDS_LOOK and m._track != plain and m._track.get_size() == plain.get_size(), "무지개 레이싱은 만화풍 그림으로 바뀐다")
	check(m._arches.size() == Races.RAINBOWS.size() + 1 and m._arches[0].visible, "출발 아치와 무지개 문 %d개가 있다" % Races.RAINBOWS.size())
	var fits := true
	for at in Races.RAINBOWS:
		fits = fits and fposmod(at + m.ROAD_SPARE.x, m.PIECE) == 0.0 and at + m.PIECE * 2.0 < Races.LENGTH
	check(fits and m.is_rainbow(2000.0) and m.is_rainbow(3200.0) and not m.is_rainbow(800.0) and not m.is_rainbow(4400.0), "무지개 길은 길 토막 자리에 꼭 맞고 결승선 앞에서 끝난다")
	await until(func() -> bool: return m.started, 6.0)
	touch(center(m.button), true)
	await until(func() -> bool: return m.place > 2700.0, 9.0)
	await shot("rainbow")
	check(m.holding and m.velocity == Races.SPEED and m._bows == 1 and m.get_children().any(func(n: Node) -> bool: return n is Burst), "무지개 문을 지나면 색종이가 날리고, 꾹 누르는 조작은 그대로다")
	touch(center(m.button), false)
	await leave()


func saves() -> void:
	SaveStore.write('{"coins":2,"race":"없는것"}')
	GameState.load_game()
	check(GameState.race == "run" and GameState.coins == 2, "망가진 선택은 처음 것으로 돌아간다")
	SaveStore.write(V18_SAVE)
	GameState.load_game()
	check(GameState.race == "run" and GameState.race_stickers == {"flag": 2}, "v1.8의 저장이 그대로 이어진다")
