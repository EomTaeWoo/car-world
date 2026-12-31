extends "res://tests/flow_helper.gd"
## v1.8 완료 기준을 확인한다: 꾹 눌러 달리기, 굽은 길의 방향 잡기, 곁에서 달리는 친구들, 부딪쳐도 괜찮은 공,
## 코인 줄·풍선, 구간마다의 칭찬, 결승선에서 기다리기, 완주 스티커와 도감, 전과 같은 보상.

const Races := preload("res://data/race_data.gd")
const Cars := preload("res://data/car_data.gd")
const V17_SAVE := '{"version":1,"coins":30,"stickers":5,"unlocked":["garage","racing"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel"],"trophies":[],"stories":["garage","racing"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st15"
	SaveStore.key = "test-stage15"
	SaveStore.write(V17_SAVE)
	GameState.load_game()
	await start()
	numbers()
	await album(0)
	await hold()
	await fingers()
	await race()
	await reward()
	await album(1)
	await collect()
	await saves()
	finish_test()


## 수치만 봐도 알 수 있는 것
func numbers() -> void:
	var seconds := Races.LENGTH / Races.SPEED + Races.SPEED / Races.SPEED_UP
	check(seconds > 33.0 and seconds < 45.0, "한 판 길이: 꾹 누르면 약 %.0f초(출발과 축하를 더해 1분 안)" % seconds)
	var smooth := true
	var most := 0.0
	for at in range(0, int(Races.LENGTH) + 1000, 40):
		most = maxf(most, absf(Races.bend(at)))
		smooth = smooth and absf(Races.bend(at + 40) - Races.bend(at)) < 6.0
	check(smooth and most >= 50.0 and Races.bend(0) == 0.0 and Races.bend(Races.LENGTH) == 0.0, "길: 위아래로 %.0fpx까지 굽고 끊긴 곳이 없으며, 출발선과 결승선은 곧다" % most)
	var all := Races.things()
	var apart := true
	for i in all.size() - 1:
		apart = apart and all[i + 1].at - all[i].at >= 130.0
	check(all.size() == 69 and apart and all[-1].at < Races.LENGTH - 500.0, "길 위: 코인 48개, 풍선 18개, 공 3개가 겹치지 않는다")


func open_run() -> Node2D:
	if main.place == "map":
		await visit("racing")
	await enter("run")
	return main.screen


func hold() -> void:
	var m := await open_run()
	check(m.button.size.x >= 360.0 and m.bubble.visible and not m.bubble.written, "큰 버튼(%.0fpx)과 글자 없는 그림 안내" % m.button.size.x)
	await until(func() -> bool: return m._count == "3", 3.0)
	await shot("guide")
	await until(func() -> bool: return m.started, 6.0)
	await wait(0.6)
	check(m.velocity == 0.0 and m.button.pulse, "누르지 않으면 달리지 않는다")
	touch(center(m.button), true)
	var speeds: Array[float] = []
	for i in 12:
		await wait(0.1)
		speeds.append(m.velocity)
	check(speeds[1] < speeds[4] and speeds[4] < speeds[8] and speeds[-1] == Races.SPEED and m.pushes == 1, "한 번 꾹 누르고 있으면 점점 빨라져 계속 달린다")
	await wait(2.0)
	check(m.velocity == Races.SPEED, "누르는 동안 빠르기가 그대로다")
	touch(center(m.button), false)
	var t := 0.0
	while m.velocity > 0.0 and t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	check(t > 1.2 and t < 2.2, "떼면 %.1f초에 걸쳐 천천히 멈춘다" % t)
	var far := 0.0
	await wait(2.8)
	for f: Node2D in m.friends:
		far = maxf(far, absf(f.position.x - m.car.position.x))
	check(far <= Races.FAR and m.bubble.visible, "멈춰 있으면 친구들도 곁(%.0fpx 안)에 있고 다시 알려 준다" % far)
	await shot("stopped")


## 손가락 여러 개, 미끄러진 손가락, 다른 앱으로 나갔을 때
func fingers() -> void:
	var m: Node2D = main.screen
	poke(3, Vector2(300, 900), true)                     # 다른 엄지가 화면에 닿아 있다
	poke(4, center(m.button), true)
	await wait(0.3)
	check(m.holding, "다른 손가락이 닿아 있어도 버튼이 눌린다")
	poke(3, Vector2(300, 900), false)
	await wait(0.1)
	check(m.holding, "다른 손가락을 떼도 계속 달린다")
	poke(4, Vector2(1200, 500), false)                   # 누른 채 미끄러져 버튼 밖에서 뗐다
	await wait(0.1)
	check(not m.holding, "버튼 밖에서 떼어도 멈춘다")
	poke(1, center(m.button), true)
	m._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not m.holding, "다른 앱으로 나가면 저절로 멈춘다")
	poke(1, center(m.button), false)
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


## 처음부터 끝까지 누르고만 있는다
func race() -> void:
	var before := {"coin": Sound.counts.get("coin", 0), "balloon": Sound.layered.get("balloon", 0), "bump": Sound.layered.get("bump", 0)}
	var m := await open_run()
	await until(func() -> bool: return m.started, 6.0)
	touch(center(m.button), true)
	var t := 0.0
	var on_road := true
	var turned := Vector2.ZERO
	var far := 0.0
	var slowest: float = Races.SPEED
	var waited := false
	var before_line := true
	var asleep := false
	var shots := {2350.0: "coins", 3900.0: "curve", 4760.0: "bump", 5560.0: "balloon", 6050.0: "praise", 23250.0: "waiting"}
	while not m.finished:
		await get_tree().process_frame
		t += get_process_delta_time()
		on_road = on_road and absf(m.car.position.y - m.LANES[1] - Races.bend(m.place)) < 0.5
		turned = Vector2(minf(turned.x, m.car.rotation), maxf(turned.y, m.car.rotation))
		asleep = asleep or Idle.asleep
		if m.place > 1500.0 and not m.waiting:
			slowest = minf(slowest, m.velocity)
			for f: Node2D in m.friends:
				far = maxf(far, absf(f.position.x - m.car.position.x))
		if m.waiting and not m._joined:
			waited = waited or m.friends.all(func(f: Node2D) -> bool: return not f.moving)
			before_line = before_line and m._friend_at.all(func(at: float) -> bool: return at < m.finish)
		for at: float in shots.keys():
			if m.place >= at:
				await shot(shots[at])
				shots.erase(at)
	check(on_road and turned.x < -0.04 and turned.y > 0.04, "커브에서 저절로 길을 따라간다: 몸을 위로 %.0f도, 아래로 %.0f도까지 튼다" % [-rad_to_deg(turned.x), rad_to_deg(turned.y)])
	check(t > 30.0 and t < 50.0, "꾹 누르고만 있어도 %.0f초에 완주한다" % t)
	check(far <= Races.FAR + 1.0, "친구들은 달리는 내내 %.0fpx 안에 있다" % far)
	check(not asleep, "버튼을 오래 누르고 있어도 졸지 않는다")
	check(m.got == {"coin": 48, "balloon": 18, "ball": 3}, "길 위의 코인 48개와 풍선 18개를 모두 만난다")
	check(Sound.counts.get("coin", 0) - before.coin == 48 and Sound.layered.get("balloon", 0) - before.balloon == 18 and m.sparks.seen.has("shine") and m.sparks.seen.has("star"), "코인마다 소리와 반짝임, 풍선마다 팡 소리와 별")
	check(Sound.layered.get("bump", 0) - before.bump == 3 and slowest >= Races.SPEED * Races.BUMP_SLOW - 40.0, "공에 부딪쳐도 튕겨 나가지 않고 살짝 느려질 뿐이다(가장 느릴 때 %.0f%%)" % (slowest / Races.SPEED * 100.0))
	check(m.praised.size() == 3 and m.praised.has("우와!") and m.praised.has("잘했어요!"), "구간마다 칭찬 한마디: %s" % " ".join(m.praised))
	check(waited and before_line, "친구들이 결승선 앞에서 멈춰 나를 기다린다")
	await wait(0.6)
	touch(center(m.button), false)
	check(m.friends.all(func(f: Node2D) -> bool: return absf(f.position.x - m.car.position.x) < 320.0), "함께 결승선을 넘는다")
	await shot("together")
	await until(func() -> bool: return m.done, 8.0)
	check(m.podium != null, "모두 함께 시상대에서 축하한다(등수 없음)")


func reward() -> void:
	await wait(1.3)
	await shot("sticker")
	check(GameState.race_stickers == {"flag": 1}, "완주하면 스티커 한 장: 깃발")
	check(GameState.coins == 30 + Data.FIRST_COINS and GameState.stickers == 5 + Data.FIRST_STICKERS, "미션 보상은 전과 같다: 처음 코인 %d, 별 %d" % [Data.FIRST_COINS, Data.FIRST_STICKERS])
	await until(func() -> bool: return main.in_village() and not main.switching, 12.0)
	await wait(1.4)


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
	check(GameState.clear_mission("racing", "signal").race_sticker == "balloon", "신호등 출발도 스티커를 준다")
	check(GameState.clear_mission("garage", "tire").race_sticker == "", "다른 마을의 미션은 주지 않는다")
	for i in 6:
		GameState.clear_mission("racing", "run")
	check(GameState.race_stickers.size() == 8, "여덟 번 완주하면 다 모은다")
	var more: String = GameState.clear_mission("racing", "run").race_sticker
	check(more == "flag" and GameState.race_stickers.flag == 2, "다 모으면 같은 스티커의 수가 는다")
	check(GameState.coins - coins == Data.FIRST_COINS + Data.AGAIN_COINS * 8, "다시 달리면 전처럼 코인 %d개씩(길 위의 코인은 그 셋을 채우는 것)" % Data.AGAIN_COINS)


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
