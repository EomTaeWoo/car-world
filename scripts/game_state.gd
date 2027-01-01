extends Node
## 저장되는 상태(autoload `GameState`): 코인, 별 스티커, 열린 마을, 내 자동차들과 꾸미기, 먹은 간식, 시작 의식, 깬 미션, 트로피.
## 값은 아래 함수로만 바꾼다. 바뀔 때마다 바로 저장하고 `changed`를 보낸다.

signal changed
signal card_earned(id: String)          # 업적 카드를 새로 받았다

const World := preload("res://data/world_data.gd")
const Missions := preload("res://data/mission_data.gd")
const Cars := preload("res://data/car_data.gd")
const Snacks := preload("res://data/snack_data.gd")
const Streets := preload("res://data/street_data.gd")
const Yards := preload("res://data/yard_data.gd")
const Races := preload("res://data/race_data.gd")
const Rush := preload("res://data/rush_data.gd")
const Cards := preload("res://data/card_data.gd")
const SaveStore := preload("res://scripts/save_store.gd")

var coins := 0
var stickers := 0
var unlocked: Array[String] = []
var garage := {Cars.FIRST_CAR: Cars.PLAIN.duplicate()}     # 가진 자동차 id → 꾸민 모습{"color", "sticker", "wheel"}
var car := Cars.FIRST_CAR                # 지금 타는 자동차
var items: Array[String] = []            # 코인으로 산 꾸미기("wheel/star" 꼴)
var snacks := {}                         # 먹어 본 간식 id → 먹은 횟수(도감)
var finale_seen := false                 # 마을 5개 축하를 보았는지
var car_color: String:                   # 지금 타는 자동차의 색
	get:
		return garage[car].color
	set(id):
		garage[car].color = id

var intro_done := false                  # 시작 의식을 마쳤는지
var cleared: Array[String] = []          # 깬 미션("garage/tire" 꼴)
var race: String = Missions.RACES[0].id  # 마지막에 고른 레이싱: run(무지개), cup(씽씽)
var race_stickers := {}                  # 레이싱마을에서 모은 스티커 id → 받은 횟수
var run_times: Array[Dictionary] = []    # 무지개 레이싱을 시간 안에 달린 기록 {"time": 초, "look": 그때의 자동차}. 빠른 차례로 Rush.TOP개까지
var trophies: Array[String] = []         # 모은 트로피
var to_celebrate := ""                   # 새로 열렸는데 월드맵에서 아직 축하하지 않은 마을

var tally := {"pick": 0, "water": 0, "greet": 0}     # 산책길에서 한 작은 일의 수
var chores_done: Array[String] = []      # 이번에 마친 작은 일("garage/0" 꼴). 미션을 하면 다시 생긴다
var stories: Array[String] = []          # 도와준 사건(마을 id)
var decor: Array[String] = []            # 산 마당 장식
var yard := {}                           # 놓은 자리 번호 → 장식 id
var cards: Array[String] = []            # 받은 업적 카드
var cards_new: Array[String] = []        # 받았지만 아직 카드 화면에서 보지 않은 것

var current_village := World.FIRST_VILLAGE   # 자동차가 서 있는 곳. 저장하지 않는다(켜면 늘 처음 마을에서 시작)


func _ready() -> void:
	load_game()


func add_coins(amount: int) -> void:
	coins = maxi(0, coins + amount)
	_commit()


func add_stickers(amount: int) -> void:
	stickers = maxi(0, stickers + amount)
	_commit()


func is_unlocked(id: String) -> bool:
	return id in unlocked


func unlock(id: String) -> void:
	if World.index_of(id) < 0 or is_unlocked(id):
		return
	unlocked.append(id)
	_commit()


func set_car_color(id: String) -> void:
	dress("color", id)


## 자동차 한 대의 모습. id를 주지 않으면 지금 타는 자동차
func look(id := car) -> Dictionary:
	return garage[id].merged({"car": id})


func owns_car(id: String) -> bool:
	return garage.has(id)


## 자동차를 산다. 산 자동차를 바로 타고, 처음 샀으면 다음 마을이 열린다. 코인이 모자라거나 이미 있으면 ok가 false
func buy_car(id: String) -> Dictionary:
	var result := {"ok": false, "opened": ""}
	var want := Cars.find(id)
	if want.is_empty() or owns_car(id) or coins < want.price:
		return result
	coins -= want.price
	garage[id] = Cars.PLAIN.merged({"color": want.color}, true)
	car = id
	result.ok = true
	result.opened = _open(Cars.OPENS)
	_commit()
	return result


## 간식을 사서 먹는다. first는 처음 먹어 본 간식인지. 처음 사 먹으면 다음 마을이 열린다.
func eat_snack(id: String) -> Dictionary:
	var result := {"ok": false, "first": false, "opened": ""}
	var want := Snacks.find(id)
	if want.is_empty() or coins < want.price:
		return result
	coins -= want.price
	result.ok = true
	result.first = not snacks.has(id)
	snacks[id] = snacks.get(id, 0) + 1
	result.opened = _open(Snacks.OPENS)
	_commit()
	return result


## 마을을 열고 월드맵에서 축하하게 한다. 이미 열려 있으면 빈 글. 저장은 부른 쪽이 한다.
func _open(id: String) -> String:
	if is_unlocked(id):
		return ""
	unlocked.append(id)
	to_celebrate = id
	return id


func ride(id: String) -> void:
	if owns_car(id):
		car = id
		_commit()


func owns_item(kind: String, id: String) -> bool:
	var want := Cars.item(kind, id)
	return not want.is_empty() and (want.price == 0 or "%s/%s" % [kind, id] in items)


## 꾸미기를 사서 지금 타는 자동차에 바로 붙인다
func buy_item(kind: String, id: String) -> bool:
	var want := Cars.item(kind, id)
	if want.is_empty() or owns_item(kind, id) or coins < want.price:
		return false
	coins -= want.price
	items.append("%s/%s" % [kind, id])
	garage[car][kind] = id
	_commit()
	return true


## 가진 꾸미기를 지금 타는 자동차에 붙인다
func dress(kind: String, id: String) -> void:
	if owns_item(kind, id):
		garage[car][kind] = id
		_commit()


## 처음부터 다시: 모든 기록을 지운다(부모님 설정에서만 부른다)
func reset() -> void:
	SaveStore.write("")
	current_village = World.FIRST_VILLAGE
	load_game()


func finish_intro() -> void:
	intro_done = true
	_commit()


func is_cleared(village: String, mission: String) -> bool:
	return "%s/%s" % [village, mission] in cleared


## 다음에 할 미션. 모두 깼으면 빈 사전
func next_mission(village: String) -> Dictionary:
	for m: Dictionary in Missions.of(village):
		if not is_cleared(village, m.id):
			return m
	return {}


## 미션을 깼다. 보상을 주고, 마을의 미션을 모두 깼으면 다음 마을을 연다. 한 번에 저장한다.
func clear_mission(village: String, mission: String) -> Dictionary:
	var first := not is_cleared(village, mission)
	var reward := {"coins": Missions.FIRST_COINS if first else Missions.AGAIN_COINS,
		"stickers": Missions.FIRST_STICKERS if first else 0, "trophy": "", "race_sticker": "", "opened": ""}
	coins += reward.coins
	stickers += reward.stickers
	if first:
		cleared.append("%s/%s" % [village, mission])
	var trophy: String = Missions.find(village, mission).get("trophy", "")
	if trophy != "" and trophy not in trophies:
		reward.trophy = trophy
		trophies.append(trophy)
	if village == "racing":
		reward.race_sticker = _next_race_sticker()
		race_stickers[reward.race_sticker] = race_stickers.get(reward.race_sticker, 0) + 1
	refresh_streets(village)
	var next := World.index_of(village) + 1
	if next_mission(village).is_empty() and next < World.VILLAGES.size():
		reward.opened = _open(World.VILLAGES[next].id)
	_commit()
	return reward


## 두 가지 레이싱 가운데 하나를 골랐다. 다음에 오면 그 카드가 먼저 보인다
func choose_race(id: String) -> void:
	if id != race and Missions.RACES.any(func(r: Dictionary) -> bool: return r.id == id):
		race = id
		_commit()


## 무지개 레이싱을 달린 시간(초)을 적는다. 시간 안에 들어왔고 랭킹에 들면 등수(1부터), 아니면 0
func add_run_time(seconds: float) -> int:
	if seconds > Rush.LIMIT:
		return 0
	var one := {"time": snappedf(seconds, 0.1), "look": look().duplicate()}
	run_times.append(one)
	run_times.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	run_times = run_times.slice(0, Rush.TOP)
	_commit()
	var rows := Rush.ranking(run_times)
	for i in rows.size():
		if rows[i].who == "me" and rows[i].time == one.time:
			return i + 1
	return 0


## 이번에 받을 레이싱 스티커: 없는 것부터 차례로, 다 모았으면 가장 적게 받은 것
func _next_race_sticker() -> String:
	var best: String = Races.STICKERS[0].id
	for s in Races.STICKERS:
		if race_stickers.get(s.id, 0) < race_stickers.get(best, 0):
			best = s.id
	return best


func celebrated() -> void:
	to_celebrate = ""
	_commit()


## 마을 하나를 다 했는지: 미션 마을은 미션 전부, 튜닝마을은 자동차 사기, 자동차극장은 간식 먹기
func is_village_done(id: String) -> bool:
	match id:
		"tuning":
			return garage.size() > 1
		"cinema":
			return not snacks.is_empty()
	return next_mission(id).is_empty()


## 마을 5개를 모두 했는데 아직 축하하지 않았는지
func finale_waiting() -> bool:
	return not finale_seen and World.VILLAGES.all(func(v: Dictionary) -> bool: return is_village_done(v.id))


func see_finale() -> void:
	finale_seen = true
	_commit()


# ---------------------------------------------------------------- 산책길과 마당, 업적 카드

func chore_done(village: String, i: int) -> bool:
	return "%s/%d" % [village, i] in chores_done


## 작은 일 하나를 다 했다. 받은 코인 수를 돌려준다(이미 했으면 0)
func finish_chore(village: String, i: int) -> int:
	if chore_done(village, i):
		return 0
	var coins_won: int = Streets.CHORES[village][i].coins
	chores_done.append("%s/%d" % [village, i])
	coins += coins_won
	_commit()
	return coins_won


## 줍기·물 주기·인사 하나
func count_up(kind: String) -> void:
	tally[kind] += 1
	_commit()


## 미션을 하면 그 마을과, 짝이 되는 마을의 산책길에 새 일이 생긴다. 저장은 부른 쪽이 한다.
func refresh_streets(village: String) -> void:
	chores_done.assign(chores_done.filter(func(id: String) -> bool: return id.get_slice("/", 0) not in Streets.REFRESH[village]))


## 산책길에 할 일이 남았는지
func street_waiting(village: String) -> bool:
	return village not in stories or range(Streets.CHORES[village].size()).any(func(i: int) -> bool: return not chore_done(village, i))


## 사건을 도와주었다. 처음이면 별 스티커를 받는다
func finish_story(village: String) -> int:
	if village in stories:
		return 0
	stories.append(village)
	stickers += Streets.STORY_STICKERS
	_commit()
	return Streets.STORY_STICKERS


## 마당 장식을 사서 spot 자리에 놓는다. 그 자리에 있던 것은 상자로 돌아간다
func buy_decor(id: String, spot: int) -> bool:
	var want := Yards.find(id)
	if want.is_empty() or id in decor or coins < want.price:
		return false
	coins -= want.price
	decor.append(id)
	yard[spot] = id
	_commit()
	return true


## 가진 장식을 옮긴다. 그 자리에 다른 것이 있으면 서로 바꾼다
func place_decor(id: String, spot: int) -> void:
	if id not in decor or spot < 0 or spot >= Yards.SPOTS.size():
		return
	var old: Variant = yard.find_key(id)
	var there: String = yard.get(spot, "")
	yard[spot] = id
	if old != null and old != spot:
		if there != "":
			yard[old] = there
		else:
			yard.erase(old)
	_commit()


func card_progress(card: Dictionary) -> int:
	var n := 0
	match card.count:
		"cars":
			n = garage.size()
		"items":
			n = items.size()
		"snacks":
			n = snacks.size()
		"stories":
			n = stories.size()
		"decor":
			n = decor.size()
		"villages":
			n = World.VILLAGES.filter(func(v: Dictionary) -> bool: return is_village_done(v.id)).size()
		"pick", "water", "greet":
			n = tally[card.count]
		_:
			n = Missions.of(card.count).filter(func(m: Dictionary) -> bool: return is_cleared(card.count, m.id)).size()
	return mini(n, card.goal)


## 새로 채운 카드를 받는다. 받은 것의 id들을 돌려준다
func _earn_cards() -> Array[String]:
	var fresh: Array[String] = []
	for c in Cards.CARDS:
		if c.id not in cards and card_progress(c) >= c.goal:
			fresh.append(c.id)
	cards.append_array(fresh)
	cards_new.append_array(fresh)
	return fresh


func see_cards() -> void:
	if not cards_new.is_empty():
		cards_new.clear()
		_commit()


## 지금 놀 수 있는 가장 먼 마을(잠긴 마을 안내에 쓴다)
func last_unlocked() -> String:
	var last := World.FIRST_VILLAGE
	for v in World.VILLAGES:
		if is_unlocked(v.id):
			last = v.id
	return last


## 저장이 없거나 깨졌으면 그 항목만 처음 값으로 둔다.
func load_game() -> void:
	var json := JSON.new()
	var data := {}
	if json.parse(SaveStore.read()) == OK and json.data is Dictionary:
		data = json.data
	coins = _count(data.get("coins"))
	stickers = _count(data.get("stickers"))
	unlocked = [World.FIRST_VILLAGE]
	var saved: Variant = data.get("unlocked")
	if saved is Array:
		for v in World.VILLAGES:
			if v.id in saved and not is_unlocked(v.id):
				unlocked.append(v.id)
	_load_cars(data)
	snacks = {}
	var eaten: Variant = data.get("snacks")
	if eaten is Dictionary:
		for entry in Snacks.SNACKS:
			if _count(eaten.get(entry.id)) > 0:
				snacks[entry.id] = _count(eaten[entry.id])
	intro_done = data.get("intro_done") is bool and data.intro_done
	finale_seen = data.get("finale_seen") is bool and data.finale_seen
	cleared = []
	var done: Variant = data.get("cleared")
	if done is Array:
		for village: String in Missions.MISSIONS:
			for m: Dictionary in Missions.of(village):
				if "%s/%s" % [village, m.id] in done:
					cleared.append("%s/%s" % [village, m.id])
	trophies = []
	var cups: Variant = data.get("trophies")
	if cups is Array:
		for t in Missions.trophies():
			if t.id in cups:
				trophies.append(t.id)
	race = data.race if data.get("race") in Missions.RACES.map(func(r: Dictionary) -> String: return r.id) else Missions.RACES[0].id
	race_stickers = {}
	var won: Variant = data.get("race_stickers")
	if won is Dictionary:
		for s in Races.STICKERS:
			if _count(won.get(s.id)) > 0:
				race_stickers[s.id] = _count(won[s.id])
	_load_times(data.get("run_times"))
	_load_street(data)
	var fresh: Variant = data.get("to_celebrate")
	to_celebrate = fresh if fresh is String and is_unlocked(fresh) else ""
	_earn_cards()                        # 카드가 없던 때의 저장: 이미 한 만큼은 조용히 받아 둔다
	changed.emit()


func _load_times(saved: Variant) -> void:
	run_times = []
	if not saved is Array:
		return
	for one: Variant in saved:
		if not one is Dictionary or not one.get("time") is float or one.time <= 0.0 or one.time > Rush.LIMIT:
			continue
		var seen := Cars.PLAIN.merged({"car": Cars.FIRST_CAR})
		var saved_look: Variant = one.get("look")
		if saved_look is Dictionary:
			if saved_look.get("car") is String and not Cars.find(saved_look.car).is_empty():
				seen.car = saved_look.car
			for kind: String in Cars.PLAIN:
				if saved_look.get(kind) is String and not Cars.item(kind, saved_look[kind]).is_empty():
					seen[kind] = saved_look[kind]
		run_times.append({"time": one.time, "look": seen})
	run_times.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)
	run_times = run_times.slice(0, Rush.TOP)


func _load_street(data: Dictionary) -> void:
	tally = {"pick": 0, "water": 0, "greet": 0}
	var counted: Variant = data.get("tally")
	if counted is Dictionary:
		for kind: String in tally:
			tally[kind] = _count(counted.get(kind))
	chores_done = []
	stories = []
	for village: String in Streets.CHORES:
		if data.get("stories") is Array and village in data.stories:
			stories.append(village)
		for i: int in Streets.CHORES[village].size():
			if data.get("chores_done") is Array and "%s/%d" % [village, i] in data.chores_done:
				chores_done.append("%s/%d" % [village, i])
	decor = []
	yard = {}
	for d in Yards.DECOR:
		if data.get("decor") is Array and d.id in data.decor:
			decor.append(d.id)
	var placed: Variant = data.get("yard")
	if placed is Dictionary:
		for spot in Yards.SPOTS.size():
			var id: Variant = placed.get(str(spot))
			if id is String and id in decor and not yard.values().has(id):
				yard[spot] = id
	cards = []
	cards_new = []
	for c in Cards.CARDS:
		if data.get("cards") is Array and c.id in data.cards:
			cards.append(c.id)
			if data.get("cards_new") is Array and c.id in data.cards_new:
				cards_new.append(c.id)


func _load_cars(data: Dictionary) -> void:
	items = []
	var bought: Variant = data.get("items")
	if bought is Array:
		for kind: String in Cars.ITEMS:
			for entry: Dictionary in Cars.ITEMS[kind]:
				if entry.price > 0 and "%s/%s" % [kind, entry.id] in bought:
					items.append("%s/%s" % [kind, entry.id])
	garage = {Cars.FIRST_CAR: Cars.PLAIN.duplicate()}
	car = Cars.FIRST_CAR
	# 단계 2까지의 저장에는 자동차 색 하나만 있다
	var color: Variant = data.get("car_color")
	if color is String and owns_item("color", color):
		garage[car].color = color
	var saved: Variant = data.get("garage")
	if saved is Dictionary:
		for entry in Cars.CARS:
			if not saved.get(entry.id) is Dictionary:
				continue
			garage[entry.id] = Cars.PLAIN.merged({"color": entry.color}, true)
			for kind: String in Cars.ITEMS:
				var worn: Variant = saved[entry.id].get(kind)
				if worn is String and owns_item(kind, worn):
					garage[entry.id][kind] = worn
	var riding: Variant = data.get("car")
	if riding is String and owns_car(riding):
		car = riding


func _commit() -> void:
	var fresh := _earn_cards()
	SaveStore.write(JSON.stringify({
		"version": 1, "coins": coins, "stickers": stickers, "unlocked": unlocked, "car_color": car_color,
		"intro_done": intro_done, "cleared": cleared, "trophies": trophies, "race": race, "race_stickers": race_stickers, "run_times": run_times, "garage": garage, "car": car, "items": items, "snacks": snacks, "finale_seen": finale_seen,
		"tally": tally, "chores_done": chores_done, "stories": stories, "decor": decor, "yard": yard, "cards": cards, "cards_new": cards_new,
		"to_celebrate": to_celebrate}))
	changed.emit()
	for id in fresh:
		card_earned.emit(id)


static func _count(value: Variant) -> int:
	return maxi(0, int(value)) if value is float or value is int else 0
