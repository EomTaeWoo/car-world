extends "res://tests/flow_helper.gd"
## 단계 4 완료 기준을 실제 터치·키 입력으로 확인한다: 간식 사 먹기, 코인 부족 안내, 도감, 영상, 공부마을 해금.
## 단계 3까지 마친 저장(간식 항목이 없던 때의 것)에서 시작한다.

const Snacks := preload("res://data/snack_data.gd")
const STAGE3_SAVE := '{"version":1,"coins":0,"stickers":5,"unlocked":["garage","racing","tuning","cinema"],"car":"truck","car_color":"red","garage":{"basic":{"color":"blue","sticker":"none","wheel":"basic"},"truck":{"color":"red","sticker":"heart","wheel":"flower"}},"items":["wheel/flower"],"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash","racing/run","racing/signal"],"trophies":["trophy_run","trophy_signal"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st4"
	SaveStore.key = "test-stage4"
	SaveStore.write(STAGE3_SAVE)
	GameState.load_game()
	check(Snacks.SNACKS.size() >= 6 and Snacks.SNACKS.all(func(s: Dictionary) -> bool: return s.price >= 1 and s.price <= 5), "간식이 6종 이상이고 1~5코인이다 (%d종)" % Snacks.SNACKS.size())
	await start()
	check(GameState.look() == {"color": "red", "sticker": "heart", "wheel": "flower", "car": "truck"} and GameState.snacks.is_empty(), "단계 3의 저장에서 이어진다")
	await visit("cinema")
	check(main.screen.cards.keys() == ["snack", "album", "movie"] and main.screen.bubble.visible, "자동차극장: 카드 3장과 안내자 말풍선")
	await shot("village")
	await movie()
	await short()
	await eat()
	await opened()
	await album()
	await all()
	await saves()
	finish_test()


## 영상은 간식을 먹지 않아도 볼 수 있다
func movie() -> void:
	await enter("movie")
	var m: Node2D = main.screen
	var seen := {}
	for id: String in ["dance", "race", "stars"]:
		await until(func() -> bool: return m.scene == Snacks.MOVIE.map(func(s: Dictionary) -> String: return s.id).find(id), 10.0)
		var spots := func() -> Array: return m._actors.map(func(a: Node2D) -> Vector2: return a.position)
		var before: Array = spots.call()
		await wait(2.7)
		seen[id] = spots.call() != before
		await shot("movie_%s" % id)
	check(seen == {"dance": true, "race": true, "stars": true}, "영상: 춤, 달리기, 별밤 장면에서 자동차들이 움직인다")
	await until(func() -> bool: return main.in_village() and not main.switching, 9.0)
	check(m == null or not is_instance_valid(m) or m.done, "영상이 끝나면 마을로 돌아온다")
	await wait(1.4)
	await enter("movie")
	tap(center(main.screen.skip))
	await until(func() -> bool: return main.in_village() and not main.switching, 2.0)
	check(main.in_village(), "영상을 건너뛸 수 있다")
	check(not Sound._voices.any(func(v: AudioStreamPlayer) -> bool: return v.playing and v.stream == Sound._streams.movie), "건너뛰면 음악도 멈춘다")
	await wait(1.4)
	await enter("movie")
	await wait(0.5)
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 2.0)
	check(main.in_village(), "뒤로 가기로도 나온다")
	await wait(1.4)


func short() -> void:
	await enter("snack")
	var m: Node2D = main.screen
	check(m.cards.size() == Snacks.SNACKS.size() and m.buy_button.visible and m.buy_button.price == 1, "간식 가게: 간식과 값이 보인다")
	await wait(0.5)
	tap(center(m.buy_button))
	await wait(0.5)
	check(GameState.coins == 0 and GameState.snacks.is_empty() and not GameState.is_unlocked("study") and not m.busy, "코인이 모자라면 살 수 없다")
	check(m.bubble.pictures.size() == 2 and m.earn_button.visible, "모자란다는 그림 안내와 미션으로 가는 버튼이 나온다")
	await shot("short")
	tap(center(m.earn_button))
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	check(main.village_id == "racing", "버튼을 누르면 미션이 있는 마을로 간다")
	await wait(1.6)


func eat() -> void:
	GameState.add_coins(10)
	back()
	await wait(0.9)
	await visit("cinema")
	await enter("snack")
	var m: Node2D = main.screen
	tap(center(m.cards.icecream))
	await wait(0.5)
	check(m.chosen == "icecream" and GameState.coins == 10 and m.buy_button.price == 3, "카드를 누르면 사지 않고 먼저 보여 준다")
	await shot("snack")
	var munched: int = Sound.counts.get("munch", 0)
	tap(center(m.buy_button))
	tap(center(m.buy_button))            # 두 번 눌러도 한 번만 산다
	check(GameState.coins == 7 and GameState.snacks == {"icecream": 1}, "아이스크림을 사면 코인 3개가 나가고 도감에 남는다")
	await until(func() -> bool: return m.bites == 1, 4.0)
	var smiled := false
	for i in 8:
		smiled = smiled or m.car._happy > 0.0
		await get_tree().process_frame
	await shot("eating")
	await until(func() -> bool: return m.bubble.visible, 4.0)
	check(smiled and m.bites == Snacks.BITES and Sound.counts.munch - munched == Snacks.BITES and m.car._happy > 0.0, "세 입에 냠냠 먹고 기뻐한다(표정과 소리)")
	await wait(0.3)
	await shot("yum")
	await until(func() -> bool: return main.place == "map" and not main.switching, 5.0)


func opened() -> void:
	check(GameState.is_unlocked("study") and main.screen.icons.study.locked, "간식을 사 먹으면 공부마을이 열리고 월드맵에서 자물쇠가 풀린다")
	await until(func() -> bool: return not main.screen.icons.study.locked, 5.0)
	await wait(0.5)
	check(main.screen.bubble.visible and GameState.to_celebrate == "", "축하 연출은 한 번만 한다")
	await shot("opened")
	await visit("study")
	check(main.screen.cards.is_empty() and main.screen.bubble.visible, "공부마을은 곧 열린다고 안내한다")
	back()
	await wait(0.9)


func album() -> void:
	await visit("cinema")
	await enter("album")
	var m: Node2D = main.screen
	check(m.cards.icecream.caption == "아이스크림" and not m.cards.icecream.shadow and m.cards.cake.shadow and m.cards.cake.caption == "?" and not m.buy_button.visible,
		"도감: 먹은 간식은 그림, 못 먹은 간식은 그림자")
	await wait(0.4)
	await shot("album")
	tap(center(m.cards.cake))
	await wait(0.2)
	check(m.bubble.text == "간식 가게에서 만나요!", "못 먹은 간식을 누르면 가게를 알려 준다")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 2.0)
	await wait(1.4)


## 나머지를 모두 먹어 도감을 채운다. 해금이 끝난 뒤에는 가게에 남는다. 키보드로도 산다.
func all() -> void:
	GameState.add_coins(50)
	await enter("snack")
	var m: Node2D = main.screen
	for entry in Snacks.SNACKS:
		if entry.id == "icecream":
			continue
		m.cards[entry.id].grab_focus()
		press(KEY_ENTER)
		await wait(0.1)
		m.buy_button.grab_focus()
		press(KEY_ENTER)
		if entry.id == "cake":           # 먹는 도중에 나가도 남는다
			break
		await until(func() -> bool: return not m.busy, 7.0)
	check(main.screen == m and GameState.snacks.size() == Snacks.SNACKS.size() and GameState.coins == 57 - 18, "간식 8종을 모두 먹었다(키보드)")
	await wait(0.2)
	back()
	await until(func() -> bool: return main.in_village() and not main.switching, 2.0)
	await wait(1.4)
	await enter("album")
	check(main.screen.bubble.text == "도감을 다 모았어요!" and main.screen.cards.values().all(func(c: Control) -> bool: return not c.shadow), "도감을 다 채우면 축하한다")
	await wait(0.6)
	await shot("album_full")


func saves() -> void:
	var before := SaveStore.read()
	GameState.snacks = {}
	GameState.load_game()
	check(GameState.snacks.size() == 8 and GameState.snacks.icecream == 1 and GameState.is_unlocked("study") and GameState.car == "truck", "다시 켜도 도감과 해금이 남아 있다")
	GameState.ride("truck")
	check(SaveStore.read() == before, "불러왔다 다시 저장해도 같다")
	SaveStore.write('{"coins":4,"snacks":{"popcorn":2,"cake":"많이","없는것":3,"candy":-1}}')
	GameState.load_game()
	check(GameState.snacks == {"popcorn": 2} and GameState.coins == 4, "깨진 도감 저장은 그 항목만 버린다")


func back() -> void:
	tap(center(main.hud.back))
