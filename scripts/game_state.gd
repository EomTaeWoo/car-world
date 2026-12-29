extends Node
## 저장되는 상태(autoload `GameState`): 코인, 별 스티커, 열린 마을, 내 자동차 색.
## 값은 아래 함수로만 바꾼다. 바뀔 때마다 바로 저장하고 `changed`를 보낸다.

signal changed

const World := preload("res://data/world_data.gd")
const SaveStore := preload("res://scripts/save_store.gd")

var coins := 0
var stickers := 0
var unlocked: Array[String] = []
var car_color := World.DEFAULT_CAR_COLOR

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
	changed.emit()


func _commit() -> void:
	SaveStore.write(JSON.stringify({
		"version": 1, "coins": coins, "stickers": stickers, "unlocked": unlocked, "car_color": car_color}))
	changed.emit()


static func _count(value: Variant) -> int:
	return maxi(0, int(value)) if value is float or value is int else 0
