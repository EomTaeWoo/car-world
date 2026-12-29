extends Node
## 저장되는 상태(autoload `GameState`): 코인, 별 스티커, 열린 마을, 내 자동차 색, 시작 의식, 깬 미션, 트로피.
## 값은 아래 함수로만 바꾼다. 바뀔 때마다 바로 저장하고 `changed`를 보낸다.

signal changed

const World := preload("res://data/world_data.gd")
const Missions := preload("res://data/mission_data.gd")
const SaveStore := preload("res://scripts/save_store.gd")

var coins := 0
var stickers := 0
var unlocked: Array[String] = []
var car_color := World.DEFAULT_CAR_COLOR

var intro_done := false                  # 시작 의식을 마쳤는지
var cleared: Array[String] = []          # 깬 미션("garage/tire" 꼴)
var trophies: Array[String] = []         # 모은 트로피
var to_celebrate := ""                   # 새로 열렸는데 월드맵에서 아직 축하하지 않은 마을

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
	if World.CAR_COLORS.has(id):
		car_color = id
		_commit()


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
		"stickers": Missions.FIRST_STICKERS if first else 0, "trophy": "", "opened": ""}
	coins += reward.coins
	stickers += reward.stickers
	if first:
		cleared.append("%s/%s" % [village, mission])
	var trophy: String = Missions.find(village, mission).get("trophy", "")
	if trophy != "" and trophy not in trophies:
		reward.trophy = trophy
		trophies.append(trophy)
	var next := World.index_of(village) + 1
	if next_mission(village).is_empty() and next < World.VILLAGES.size() and not is_unlocked(World.VILLAGES[next].id):
		reward.opened = World.VILLAGES[next].id
		unlocked.append(reward.opened)
		to_celebrate = reward.opened
	_commit()
	return reward


func celebrated() -> void:
	to_celebrate = ""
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
	var color: Variant = data.get("car_color")
	car_color = color if color is String and World.CAR_COLORS.has(color) else World.DEFAULT_CAR_COLOR
	intro_done = data.get("intro_done") is bool and data.intro_done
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
	var fresh: Variant = data.get("to_celebrate")
	to_celebrate = fresh if fresh is String and is_unlocked(fresh) else ""
	changed.emit()


func _commit() -> void:
	SaveStore.write(JSON.stringify({
		"version": 1, "coins": coins, "stickers": stickers, "unlocked": unlocked, "car_color": car_color,
		"intro_done": intro_done, "cleared": cleared, "trophies": trophies,
		"to_celebrate": to_celebrate}))
	changed.emit()


static func _count(value: Variant) -> int:
	return maxi(0, int(value)) if value is float or value is int else 0
