extends Node2D
## 거리를 돌아다니는 친구 자동차들. 천천히 달리다 쉬고, 누르면 다가와 인사한다(말풍선과 목소리).

signal greeted(who: String)

const Streets := preload("res://data/street_data.gd")
const World := preload("res://data/world_data.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const HEART := preload("res://assets/sprites/heart.svg")
const EDGE := 330.0                      # 화면 밖으로 이만큼 나갔다 돌아온다

var cars := {}                           # 누구 → NpcCar
var bubble := PictureBubble.new()

var _plans := {}                         # 누구 → {"way", "rest"}
var _turn := {}
var _talking: NpcCar


func _init(friends: Array, ground: float, how_big: float) -> void:
	for i in friends.size():
		var who: String = friends[i]
		var npc := NpcCar.new("friend_" + who, Vector2(480.0 + i * 1000.0 / maxi(1, friends.size() - 1), ground + i % 2 * 12.0), how_big)
		npc.chatty = false
		npc.tapped.connect(hello.bind(who))
		cars[who] = npc
		_plans[who] = {"way": 1.0 if i % 2 == 0 else -1.0, "rest": i * 0.7}
		add_child(npc)


func _process(delta: float) -> void:
	for who: String in cars:
		var npc: NpcCar = cars[who]
		var plan: Dictionary = _plans[who]
		plan.rest -= delta
		if npc == _talking or plan.rest > 0.0 or Idle.asleep:
			npc.stroll(0.0)
			continue
		npc.stroll(plan.way * Streets.ROAM_SPEED * delta)
		if (npc.position.x < -EDGE and plan.way < 0.0) or (npc.position.x > World.SIZE.x + EDGE and plan.way > 0.0):
			plan.way = -plan.way
			plan.rest = 0.6
		elif randf() < delta * 0.08 and npc.position.x > 300.0 and npc.position.x < 1600.0:      # 가끔 쉬어 간다
			plan.rest = randf_range(1.2, 2.8)
	if _talking:
		bubble.position = _above(_talking)


## 친구가 멈춰서 인사한다. 안내자가 다시 말할 문장은 바꾸지 않는다.
func hello(who: String) -> void:
	var words: Array = Streets.HELLOS[who]
	var turn: int = _turn.get(who, 0)
	_turn[who] = turn + 1
	_talking = cars[who]
	_talking.cheer()
	var before := Sound.spoken
	bubble.popup(_above(_talking), [HEART], words[turn % words.size()], 1.9)
	Sound.spoken = before
	greeted.emit(who)
	var mine := _talking
	var rest := create_tween()
	rest.tween_interval(2.3)
	rest.tween_callback(func() -> void:
		if _talking == mine:
			_talking = null)


## 이야기하는 동안 그 친구가 서 있는다. 화면 밖에 있었으면 안으로 들어온다
func wait_for(who: String, seconds: float) -> void:
	_plans[who].rest = seconds
	var npc: NpcCar = cars[who]
	npc.position.x = clampf(npc.position.x, 360.0, 1450.0)


static func _above(npc: Node2D) -> Vector2:
	return Vector2(clampf(npc.position.x, 60.0, World.SIZE.x - 60.0), npc.position.y - 330.0 * npc.scale.y)
