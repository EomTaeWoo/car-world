extends "res://tests/flow_helper.gd"
## 무지개 레이싱을 확인한다: 저절로 달리는 자동차, 왼쪽과 오른쪽으로 차선 옮기기, 별 줄, 부딪쳐도 괜찮은 장애물, 무지개 길,
## 구간마다의 칭찬, 결승선에서 기다리는 친구들, 완주 스티커와 도감, 전과 같은 보상.

const Rush := preload("res://data/rush_data.gd")
const Iso := preload("res://scripts/iso.gd")
const V17_SAVE := '{"version":1,"coins":30,"stickers":5,"unlocked":["garage","racing"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel"],"trophies":[],"stories":["garage","racing"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st15"
	SaveStore.key = "test-stage15"
	SaveStore.write(V17_SAVE)
	GameState.load_game()
	await start()
	numbers()
	await album(0)
	await controls()
	await race()
	await reward()
	await album(1)
	await bumpy()
	await ranks()
	await collect()
	await saves()
	finish_test()


## 수치만 봐도 알 수 있는 것
func numbers() -> void:
	var seconds := Rush.LENGTH / Rush.SPEED + Rush.SPEED / Rush.SPEED_UP
	check(seconds > Rush.LIMIT and seconds < Rush.LIMIT + 8.0, "번개 없이는 약 %.0f초로 제한 시간 %d초보다 조금 늦다" % [seconds, Rush.LIMIT])
	var saved := (1.0 - Rush.SPEED / Rush.BOOST_SPEED) * Rush.BOOST_TIME * Rush.BOOST_SPEED / Rush.SPEED
	check(Rush.BOLTS.size() == 9 and saved * 3.0 > seconds - Rush.LIMIT, "번개 %d개, 하나에 약 %.1f초 빨라진다. 셋이면 시간 안에 들어온다" % [Rush.BOLTS.size(), saved])
	check(Rush.BOLTS.all(func(b: Array) -> bool: return b[1] != 0 and absi(b[1] - Rush.ROWS[b[0]][0]) <= 1 and absi(b[1] - Rush.ROWS[b[0] + 1][0]) <= 1) and Rush.BOLTS[0][1] == Rush.ROWS[0][0], "번개는 앞뒤 별 줄에서 한 칸 안이고, 첫 번개는 별 줄 바로 뒤에 있다")
	var easy := true
	var before := 0
	for row: Array in Rush.ROWS:
		easy = easy and row[0] not in row[1] and absi(row[0] - before) <= 1
		before = row[0]
	check(easy and Rush.ROWS[0][1].is_empty() and Rush.ROWS[1][1].is_empty(), "별 줄이 있는 차선은 막히지 않고, 다음 줄은 한 칸만 옮기면 된다. 처음 두 줄에는 장애물이 없다")
	check(Rush.ROW_GAP / Rush.RAINBOW_SPEED > 1.5 and Rush.SHIFT < 0.5, "다음 줄까지 %.1f초, 옮기는 데 %.1f초" % [Rush.ROW_GAP / Rush.SPEED, Rush.SHIFT])
	var all := Rush.things()
	check(all.filter(func(t: Dictionary) -> bool: return t.what == "star").size() == Rush.stars() and all[-1].at < Rush.LENGTH - 3000.0, "길 위: 별 %d개와 장애물 %d개" % [Rush.stars(), all.size() - Rush.stars() - Rush.BOLTS.size()])
	var smooth := true
	for at in range(0, int(Rush.LENGTH) + 8000, 40):
		smooth = smooth and absf(Rush.curve(at + 40) - Rush.curve(at)) < 20.0
	check(smooth and Rush.curve(0) == 0.0 and Rush.curve(Rush.LENGTH) == 0.0, "길은 부드럽게 굽고, 출발선과 결승선은 곧다")


func open_run() -> Node2D:
	if main.place == "map":
		await visit("racing")
	await enter("run")
	return main.screen


## 버튼, 화면의 양쪽 반, 화살표 키, 두 손가락, 더 갈 수 없는 쪽
func controls() -> void:
	var m := await open_run()
	check(m.left.size.x >= 320.0 and m.button.size.x >= 320.0 and m.bubble.visible and not m.bubble.written and Sound.spoken == "시간 안에 달려 봐요!", "큰 버튼 둘(%.0fpx)과 글자 없는 그림 안내" % m.button.size.x)
	check(Iso.facing(m.car.heading) == 4, "내 자동차를 뒤에서 본다")
	await until(func() -> bool: return m._count == "3", 3.0)
	await shot("guide")
	tap(center(m.button))
	check(m.lane == 0 and m.steers == 0 and m._needs_hand(), "출발 전에는 들썩일 뿐이고, 손이 누를 버튼을 가리킨다")
	await until(func() -> bool: return m.started, 6.0)
	await wait(1.6)
	check(m.velocity == Rush.SPEED and m.steers == 0, "누르지 않아도 저절로 달린다")
	check(m.way_to_stars() == 1 and m._needs_hand(), "첫 별 줄이 다가오면 손이 오른쪽 버튼을 가리킨다")
	tap(center(m.button))
	await wait(0.6)
	check(m.lane == 1 and m.steers == 1 and absf(m.across - Rush.LANE) < 20.0, "오른쪽 버튼을 톡 누르면 오른쪽 차선으로 한 칸 옮긴다")
	tap(center(m.button))
	await wait(0.2)
	check(m.lane == 1 and m.steers == 2, "맨 오른쪽에서 더 눌러도 그대로다")
	tap(m.get_global_transform_with_canvas() * Vector2(500, 400))
	await wait(0.1)
	check(m.lane == 0, "버튼을 빗나가도 화면의 왼쪽 반이면 왼쪽으로 간다")
	press(KEY_LEFT)
	await wait(0.1)
	press(KEY_RIGHT)
	press(KEY_RIGHT)
	check(m.lane == 1, "화살표 키로도 옮긴다")
	poke(1, center(m.left), true)        # 두 엄지로 번갈아
	poke(2, center(m.button), true)
	poke(1, center(m.left), false)
	poke(3, center(m.left), true)
	poke(2, center(m.button), false)
	poke(3, center(m.left), false)
	await wait(0.1)
	check(m.lane == 0, "한 손가락이 닿아 있어도 다른 손가락이 듣는다")
	var steers: int = m.steers
	tap(m.get_global_transform_with_canvas() * Vector2(960, 90))
	await wait(0.1)
	check(m.steers == steers, "위쪽 표시를 눌러도 차선을 옮기지 않는다")
	main.go_village("racing")
	await until(func() -> bool: return main.in_village() and not main.switching, 4.0)
	await wait(0.6)


func poke(finger: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = get_viewport().get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## 별을 따라 실제로 눌러 끝까지 달린다
func race() -> void:
	var before := {"coin": Sound.counts.get("coin", 0), "boost": Sound.layered.get("boost", 0)}
	var m := await open_run()
	await until(func() -> bool: return m.started, 6.0)
	var t := 0.0
	var tilt := 0.0
	var fastest := 0.0
	var asleep := false
	var shown := {}
	var shots := {2450.0: "stars", 6350.0: "blocks", 8000.0: "rainbow", 9900.0: "boost", 13000.0: "curve", 21500.0: "two", 41800.0: "waiting"}
	while not m.finished:
		await get_tree().process_frame
		t += get_process_delta_time()
		tilt = maxf(tilt, absf(m.car.rotation))
		fastest = maxf(fastest, m.velocity)
		asleep = asleep or Idle.asleep
		shown[m._second] = true
		var way: int = m.way_to_stars()
		if way != 0:
			tap(center(m.left if way < 0 else m.button))
		for at: float in shots.keys():
			if m.place >= at:
				await shot(shots[at])
				shots.erase(at)
	check(t < Rush.RECORDS[0].time and (shooting() or absf(m.clock - t) < 0.1), "번개를 모두 먹으면 %.1f초에 완주한다" % t)
	check(shown.size() >= int(t) and m._second == ceili(Rush.LIMIT - m.clock) and not m._late, "위쪽 시계가 1초씩 줄어들고 결승선에서 멈춘다(%d초 남음)" % m._second)
	check(m.got.bolt == Rush.BOLTS.size() and Sound.layered.get("boost", 0) - before.boost == Rush.BOLTS.size(), "번개 %d개를 모두 먹는다" % m.got.bolt)
	check(m.got.star == Rush.stars() and m.got.bump == 0, "별 줄을 따라가면 별 %d개를 모두 모으고 장애물을 하나도 만나지 않는다" % m.got.star)
	check(Sound.counts.get("coin", 0) - before.coin == Rush.stars() and m.sparks.seen.has("shine"), "별마다 소리와 반짝임")
	check(tilt > 0.05 and tilt < 0.2, "차선을 옮길 때 몸이 %.0f도까지 기운다" % rad_to_deg(tilt))
	check(fastest == Rush.BOOST_SPEED and m._bows == Rush.RAINBOWS.size(), "번개를 먹으면 %.1f배로 빨라지고, 무지개 문 %d개를 지난다" % [fastest / Rush.SPEED, m._bows])
	check(not asleep, "저절로 달리는 동안 졸지 않는다")
	check(m.praised.size() == 3 and m.praised.has("우와!") and m.praised.has("잘했어요!"), "구간마다 칭찬 한마디: %s" % " ".join(m.praised))
	check(m._slot_time.all(func(at: float) -> bool: return at >= 0.0), "위쪽 별 세 개가 모두 찬다")
	await until(func() -> bool: return m.velocity == 0.0, 5.0)
	check(m.friends.all(func(f: Node2D) -> bool: return f.visible and absf(f.position.x - m.car.position.x) < 640.0 and absf(f.position.y - m.car.position.y) < 90.0), "결승선 너머에서 기다리던 친구들 사이에 멈춘다")
	await shot("together")
	await until(func() -> bool: return m.podium != null and Iso.facing(m.car.heading) == 1, 4.0)
	await until(func() -> bool: return is_instance_valid(m.ranks), 8.0)
	check(m.podium != null and m.party_words == "시간 안에 들어왔어요!", "돌아서서 모두 함께 시상대에서 축하한다")
	await wait(0.8)
	check(m.rank == 1 and m.ranks.fresh == 1 and m.ranks.rows.size() == 4 and m.ranks.rows[0].who == "me" and Sound.spoken == "새 기록이에요!", "랭킹: 가장 빨라서 1등이다")
	await shot("ranking")
	check(not m.done, "랭킹을 보는 동안 기다린다")
	tap(Vector2(960, 600))
	await until(func() -> bool: return m.done, 2.0)
	check(m.done and m.ranks.is_queued_for_deletion(), "누르면 랭킹이 닫히고 보상으로 넘어간다")
	GameState.load_game()
	check(GameState.run_times.size() == 1 and absf(GameState.run_times[0].time - m.clock) < 0.06 and GameState.run_times[0].look.car == GameState.car, "기록이 저장된다: %.1f초" % GameState.run_times[0].time)


func reward() -> void:
	await wait(1.3)
	await shot("sticker")
	check(GameState.race_stickers == {"flag": 1}, "완주하면 스티커 한 장: 깃발")
	check(GameState.coins == 30 + Data.FIRST_COINS and GameState.stickers == 5 + Data.FIRST_STICKERS, "미션 보상은 전과 같다: 처음 코인 %d, 별 %d" % [Data.FIRST_COINS, Data.FIRST_STICKERS])
	await until(func() -> bool: return main.in_village() and not main.switching, 12.0)
	await wait(1.4)


## 한 번도 누르지 않아도, 부딪쳐도 끝까지 간다
func bumpy() -> void:
	var before: int = Sound.layered.get("bump", 0)
	var coins := GameState.coins
	var m := await open_run()
	await until(func() -> bool: return m.started, 6.0)
	var slowest := Rush.SPEED
	var before_ranks := GameState.run_times.size()
	var t := 0.0
	var told := false
	while not m.finished:
		await get_tree().process_frame
		t += get_process_delta_time()
		if m.place > 3000.0:
			slowest = minf(slowest, m.velocity)
		told = told or Sound.spoken in ["화살표를 눌러 봐요!", "별을 따라가요!"]
		if m.got.bump == 1 and not m._tossed.is_empty() and m._tossed[0].age > 0.2 and not m.has_meta("shot"):
			m.set_meta("shot", true)
			await shot("bump")
	var blocks := Rush.ROWS.filter(func(row: Array) -> bool: return 0 in row[1]).size()
	check(m.got.bump == blocks and Sound.layered.get("bump", 0) - before == blocks, "가만히 있으면 가운데 장애물 %d개에 부딪친다" % blocks)
	check(slowest >= Rush.SPEED * Rush.BUMP_SLOW - 5.0 and t < 65.0, "부딪쳐도 잠깐 느려질 뿐 멈추지 않고 %.0f초에 완주한다" % t)
	check(m.got.bolt == 0 and m._late and m._second == 0, "번개를 먹지 않으면 시간이 다 되지만 끝나지 않는다")
	check(told, "두 번 잇달아 부딪치거나 오래 누르지 않으면 그림과 말로 다시 알려 준다")
	await until(func() -> bool: return is_instance_valid(m.ranks), 12.0)
	check(m.rank == 0 and m.ranks.fresh == 0 and GameState.run_times.size() == before_ranks and m.party_words == "모두 멋지게 달렸어요!", "시간 안에 들어온 기록만 랭킹에 오른다")
	await until(func() -> bool: return m.done, 7.0)
	await wait(0.3)
	check(GameState.coins == coins + Data.AGAIN_COINS, "많이 부딪쳐도 보상은 같다: 코인 %d" % Data.AGAIN_COINS)
	await until(func() -> bool: return main.in_village() and not main.switching, 12.0)
	await wait(1.4)


## 번개로 달리는 동안은 부딪쳐도 느려지지 않는다. 등수 계산과 깨진 저장도 확인한다
func ranks() -> void:
	var m := await open_run()
	await until(func() -> bool: return m.started, 6.0)
	m.place = Rush.FIRST_ROW + Rush.ROW_GAP * 0.5 - 300.0
	m.lane = 1
	m.across = Rush.LANE
	await until(func() -> bool: return m.got.bolt == 1, 2.0)
	await until(func() -> bool: return m.velocity == Rush.BOOST_SPEED, 1.5)
	m._touch({"what": "rocks", "lane": 1, "at": m.place, "row": 0, "no": 0})
	check(m.velocity == Rush.BOOST_SPEED and m.got.bump == 1 and m._rush > 0.5, "번개로 달릴 때는 장애물이 튕겨 나가고 느려지지 않는다")
	await until(func() -> bool: return m.velocity == Rush.SPEED or m.velocity == Rush.RAINBOW_SPEED, 5.0)
	check(m.boost == 0.0 and m._rush == 0.0, "잠시 뒤 제 빠르기로 돌아온다")
	main.go_village("racing")
	await until(func() -> bool: return main.in_village() and not main.switching, 4.0)
	await wait(1.4)
	var kept := GameState.run_times.duplicate()
	GameState.run_times.clear()
	check(GameState.add_run_time(41.0) == 3 and GameState.add_run_time(36.0) == 1 and GameState.add_run_time(44.9) == 0, "등수는 친구들의 기록과 함께 매긴다")
	check(GameState.add_run_time(45.01) == 0 and GameState.run_times.size() == 3, "제한 시간을 넘긴 기록은 남기지 않는다")
	for t: float in [35.0, 34.0, 33.0]:
		GameState.add_run_time(t)
	GameState.load_game()
	check(GameState.run_times.map(func(r: Dictionary) -> float: return r.time) == [33.0, 34.0, 35.0, 36.0, 41.0], "빠른 다섯 개만 남는다")
	var store := preload("res://scripts/save_store.gd")
	var data: Dictionary = JSON.parse_string(store.read())
	data.run_times = [{"time": -3}, "x", {"time": 40.5, "look": {"car": "rocketship", "color": 7}}, {"time": 999}]
	store.write(JSON.stringify(data))
	GameState.load_game()
	check(GameState.run_times.size() == 1 and GameState.run_times[0].look.car == "basic" and GameState.run_times[0].look.wheel == "basic", "깨진 기록은 버리고, 모르는 자동차는 처음 자동차로 보인다")
	GameState.run_times.assign(kept)
	GameState.add_run_time(41.2)
	check(main.screen.rank_button.size.x >= 160.0, "마을 오른쪽에 랭킹 버튼")
	tap(center(main.screen.rank_button))
	await wait(0.6)
	var b: Control = main.screen.ranks
	check(is_instance_valid(b) and b.rows.size() == 5 and b.rows.filter(func(r: Dictionary) -> bool: return r.who == "me").size() == 2 and Sound.spoken == "누가 가장 빠를까요?", "마을에서도 랭킹을 본다")
	await shot("ranking_village")
	press(KEY_ESCAPE)
	await wait(0.3)
	check(main.in_village() and not is_instance_valid(main.screen.ranks), "뒤로 가기로 랭킹만 닫는다")


func album(many: int) -> void:
	if main.place == "map":
		await visit("racing")
	tap(center(main.screen.album_button))
	await wait(0.5)
	var a: Control = main.screen.album
	check(is_instance_valid(a) and a.buttons.size() == 8 and a.buttons.values().filter(func(b: Button) -> bool: return not b.shadow).size() == many, "도감: 여덟 칸 가운데 %d장이 색으로 보인다" % many)
	Sound._speaker.stop()
	tap(center(a.buttons.flag))
	await wait(0.1)
	check(Sound._speaker.playing and is_instance_valid(a), "도감: 스티커를 누르면 말해 준다")
	await shot("album_%d" % many)
	if many == 1:
		tap(center(main.hud.back))
	else:
		press(KEY_ESCAPE)
	await wait(0.3)
	check(main.in_village() and not is_instance_valid(main.screen.album), "도감: 뒤로 가기로 닫고 마을에 남는다")


## 여덟 장을 차례로 다 모은 뒤에는 받은 수가 는다. 신호등 출발도 한 장, 다른 마을은 주지 않는다
func collect() -> void:
	var coins := GameState.coins
	check(GameState.clear_mission("racing", "signal").race_sticker == "wheel", "신호등 출발도 스티커를 준다")
	check(GameState.clear_mission("garage", "tire").race_sticker == "", "다른 마을의 미션은 주지 않는다")
	for i in 5:
		GameState.clear_mission("racing", "run")
	check(GameState.race_stickers.size() == 8, "여덟 번 완주하면 다 모은다")
	var more: String = GameState.clear_mission("racing", "run").race_sticker
	check(more == "flag" and GameState.race_stickers.flag == 2, "다 모으면 같은 스티커의 수가 는다")
	check(GameState.coins - coins == Data.FIRST_COINS + Data.AGAIN_COINS * 7, "다시 달리면 전처럼 코인 %d개씩(길 위의 별은 놀이일 뿐이다)" % Data.AGAIN_COINS)


func saves() -> void:
	var mine := GameState.race_stickers.duplicate()
	GameState.race_stickers = {}
	GameState.load_game()
	check(GameState.race_stickers == mine and GameState.race_stickers.size() == 8, "다시 켜도 스티커가 남아 있다")
	await start()
	await album(8)
	SaveStore.write('{"coins":2,"race_stickers":{"flag":"둘","sun":3,"없는것":1,"cloud":-4}}')
	GameState.load_game()
	check(GameState.race_stickers == {"sun": 3} and GameState.coins == 2, "망가진 스티커 저장은 무시한다")
	SaveStore.write('{"coins":7}')
	GameState.load_game()
	check(GameState.race_stickers.is_empty() and GameState.coins == 7, "예전 저장도 그대로 이어진다")
