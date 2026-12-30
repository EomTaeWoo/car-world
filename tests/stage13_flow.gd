extends "res://tests/flow_helper.gd"
## v1.6 완료 기준: 마을별 미션의 손맛(눌림과 펴짐, 조각, 겹소리), 레이싱의 잔상과 느린 순간, 코인과 축하.
## 조각의 상한과 3세 기준(짧고 부드럽게, 틀려도 벌칙 없음)도 함께 본다.

const Feel := preload("res://data/juice_data.gd")
const Juice := preload("res://scripts/juice.gd")
const Sparks := preload("res://scripts/sparks.gd")
const Burst := preload("res://scripts/burst.gd")
const Snacks := preload("res://data/snack_data.gd")
const SAVE := '{"version":1,"coins":90,"stickers":8,"unlocked":["garage","racing","tuning","cinema","study"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"trophies":[],"stories":["garage","racing","tuning","cinema","study"],"to_celebrate":""}'

var _most := 0                           # 떠 있던 조각이 가장 많았던 때


func _ready() -> void:
	prefix = "st13"
	SaveStore.key = "test-stage13"
	SaveStore.write(SAVE)
	GameState.load_game()
	await parts()
	await start()
	await tire()
	await fuel()
	await wash()
	await run()
	await signal_light()
	await shop()
	await dress()
	await snack()
	await study()
	check(_most > 60 and _most <= Feel.BITS_MOST, "조각은 폭죽까지 합쳐 %d개를 넘지 않는다(가장 많을 때 %d개)" % [Feel.BITS_MOST, _most])
	finish_test()


func _process(_delta: float) -> void:
	_most = maxi(_most, Burst.alive)


## 도우미만 따로
func parts() -> void:
	var box := Node2D.new()
	box.scale = Vector2(2, 2)
	add_child(box)
	Juice.squash(box, 9.0)
	var widest := 0.0
	for i in 8:
		await get_tree().process_frame
		widest = maxf(widest, box.scale.x / 2.0)
	Juice.squash(box, 0.2)               # 출렁이는 도중에 또 불러도
	await wait(0.6)
	check(widest > 1.05 and widest <= 1.0 + Feel.SQUASH_MOST + 0.001 and box.scale.is_equal_approx(Vector2(2, 2)), "눌림은 %.0f%%까지, 겹쳐 불러도 원래 크기로 돌아온다" % (Feel.SQUASH_MOST * 100.0))
	box.queue_free()
	var s := Sparks.new()
	add_child(s)
	for kind: String in Feel.SPARKS:
		s.spray(kind, Vector2(500, 500), 40)
	check(s.bits.size() == Feel.SPARKS_MOST and Burst.alive == Feel.SPARKS_MOST, "미션의 조각은 한 화면에 %d개까지" % Feel.SPARKS_MOST)
	await wait(2.6)
	check(s.bits.is_empty() and Burst.alive == 0 and not s.is_processing(), "조각은 모두 사라지고 쉬는 동안에는 일하지 않는다")
	s.spray("star", Vector2.ZERO, 9)
	s.free()
	check(Burst.alive == 0, "화면을 떠나면 조각 수도 비운다")
	var missing := []
	for id: String in Feel.LAYERS:
		for part: Array in Feel.LAYERS[id]:
			if not Sound.Data.SFX.has(part[0]):
				missing.append(part[0])
	check(missing.is_empty() and Feel.LAYERS.values().all(func(l: Array) -> bool: return l.size() >= 2), "겹소리마다 소리가 둘 이상 겹친다 %s" % str(missing))


func go(village: String, id: String) -> Node2D:
	if main.place == "mission" and main.screen.done:      # 축하가 끝나면 저절로 돌아간다
		await until(func() -> bool: return main.place != "mission", 8.0)
	await until(func() -> bool: return not main.switching, 2.0)
	main.go_village(village)
	await until(func() -> bool: return main.in_village() and not main.switching and main.village_id == village, 4.0)
	main.go_mission(id)
	await until(func() -> bool: return main.place == "mission" and not main.switching, 4.0)
	return main.screen


func layered(id: String) -> int:
	return Sound.layered.get(id, 0)


func tire() -> void:
	var m: Node2D = await go("garage", "tire")
	await until(func() -> bool: return not m._busy, 5.0)
	m.choose(m.choices.filter(func(b: Control) -> bool: return b.get_meta("shape") == m.target)[0])
	var lift := 0.0
	var flat := 1.0
	var bolts := false
	for i in 105:
		await get_tree().process_frame
		lift = maxf(lift, m._lift)
		flat = maxf(flat, m._car.scale.x / m.CAR_SCALE)
		if m._bolts > 0.0 and m._bolts < 0.6 and not bolts:
			bolts = true
			await shot("tire")
	check(lift >= m.LIFT and bolts and flat > 1.05 and flat < 1.2 and layered("bolts") == 1, "타이어: 자동차가 들썩(%.0fpx), 볼트를 조이고, 내려앉아 출렁(%.0f%%)" % [lift, (flat - 1.0) * 100.0])
	check(m.sparks.seen.get("shine", 0) > 5 and m._lift == 0.0, "타이어: 끼운 자리가 반짝이고 자동차는 제자리에 선다")


func fuel() -> void:
	var m: Node2D = await go("garage", "fuel")
	await until(func() -> bool: return m._ready_to_fill, 4.0)
	touch(center(m.button), true)
	await wait(1.6)
	var round_belly: float = m._car.form
	await shot("fuel")
	await wait(1.9)
	touch(center(m.button), false)
	check(m.sparks.seen.get("soap", 0) > 15 and absf(round_belly) > 0.0 and layered("full") == 1 and m.sparks.seen.has("star"), "기름: 거품이 보글보글, 가득 차면 별과 겹소리로 축하")
	await shot("fuel_full")


func wash() -> void:
	var m: Node2D = await go("garage", "wash")
	await until(func() -> bool: return m._ready_to_wash, 4.0)
	var origin: Transform2D = m.get_global_transform_with_canvas()
	var sway := 0.0
	for i in m.DIRT.size():
		var at: Vector2 = m.STOP + m.DIRT[i]
		while m.dirt[i] > 0.0 and m._ready_to_wash:
			touch(origin * at, true)
			await get_tree().process_frame
			sway = maxf(sway, m._car.sway)
			touch(origin * at, false)
			await get_tree().process_frame
		if i == 4:
			await wait(0.12)
			await shot("wash")
	check(sway > 0.5 and layered("clean") >= 8 and m.sparks.seen.get("shine", 0) >= 16 and m.sparks.seen.get("drop", 0) > 5, "세차: 물방울과 거품, 닦인 자리마다 반짝, 자동차는 기분 좋게 흔들린다")
	await wait(0.7)
	await shot("rinse")
	await until(func() -> bool: return m.done, 5.0)
	check(layered("rinse") == 1, "세차: 물소리와 거품 소리가 겹친다")
	await wait(1.5)
	check(layered("party") == 1 and Sound._crowd.all(func(p: AudioStreamPlayer) -> bool: return p.playing), "미션을 마치면 팡파르와 함께 친구들이 외친다")
	await shot("party")
	var steps := {}
	var squashed := false
	var icon: Control = main.hud.get_node("Coins/Icon")
	var before: int = Sound.counts.get("coin", 0)
	while main.place == "mission":
		steps[Sound._coin_step] = true
		squashed = squashed or absf(icon.scale.x - 1.0) > 0.05
		await get_tree().process_frame
	check(Sound.counts.get("coin", 0) - before >= 3 and steps.size() >= 3 and squashed, "코인이 잇달아 닿으면 소리가 한 음씩 올라가고 동전 그림이 말랑하게 튄다")


func run() -> void:
	var m: Node2D = await go("racing", "run")
	var low := 0.0
	while not m.started:
		low = minf(low, m.car.form)
		if m._count == "1" and low < -Feel.CROUCH * 0.9 and not m.has_meta("shot"):
			m.set_meta("shot", true)
			await shot("ready")
		await get_tree().process_frame
	check(low <= -Feel.CROUCH * 0.95, "달리기: 셋 둘 하나 세는 동안 점점 웅크린다(%.0f%%)" % (-low * 100.0))
	var tall := 0.0
	for i in 12:
		await get_tree().process_frame
		tall = maxf(tall, m.car.form)
	check(tall > 0.1 and m.car.trail == 0.0, "달리기: 출발하며 쭉 펴지고(%.0f%%), 느릴 때는 잔상이 없다" % (tall * 100.0))
	var trail := 0.0
	var slowest := 1.0
	var real := 0.0
	while not m.done:
		if not m.finished:
			m._push()
		for i in 6:
			await get_tree().process_frame
			trail = maxf(trail, m.car.trail)
			slowest = minf(slowest, Engine.time_scale)
			if Engine.time_scale < 1.0:
				real += 1.0 / 60.0
			if m.car.trail > 0.9 and m.place > 2500.0 and not m.has_meta("trail"):
				m.set_meta("trail", true)
				await shot("trail")
			if m.finished and Engine.time_scale < 1.0 and not m.has_meta("slow"):
				m.set_meta("slow", true)
				await shot("finish")
	check(trail > 0.9 and m.car._ghosts.size() == Feel.TRAIL_FADE.size(), "달리기: 빨라지면 잔상 %d개가 따라온다" % m.car._ghosts.size())
	check(slowest <= Feel.SLOW + 0.01 and real > 0.2 and real < Feel.SLOW_TIME + 0.15 and Engine.time_scale == 1.0, "달리기: 결승선에서 %.2f초만 느려지고 제 빠르기로 돌아온다" % real)
	check(layered("launch") == 1 and layered("cross") == 1, "달리기: 출발과 도착에 바람 소리가 겹친다")


func signal_light() -> void:
	var m: Node2D = await go("racing", "signal")
	await until(func() -> bool: return m.light == "yellow", 6.0)
	await until(func() -> bool: return m.light == "green", 3.0)
	var low: float = m.car.form
	m._push()
	var tall := 0.0
	for i in 12:
		await get_tree().process_frame
		tall = maxf(tall, m.car.form)
	check(low < -0.1 and tall > 0.1 and m.sparks.seen.has("dust"), "신호등: 노란불에 웅크렸다가 초록불에 쭉 튀어 나간다")
	await shot("green")
	m.slow_motion()
	await get_tree().process_frame
	main.go_village("racing")
	await until(func() -> bool: return main.in_village() and not main.switching, 4.0)
	check(Engine.time_scale == 1.0, "느린 순간에 나가도 다른 화면은 제 빠르기다")


func shop() -> void:
	var m: Node2D = await go("tuning", "shop")
	m.choose("police")
	await wait(0.6)
	m._buy()
	await until(func() -> bool: return layered("fanfare") == 1, 3.0)
	m.car.ways_seen.clear()
	await wait(0.5)
	var lights := m.get_children().filter(func(n: Node) -> bool: return n.get_script() == m.ShowLight)
	check(lights.size() == 1 and lights[0].get_index() < m.car.get_index() and lights[0].strength() > 0.9, "새 자동차: 뒤에서 조명이 부드럽게 켜진다")
	await wait(0.3)
	await shot("new_car")
	check(m.car.ways_seen.size() >= 7 and m.sparks.seen.has("star"), "새 자동차: 한 바퀴 돌며 등장하고 별과 반짝이가 튄다")
	await until(func() -> bool: return not m.busy, 9.0)
	check(GameState.owns_car("police") and m.car.shown().car == "police", "새 자동차는 그대로 내 차고에 들어온다")


func dress() -> void:
	var m: Node2D = await go("tuning", "dress")
	m.open("sticker")
	var id: String = m.cards.keys().filter(func(k: String) -> bool: return k != "none" and k != GameState.look().sticker)[0]
	m.choose(id)
	var big := 0.0
	var thin := 9.0
	for i in 34:
		big = maxf(big, m.car._decor.pop.x)
		thin = minf(thin, m.car._decor.pop.y)
		if i == 9:
			await shot("sticker")
		await get_tree().process_frame
	check(big > 1.8 and thin < 0.9 and m.car._decor.pop == Vector2.ONE and layered("stick") == 1 and m.sparks.seen.has("shine"), "스티커: 크게 나타나 척 눌려 붙고 반짝인다")


func snack() -> void:
	var m: Node2D = await go("cinema", "snack")
	m.choose("popcorn")
	await wait(0.25)
	check(m.sparks.seen.get("popcorn", 0) >= 7 and layered("pop") >= 1, "팝콘: 톡톡 튄다")
	await shot("popcorn")
	await until(func() -> bool: return not m.busy, 3.0)
	m._buy()
	await until(func() -> bool: return m.bites == 1, 4.0)
	var cheek := 0.0
	for i in 26:
		cheek = maxf(cheek, m.car.cheek())
		if i == 9:
			await shot("munch")
		await get_tree().process_frame
	check(cheek >= Feel.CHEEK * 0.95 and cheek < Feel.CHEEK * 1.3, "간식: 볼이 볼록 부푼다")
	await until(func() -> bool: return m.sparks.seen.has("heart"), 3.0)
	await wait(0.4)
	await shot("hearts")
	check(layered("crunch") == Snacks.BITES and m.car.cheek() < 0.4, "간식: 입마다 아삭 소리가 겹치고, 다 먹으면 하트")
	await wait(1.0)
	check(m.car.cheek() == 0.0, "볼은 다시 들어간다")


func study() -> void:
	var m: Node2D = await go("study", "shape")
	await until(func() -> bool: return not m.busy, 3.0)
	await wait(0.6)
	var wrong: Control = m.choices.filter(func(b: Control) -> bool: return b.get_meta("value") != m.target)[0]
	var right: Control = m.choices.filter(func(b: Control) -> bool: return b.get_meta("value") == m.target)[0]
	var burst := Burst.alive
	var bad: int = Sound.counts.get("wrong", 0)
	m.choose(wrong)
	var tilt := 0.0
	for i in 30:
		tilt = maxf(tilt, absf(wrong.rotation))
		await get_tree().process_frame
	check(tilt > 0.03 and tilt < 0.08 and m.guide.mood() != "wow" and Sound.counts.get("wrong", 0) == bad and Burst.alive == burst and m.sparks.seen.is_empty(), "틀리면 카드만 부드럽게 흔들리고, 놀라거나 혼내지 않는다")
	m.choose(right)
	var wide := 1.0
	for i in 14:
		await get_tree().process_frame
		wide = maxf(wide, right.scale.x / right.scale.y)
		if i == 7:
			await shot("right")
	check(wide > 1.2 and m.sparks.seen.get("star", 0) >= 12 and layered("right") == 1, "맞히면 카드가 말랑하게 눌렸다 펴지고 별과 딩동 소리")
	await wait(0.75)
	await shot("slot")
