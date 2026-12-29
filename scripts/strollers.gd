extends Node2D
## 거리를 돌아다니는 친구 자동차들. 길(data/street_data.gd의 ROUTES)을 따라 천천히 달리다 쉬고, 누르면 돌아보며 인사한다.
## 자동차는 무대(iso_stage.gd)에 서서 건물·나무와 앞뒤 순서대로 그려진다. 앞이 막히면 기다렸다가 돌아간다.

signal greeted(who: String)

const Streets := preload("res://data/street_data.gd")
const Iso := preload("res://scripts/iso.gd")
const World := preload("res://data/world_data.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const HEART := preload("res://assets/sprites/heart.svg")
const SEEN := Rect2(330, 250, 1260, 620)  # 이 안에 있으면 다 보인다
const ROOM := 300.0                      # 앞차와 두는 거리(땅 위의 px)
const PATIENCE := 1.4                    # 이만큼 막혀 있으면 돌아간다(초)

var cars := {}                           # 누구 → NpcCar
var bubble := PictureBubble.new()

var _stage: Node2D
var _routes: Array[Curve2D] = []
var _plans := {}                         # 누구 → {"route", "at", "way", "rest", "stuck"}
var _turn := {}
var _talking: NpcCar


func _init(friends: Array, stage: Node2D, where: String, how_big: float) -> void:
	_stage = stage
	for corners: Array in Streets.ROUTES[where]:
		var line := Curve2D.new()
		var last := corners.size() - 1
		for i in corners.size():         # 모퉁이는 둥글게 돈다
			var at := Iso.to_screen(Vector2(corners[i][0], corners[i][1]), where)
			if i in [0, last]:
				line.add_point(at)
				continue
			var from := Iso.to_screen(Vector2(corners[i - 1][0], corners[i - 1][1]), where)
			var to := Iso.to_screen(Vector2(corners[i + 1][0], corners[i + 1][1]), where)
			var a := at.move_toward(from, 90.0)
			var b := at.move_toward(to, 90.0)
			line.add_point(a, Vector2.ZERO, (at - a) * 0.6)
			line.add_point(b, (at - b) * 0.6, Vector2.ZERO)
		_routes.append(line)
	for i in friends.size():
		var who: String = friends[i]
		var npc := NpcCar.new("friend_" + who, Vector2.ZERO, how_big)
		npc.chatty = false
		npc.tapped.connect(hello.bind(who))
		cars[who] = npc
		var route: Curve2D = _routes[i % _routes.size() if where == "lane" else 0]
		_plans[who] = {"route": route, "at": route.get_baked_length() * (0.4 if i % 2 == 0 else 0.62), "way": 1.0, "rest": i * 0.7, "stuck": 0.0}
		npc.position = route.sample_baked(_plans[who].at)
		npc.heading = _ahead(who)
		stage.add_child(npc)


func _ready() -> void:
	bubble.z_index = 10


func _process(delta: float) -> void:
	for who: String in cars:
		var npc: NpcCar = cars[who]
		var plan: Dictionary = _plans[who]
		plan.rest -= delta
		if npc == _talking or plan.rest > 0.0 or Idle.asleep:
			npc.stroll(Vector2.ZERO)
			continue
		if _blocked(who):
			npc.stroll(Vector2.ZERO)
			plan.stuck += delta
			if plan.stuck > PATIENCE:
				plan.way = -plan.way
				plan.stuck = 0.0
			continue
		plan.stuck = 0.0
		plan.at += plan.way * Streets.ROAM_SPEED * delta
		npc.stroll(plan.route.sample_baked(plan.at) - npc.position)
		if plan.at <= 0.0 or plan.at >= plan.route.get_baked_length():      # 화면 밖까지 갔다: 다른 길로 다시 들어온다
			plan.route = _routes.pick_random()
			plan.way = 1.0
			plan.at = 1.0
			plan.rest = 0.6
			npc.position = plan.route.sample_baked(1.0)
		elif randf() < delta * 0.08 and SEEN.has_point(npc.position):      # 가끔 얼굴을 보이며 쉬어 간다
			plan.rest = randf_range(1.2, 2.8)
			npc.face_us()
	if _talking:
		bubble.position = _above(_talking)


func _ahead(who: String) -> Vector2:
	var plan: Dictionary = _plans[who]
	return plan.route.sample_baked(plan.at + plan.way * 30.0) - plan.route.sample_baked(plan.at)


## 가는 쪽 바로 앞에 다른 자동차가 있다
func _blocked(who: String) -> bool:
	var npc: NpcCar = cars[who]
	var way := (_ahead(who) / Vector2(1.0, Iso.DEPTH)).normalized()
	for other: Node in _stage.get_children():
		if other == npc or not other.has_method("cheer"):
			continue
		var off: Vector2 = ((other as Node2D).position - npc.position) / Vector2(1.0, Iso.DEPTH)
		if off.length() < ROOM and off.normalized().dot(way) > 0.75:
			return true
	return false


## 친구가 멈춰서 돌아보며 인사한다. 안내자가 다시 말할 문장은 바꾸지 않는다.
func hello(who: String) -> void:
	var words: Array = Streets.HELLOS[who]
	var turn: int = _turn.get(who, 0)
	_turn[who] = turn + 1
	_talking = cars[who]
	_talking.face_us()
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


## 이야기하는 동안 그 친구가 서 있는다. 화면 밖에 있었으면 길에서 가장 가까운 보이는 곳으로 온다
func wait_for(who: String, seconds: float) -> void:
	var plan: Dictionary = _plans[who]
	var npc: NpcCar = cars[who]
	plan.rest = seconds
	if not SEEN.has_point(npc.position):
		var length: float = plan.route.get_baked_length()
		var best := INF
		for k in 60:
			var at := length * k / 59.0
			if SEEN.has_point(plan.route.sample_baked(at)) and absf(at - plan.at) < absf(best - plan.at):
				best = at
		if best != INF:
			plan.at = best
			npc.position = plan.route.sample_baked(best)
	npc.face_us()


static func _above(npc: Node2D) -> Vector2:
	return Vector2(clampf(npc.position.x, 60.0, World.SIZE.x - 60.0), npc.position.y - 330.0 * npc.scale.y)
