extends "res://tests/flow_helper.gd"
## v1.2 완료 기준: 거리의 소품과 돌아다니는 친구들, 인사, 하루 일과, 마을 사건, 업적 카드, 차고 마당, 감정이 다른 목소리, 저장.

const Streets := preload("res://data/street_data.gd")
const Yards := preload("res://data/yard_data.gd")
const Cards := preload("res://data/card_data.gd")
const Scenery := preload("res://scripts/scenery.gd")
const MapSky := preload("res://scripts/map_sky.gd")
const Iso := preload("res://scripts/iso.gd")
const Strollers := preload("res://scripts/strollers.gd")
const SAVE := '{"version":1,"coins":30,"stickers":3,"unlocked":["garage","racing","tuning","cinema","study"],"car":"bus","garage":{"basic":{},"bus":{}},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"trophies":[],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st9"
	SaveStore.key = "test-stage9"
	Scenery.pretend = "spring"
	data()
	voices()
	SaveStore.write(SAVE)
	GameState.load_game()
	check(GameState.cards == ["garage"] and GameState.cards_new == ["garage"], "예전 저장: 이미 한 만큼의 카드는 조용히 받아 둔다")
	await start()
	await village()
	for id: String in Streets.CHORES:
		await story(id)
	await chores()
	await album()
	await yard()
	await saving()
	finish_test()


func data() -> void:
	var bad: Array[String] = []
	for v in World.VILLAGES:
		var id: String = v.id
		if Streets.CHORES[id].size() not in [1, 2] or not Streets.STORIES.has(id) or Streets.TALKS[id].size() < 2 or Streets.PROPS.lane[id].size() < 2 or Streets.PROPS.street[id].size() < 2:
			bad.append(id)
	check(bad.is_empty(), "마을마다 작은 일 1~2개, 사건 하나, 이야기, 거리 소품이 있다 %s" % str(bad))
	for season: String in Scenery.Data.SEASONS:
		Scenery.pretend = season
		for place: String in Scenery.Data.PLACES:
			for art: String in ["street", "lane"]:
				var s := Scenery.new(place, false, art)
				if s.count() > Scenery.Data.MOST:
					bad.append("%s %s" % [season, place])
				s.free()
		var sky := MapSky.new()
		if sky.count() > Scenery.Data.MOST:
			bad.append("%s 지도 %d" % [season, sky.count()])
		sky.free()
	Scenery.pretend = "spring"
	check(bad.is_empty(), "네 계절 모두 움직이는 그림은 화면마다 %d개까지 %s" % [Scenery.Data.MOST, str(bad)])


func voices() -> void:
	var moods := {}
	var who := {}
	var chars := {}
	for line: Dictionary in Sound.LINES.data:
		moods[line.mood] = moods.get(line.mood, 0) + 1
		who[line.who] = true
		if line.mood in ["guide", "joy", "praise"] and line.who == "guide" and not line.has("say"):
			var n: int = line.text.replace(" ", "").length()
			var pace := n / (load("res://assets/voice/%s.ogg" % line.id) as AudioStream).get_length()
			chars[line.id] = pace
	check(who.keys().size() == 6 and ["joy", "wow", "praise", "guide"].all(func(m: String) -> bool: return moods.get(m, 0) >= 8), "목소리 여섯, 대사마다 감정: 기쁨·놀람·칭찬·안내 %s" % str(moods))
	check(chars.values().max() < 8.5, "안내자는 1초에 여덟 글자를 넘지 않는다(가장 빠른 말 %.1f)" % chars.values().max())
	var missing: Array[String] = []
	var words: Array = Streets.HELLOS.values().reduce(func(all: Array, a: Array) -> Array: return all + a, [])
	for c in Cards.CARDS:
		words.append(c.name + "!")
	for id: String in Streets.CHORES:
		words.append_array(Streets.TALKS[id].map(func(t: Array) -> String: return t[1]) + Streets.CHORES[id].map(func(c: Dictionary) -> String: return c.words))
	for w: String in words:
		if not Sound._lines.has(w):
			missing.append(w)
	check(missing.is_empty(), "인사, 이야기, 일, 카드 이름마다 음성이 있다 %s" % str(missing))


func village() -> void:
	await visit("racing")
	var s: Node2D = main.screen
	var f: Strollers = s.friends
	check(f.cars.size() == 2, "마을에 친구 자동차 둘이 나와 있다")
	var who: String = f.cars.keys()[0]
	var from: Vector2 = f.cars[who].position
	await until(func() -> bool: return Iso.distance(f.cars[who].position, from) > 60.0, 6.0)
	check(true, "친구들이 마을 안을 돌아다닌다")
	f.wait_for(who, 3.0)
	await wait(0.1)
	tap(f.cars[who].get_global_transform_with_canvas() * Vector2(0, -150))
	await wait(0.4)
	check(f.bubble.visible and Sound._speaker.playing, "마을에서 친구를 누르면 말풍선과 목소리로 인사한다")
	check(s.street_button.badge != null, "산책길에 할 일이 있으면 하트가 붙는다")
	await shot("village")
	tap(center(s.street_button))
	await until(func() -> bool: return main.place == "street" and not main.switching, 3.0)
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	check(main.village_id == "racing", "뒤로 가면 마을로 돌아온다")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.place == "map" and not main.switching, 3.0)


func story(id: String) -> void:
	main.village_id = id
	main.go_street()
	await until(func() -> bool: return main.place == "street" and not main.switching, 3.0)
	var s: Node2D = main.screen
	var stickers: int = GameState.stickers
	var taps := 0
	while s.story and not GameState.stories.has(id) and taps < 12:
		await until(func() -> bool: return not s.story.targets.is_empty() or GameState.stories.has(id), 14.0)
		if GameState.stories.has(id) or s.story.targets.is_empty():
			break
		await wait(0.3)
		if taps == 0:
			await shot("story_" + id)
		var t: Node2D = s.story.targets[0]
		var up: float = 120.0 if t.has_method("cheer") else t.tall * (0.5 - t.foot)
		tap(t.get_global_transform_with_canvas() * Vector2(0, -up))
		taps += 1
		if taps == 3 or (id == "study" and taps == 1):
			await wait(2.0)
			await shot("story_%s_2" % id)
		await wait(0.1)
	await until(func() -> bool: return not s.done.is_empty(), 12.0)
	check(GameState.stories.has(id) and GameState.stickers == stickers + 1 and taps in [1, 2, 3], "%s 사건: %d번 눌러 도와주고 별 스티커 하나를 받는다" % [id, taps])
	await shot("street_" + id)


func chores() -> void:
	check("helper" in GameState.cards, "사건 다섯을 모두 도우면 '친구 도우미' 카드를 받는다")
	for id: String in ["racing", "tuning"]:
		main.village_id = id
		main.go_street()
		await until(func() -> bool: return main.place == "street" and not main.switching and main.screen.village == id, 3.0)
		var s: Node2D = main.screen
		await until(func() -> bool: return not s.done.is_empty(), 4.0)
		var coins: int = GameState.coins
		if id == "racing":
			for friend: String in s.friends.cars:       # 친구를 누르면 인사하므로 화면 밖에 세워 둔다
				s.friends._plans[friend].rest = 3.0
				s.friends.cars[friend].position = Vector2(-900, 700)
			await get_tree().process_frame
			var spot := Iso.to_screen(Vector2(0, -1))
			tap(s.get_global_transform_with_canvas() * spot)
			await wait(1.6)
			check(s.car.position.distance_to(spot) < 3.0, "길을 누르면 내 자동차가 바로 그 자리로 달려간다")
		for thing: Node2D in s.things[0].duplicate():
			tap(thing.get_global_transform_with_canvas() * Vector2(0, -thing.tall * (0.5 - thing.foot)))
			await wait(0.3)
			if id == "tuning":
				await shot("water")
				await wait(0.9)
		await until(func() -> bool: return GameState.chore_done(id, 0), 5.0)
		check(GameState.coins == coins + Streets.CHORES[id][0].coins, "%s 작은 일을 마치면 코인 %d개" % [id, Streets.CHORES[id][0].coins])
		check(GameState.finish_chore(id, 0) == 0, "%s 같은 일로 코인을 두 번 받지 않는다" % id)
		coins = GameState.coins
		s.drive(Iso.to_screen(Vector2(-1, 4)))
		await wait(1.5)
		for who: String in s.friends.cars.keys().slice(0, 2):
			s.friends.wait_for(who, 3.0)
			s.friends._talking = null
			var plan: Dictionary = s.friends._plans[who]
			plan.route = s.friends._routes[0 if who == s.friends.cars.keys()[0] else 1]
			plan.at = plan.route.get_baked_length() * 0.35
			s.friends.cars[who].position = plan.route.sample_baked(plan.at)
			await wait(0.1)
			for twice in 2:              # 같은 친구를 두 번 눌러도 한 번으로 센다
				tap(s.friends.cars[who].get_global_transform_with_canvas() * Vector2(0, -110))
				await wait(0.2)
			if who == s.friends.cars.keys()[0]:
				await shot("hello_" + id)
				check(s.done[1] == 1 and s.friends.bubble.visible, "%s 인사는 친구마다 한 번 센다" % id)
			await wait(0.3)
		check(GameState.chore_done(id, 1) and GameState.coins == coins + 1, "%s 친구들에게 인사하면 코인 1개" % id)
	check(GameState.tally == {"pick": 3, "water": 3, "greet": 4}, "한 일의 수를 센다 %s" % str(GameState.tally))
	GameState.clear_mission("racing", "drive")
	check(not GameState.chore_done("racing", 0) and GameState.chore_done("tuning", 0), "레이싱마을 미션을 하면 그 마을에 새 일이 생긴다")
	var many: int = GameState.cards.size()
	for i in 12:
		GameState.count_up("pick")
	check(GameState.cards.size() == many + 1 and "pick" in GameState.cards, "열다섯 개를 주우면 '모으기 대장' 카드")
	await wait(0.8)
	await shot("toast")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)


func album() -> void:
	check(main.hud.cards.visible, "마을에 업적 카드 버튼이 있다")
	await until(func() -> bool: return main.toasts.is_empty(), 25.0)
	tap(center(main.hud.cards))
	await wait(0.5)
	var a: Control = main.album
	check(is_instance_valid(a) and a.buttons.size() == 12 and GameState.cards_new.is_empty(), "업적 카드 열두 장이 보이고 새 표시가 지워진다")
	tap(center(a.buttons.helper))
	await wait(0.2)
	check(Sound.spoken == "친구 도우미!", "카드를 누르면 이름을 말해 준다")
	await shot("album")
	press(KEY_ESCAPE)
	await wait(0.3)
	check(not is_instance_valid(a) and main.in_village(), "뒤로 가기는 카드 화면만 닫는다")


func yard() -> void:
	main.village_id = "tuning"
	main.go_mission("mine")
	await until(func() -> bool: return main.place == "mission" and not main.switching, 3.0)
	tap(center(main.screen.yard_button))
	await until(func() -> bool: return not main.switching and "spots" in main.screen, 3.0)
	var y: Node2D = main.screen
	await wait(0.5)
	GameState.coins = 13
	tap(center(y.cards.fountain))
	await wait(0.2)
	check(y.buy_button.visible and GameState.decor.is_empty(), "장식을 누르면 먼저 놓아 보고 값을 보여 준다")
	tap(center(y.buy_button))
	await wait(1.0)
	check(GameState.decor == ["fountain"] and GameState.yard.values() == ["fountain"] and GameState.coins == 5, "코인으로 사면 차고 옆에 놓인다")
	tap(center(y.cards.planter))
	await wait(0.2)
	tap(center(y.buy_button))
	await wait(1.0)
	tap(center(y.cards.tree))
	await wait(0.2)
	tap(center(y.buy_button))
	await wait(0.3)
	check(GameState.coins == 2 and y.earn_button.visible and GameState.decor.size() == 2, "모자라면 벌칙 없이 코인을 벌 곳을 알려 준다")
	tap(center(y.cards.fountain))
	await wait(0.2)
	check(y.holding == "fountain", "산 장식을 누르면 집는다")
	await shot("yard_move")
	tap(center(y.spots[4]))
	await wait(0.3)
	check(GameState.yard.get(4) == "fountain" and GameState.yard.size() == 2, "자리를 누르면 그리로 옮긴다")
	tap(center(y.spots[4]))
	await wait(0.2)
	tap(center(y.spots[1]))
	await wait(0.3)
	check(GameState.yard.get(1) == "fountain" and GameState.yard.size() == 2 and GameState.decor.size() == 2, "다른 장식이 있는 자리면 서로 바꾼다")
	GameState.coins = 40
	for d in Yards.DECOR:
		GameState.buy_decor(d.id, y.free_spot())
	y._refresh()
	check("yard" in GameState.cards and GameState.yard.size() == Yards.SPOTS.size(), "넷을 사면 '꾸미기 대장' 카드. 자리가 모자란 장식은 상자에 남는다")
	await wait(0.3)
	await shot("yard")


func saving() -> void:
	var what := func() -> Array: return [GameState.tally.duplicate(), GameState.chores_done.duplicate(), GameState.stories.duplicate(), GameState.decor.duplicate(), GameState.yard.duplicate(), GameState.cards.duplicate()]
	var before: Array = what.call()
	GameState.load_game()
	var after: Array = what.call()
	for all: Array in [before, after]:
		for part: Variant in all:
			if part is Array:
				part.sort()
	check(after == before, "한 일·사건·카드·마당이 저장되고 다시 켜도 그대로다")
	SaveStore.write('{"version":1,"coins":3,"unlocked":["garage"],"tally":[1],"chores_done":{"a":1},"stories":["없는 마을",3],"decor":["bench","모름"],"yard":{"0":"bench","1":"bench","99":"bench"},"cards":"x"}')
	GameState.load_game()
	check(GameState.coins == 3 and GameState.decor == ["bench"] and GameState.yard == {0: "bench"} and GameState.stories.is_empty() and GameState.tally.pick == 0, "망가진 저장 값은 버리고 나머지는 살린다")
