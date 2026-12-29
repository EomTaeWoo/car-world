extends "res://tests/flow_helper.gd"
## 단계 5 완료 기준을 실제 터치·키 입력으로 확인한다: 공부마을 미션 3종, 틀려도 다시 하기, 보상, 마을 5개 축하.
## 단계 4까지 마친 저장(마을 축하 항목이 없던 때의 것)에서 시작한다.

const STAGE4_SAVE := '{"version":1,"coins":4,"stickers":5,"unlocked":["garage","racing","tuning","cinema","study"],"car":"truck","car_color":"red","garage":{"basic":{"color":"blue","sticker":"none","wheel":"basic"},"truck":{"color":"red","sticker":"heart","wheel":"flower"}},"items":["wheel/flower"],"snacks":{"popcorn":1},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash","racing/run","racing/signal"],"trophies":["trophy_run","trophy_signal"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st5"
	SaveStore.key = "test-stage5"
	SaveStore.write(STAGE4_SAVE)
	GameState.load_game()
	await start()
	check(main.place == "map" and not GameState.finale_waiting(), "단계 4의 저장에서 이어진다")
	await visit("study")
	check(main.screen.cards.keys() == ["count", "shape", "sign"] and main.screen.bubble.text == "몇 개인지 세어 봐요!", "공부마을: 카드 3장과 안내자 말풍선")
	await shot("village")
	await count()
	await shape()
	await signs()
	await finale()
	await again()
	await saves()
	finish_test()


func ready_round(m: Node2D, n: int) -> void:
	await until(func() -> bool: return m.round_index == n and not m.busy, 12.0)
	await wait(0.9)


func answer(m: Node2D, right: bool) -> Control:
	for c: Control in m.choices:
		if (c.get_meta("value") == m.target) == right:
			return c
	return null


func count() -> void:
	await enter("count")
	var m: Node2D = main.screen
	var honest := true
	var seen: Array[int] = []
	for n in m.Data.COUNT_ROUNDS.size():
		await ready_round(m, n)
		var ask: Dictionary = m.Data.COUNT_ROUNDS[n]
		var values: Array = m.choices.map(func(c: Control) -> int: return c.number)
		honest = honest and m.things.size() == m.target and values.size() == 3 and m.target in values and values.min() >= 1 and values.max() <= 5 \
			and m.target >= ask.from and m.target <= ask.to and values.all(func(v: int) -> bool: return values.count(v) == 1)
		seen.append(m.target)
		if n == 0:
			for i in m.things.size():        # 하나씩 눌러 센다
				tap(m.things[i].get_global_transform_with_canvas().origin - Vector2(0, 60))
				await wait(0.1)
			check(m.counted.size() == m.target, "누르면 하나씩 세어진다 (%d)" % m.target)
			var before := [GameState.coins, GameState.stickers]
			tap(center(answer(m, false)))
			await wait(0.2)
			check(m.round_index == 0 and not m.busy and m.bubble.text == "같이 세어 봐요!" and [GameState.coins, GameState.stickers] == before, "틀리면 잃는 것 없이 같이 세어 본다")
			tap(center(answer(m, false)))
			await wait(0.2)
			check(answer(m, true).pulse and not answer(m, false).pulse, "두 번 틀리면 정답이 살짝 움직인다")
		if n == 2:
			await shot("count_cars")
		if n == 3:
			await shot("count_wheels")
		if n == 1:                           # 키보드로도 고른다
			answer(m, true).grab_focus()
			press(KEY_ENTER)
		else:
			tap(center(answer(m, true)))
	check(honest, "숫자 세기: 그림 수와 정답이 같고 보기는 1~5 %s" % str(seen))
	await reward("count", 9, 6)


func shape() -> void:
	await enter("shape")
	var m: Node2D = main.screen
	var honest := true
	for n in m.Data.SHAPE_ROUNDS.size():
		await ready_round(m, n)
		var ask: Dictionary = m.Data.SHAPE_ROUNDS[n]
		var values: Array = m.choices.map(func(c: Control) -> String: return c.get_meta("value"))
		honest = honest and values.size() == ask.choices and values.count(m.target) == 1 and values.all(func(v: String) -> bool: return values.count(v) == 1)
		if n < 2:                            # 색만, 모양만 다르다
			honest = honest and values.all(func(v: String) -> bool: return v.get_slice("/", 1 - n) == m.target.get_slice("/", 1 - n))
		await shot("shape_%d" % n)
		if n == 0:
			tap(center(answer(m, false)))
			await wait(0.2)
			check(m.round_index == 0 and not m.busy and GameState.coins == 9, "색깔·모양: 틀리면 다시 고른다")
		tap(center(answer(m, true)))
	check(honest, "색깔·모양: 처음엔 색만, 다음엔 모양만 다르고 정답은 하나")
	await reward("shape", 14, 7)


func signs() -> void:
	await enter("sign")
	var m: Node2D = main.screen
	var seen := {}
	var explained := true
	for n in m.Data.SIGN_ROUNDS.size():
		await ready_round(m, n)
		seen[m.target] = m.choices.size()
		if n == 0:
			tap(center(answer(m, false)))
			await wait(0.2)
			check(m.round_index == 0 and not m.busy and GameState.coins == 14, "표지판: 틀리면 다시 고른다")
		if n == 3:
			await shot("sign")
		var words: String = m.Data.SIGNS[m.target]
		tap(center(answer(m, true)))
		await wait(1.8)
		explained = explained and m.bubble.text == words and m.board.get_child_count() == 2
		await shot("sight_%d" % n)
	check(seen.size() == 4 and explained, "표지판: 서로 다른 표지판 4개, 맞히면 뜻 그림이 나온다")
	await until(func() -> bool: return m.done, 8.0)
	check(GameState.is_cleared("study", "sign") and GameState.coins == 19 and GameState.stickers == 8, "표지판 보상: 코인 19, 별 8")


func finale() -> void:
	await until(func() -> bool: return main.place == "finale" and not main.switching, 8.0)
	var f: Node2D = main.screen
	check(GameState.finale_seen, "마을 5개를 모두 깨면 축하 화면이 나온다")
	await until(func() -> bool: return f.next.visible, 12.0)
	check(f.stamps == 5 and f.stars == 8, "축하: 마을 도장 5개와 별 스티커 총개수 8")
	await wait(1.0)
	await shot("finale")
	tap(center(f.next))
	await until(func() -> bool: return main.place == "map" and not main.switching, 3.0)
	check(main.place == "map", "축하가 끝나면 월드맵으로 간다")


func again() -> void:
	await wait(0.3)
	await visit("study")
	check(main.screen.bubble.text == "참 잘했어요!" and main.screen.cards.values().all(func(c: Control) -> bool: return c.badge != null), "다 깬 마을에는 별이 붙는다")
	await enter("shape")
	var m: Node2D = main.screen
	for n in m.Data.SHAPE_ROUNDS.size():
		await ready_round(m, n)
		tap(center(answer(m, true)))
	await reward("shape", 22, 8)
	await enter("count")
	await wait(1.0)
	tap(center(answer(main.screen, false)))      # 세는 도중에 나간다
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 2.0)
	await wait(1.4)
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.place == "map" and not main.switching, 2.0)
	check(main.place == "map" and GameState.coins == 22, "다시 하면 코인 3개, 축하 화면은 다시 나오지 않는다")


func saves() -> void:
	var before := SaveStore.read()
	GameState.load_game()
	GameState.ride("truck")
	check(SaveStore.read() == before and GameState.finale_seen and GameState.cleared.size() == 8, "다시 켜도 남아 있다")
	GameState.finale_seen = false                # 보상만 받고 껐다
	await start()
	check(main.place == "finale", "축하를 보기 전에 껐으면 다음에 켤 때 보여 준다")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.place == "map" and not main.switching, 2.0)
	check(main.place == "map", "축하 화면에서 뒤로 가기")
	await wait(0.5)
	GameState.finale_seen = false
	GameState.snacks = {}
	check(not GameState.finale_waiting(), "하나라도 안 한 마을이 있으면 축하하지 않는다")


func reward(id: String, coins: int, stickers: int) -> void:
	await until(func() -> bool: return main.in_village() and not main.switching, 16.0)
	await wait(1.4)
	check(GameState.is_cleared("study", id) and GameState.coins == coins and GameState.stickers == stickers
		and main.hud.coin_label.text == str(coins) and main.hud.sticker_label.text == str(stickers), "%s 보상: 코인 %d, 별 %d" % [id, coins, stickers])
