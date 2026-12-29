extends "res://tests/flow_helper.gd"
## 단계 7: 코인 밸런스 시뮬레이션. 화면 없이 게임의 규칙(GameState)과 data/의 수치를 그대로 써서,
## 사는 습관이 다른 아이들이 마을 5개를 한 바퀴 돌고 모든 것을 모을 때까지 논다.

const Cars := preload("res://data/car_data.gd")
const Snacks := preload("res://data/snack_data.gd")
const Streets := preload("res://data/street_data.gd")
const Yards := preload("res://data/yard_data.gd")
const TIMES := 200                       # 아무거나 사는 아이는 이만큼 되풀이해 본다
const KIDS := {
	"cheap": "싼 자동차부터",
	"best": "가장 비싼 자동차부터",
	"dress": "꾸미기부터 모두",
	"random": "아무거나",
}

var _chores := false                     # 미션을 할 때마다 산책길의 일도 하는지
var _repeats := 0                        # 이미 깬 미션을 다시 한 횟수
var _turn := 0


func _ready() -> void:
	prefix = "st7"
	SaveStore.key = "test-stage7"
	seed(7)
	var total := _total(goods())
	print("수치: 처음 %d코인, 반복 %d코인, 모두 %d개 %d코인(자동차 %d, 꾸미기 %d, 간식 %d, 마당 %d)" % [Data.FIRST_COINS, Data.AGAIN_COINS, goods().size(), total,
		_total(goods("car")), _total(goods("color") + goods("sticker") + goods("wheel")), _total(goods("snack")), _total(goods("decor"))])
	for chores: bool in [false, true]:
		_chores = chores
		print("— 산책길의 일을 %s" % ("하는 아이" if chores else "하지 않는 아이"))
		for kid: String in KIDS:
			play(kid)
	SaveStore.write("")
	print("결과: %s" % ("PASS" if failed == 0 else "FAIL %d" % failed))
	get_tree().quit(1 if failed else 0)


func play(kid: String) -> void:
	var laps: Array[Dictionary] = []
	for i in TIMES if kid == "random" else 1:
		laps.append(one(kid))
	var get_all := func(what: String) -> Array: return laps.map(func(r: Dictionary) -> int: return r[what])
	print("%s: 첫 바퀴 자동차 %s대, 간식 %s개, 꾸미기 %s개, 반복 미션 %s번 | 모두 모으기까지 반복 %s번, 가장 오래 기다린 물건 %s번" % [KIDS[kid],
		_range(get_all.call("cars")), _range(get_all.call("snacks")), _range(get_all.call("items")), _range(get_all.call("lap_repeats")),
		_range(get_all.call("repeats")), _range(get_all.call("longest"))])
	check(laps.all(func(r: Dictionary) -> bool: return r.finale), "%s: 한 바퀴를 돌면 마을 5개 축하를 본다" % KIDS[kid])
	check(laps.all(func(r: Dictionary) -> bool: return r.cars in ([1, 2, 3] if _chores else [1, 2]) and r.snacks >= 1), "%s: 첫 바퀴에 자동차 1~3대와 간식을 산다" % KIDS[kid])
	if kid in ["cheap", "best"]:
		check(laps[0].lap_repeats == 0, "%s: 되풀이하지 않고도 한 바퀴를 돈다" % KIDS[kid])
	check(laps.all(func(r: Dictionary) -> bool: return r.repeats >= (12 if _chores else 24) and r.repeats <= (45 if _chores else 80)), "%s: 모두 모으려면 미션 8종을 %s번씩 더 한다" % [KIDS[kid], "2~6" if _chores else "3~10"])
	check(laps.all(func(r: Dictionary) -> bool: return r.longest <= 12), "%s: 물건 하나를 사려고 12번 넘게 되풀이하지 않는다" % KIDS[kid])


## 아이 하나가 처음부터 모두 모을 때까지
func one(kid: String) -> Dictionary:
	SaveStore.write("")
	GameState.load_game()
	GameState.finish_intro()
	_repeats = 0
	_turn = 0
	missions("garage")
	missions("racing")
	shop(kid, 1)                         # 간식 하나 값은 남긴다
	while GameState.garage.size() == 1:  # 자동차를 사야 극장이 열린다
		again()
		buy(goods("car").filter(affordable), kid)
	while GameState.snacks.is_empty():
		if not buy(goods("snack").filter(affordable), kid):
			again()
	missions("study")
	shop(kid, 0)                         # 공부마을에서 모은 코인으로 한 번 더 쇼핑
	var result := {"finale": GameState.finale_waiting(), "cars": GameState.garage.size() - 1, "snacks": GameState.snacks.size(),
		"items": GameState.items.size(), "lap_repeats": _repeats, "longest": 0}
	var before := _repeats
	while not goods().is_empty():
		if buy(goods().filter(affordable), kid):
			result.longest = maxi(result.longest, _repeats - before)
			before = _repeats
		else:
			again()
	result.repeats = _repeats
	return result


func missions(village: String) -> void:
	for m: Dictionary in Data.of(village):
		GameState.clear_mission(village, m.id)
		stroll(village)


func again() -> void:
	var what := GameState.cleared[_turn % GameState.cleared.size()].split("/")
	GameState.clear_mission.callv(what)
	stroll(what[0])
	_turn += 1
	_repeats += 1


## 새로 생긴 작은 일을 모두 한다(열린 마을에서)
func stroll(village: String) -> void:
	if not _chores:
		return
	for where: String in Streets.REFRESH[village]:
		if GameState.is_unlocked(where):
			for i: int in Streets.CHORES[where].size():
				GameState.finish_chore(where, i)


## 튜닝마을에서 살 수 있는 만큼 산다
func shop(kid: String, keep: int) -> void:
	while buy(goods().filter(func(g: Dictionary) -> bool: return g.kind != "snack" and g.price <= GameState.coins - keep), kid):
		if kid == "random" and randf() < 0.3:
			return


## 아직 없는 물건들. 간식은 도감에 없는 것
func goods(only := "") -> Array[Dictionary]:
	var left: Array[Dictionary] = []
	for c in Cars.CARS:
		if not GameState.owns_car(c.id):
			left.append({"kind": "car", "id": c.id, "price": c.price})
	for kind: String in Cars.ITEMS:
		for item: Dictionary in Cars.ITEMS[kind]:
			if not GameState.owns_item(kind, item.id):
				left.append({"kind": kind, "id": item.id, "price": item.price})
	for s in Snacks.SNACKS:
		if not GameState.snacks.has(s.id):
			left.append({"kind": "snack", "id": s.id, "price": s.price})
	for d in Yards.DECOR:
		if d.id not in GameState.decor:
			left.append({"kind": "decor", "id": d.id, "price": d.price})
	return left.filter(func(g: Dictionary) -> bool: return only in ["", g.kind])


func affordable(g: Dictionary) -> bool:
	return g.price <= GameState.coins


func buy(can: Array, kid: String) -> bool:
	if can.is_empty():
		return false
	can.shuffle()
	if kid != "random":
		can.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _wish(a, kid) > _wish(b, kid))
	var g: Dictionary = can[0]
	match g.kind:
		"car":
			return GameState.buy_car(g.id).ok
		"decor":
			return GameState.buy_decor(g.id, 0)
		"snack":
			return GameState.eat_snack(g.id).ok
	return GameState.buy_item(g.kind, g.id)


## 이 아이가 얼마나 갖고 싶은지. 원하는 종류가 먼저다.
static func _wish(g: Dictionary, kid: String) -> float:
	match kid:
		"cheap":
			return (100.0 if g.kind == "car" else 0.0) - g.price
		"best":
			return (100.0 if g.kind == "car" else 0.0) + g.price
	return (0.0 if g.kind in ["car", "snack", "decor"] else 100.0) - g.price


static func _total(list: Array) -> int:
	return list.reduce(func(sum: int, g: Dictionary) -> int: return sum + g.price, 0)


static func _range(all: Array) -> String:
	if all.min() == all.max():
		return str(all[0])
	return "%d~%d(평균 %.1f)" % [all.min(), all.max(), all.reduce(func(a: float, b: int) -> float: return a + b, 0.0) / all.size()]
