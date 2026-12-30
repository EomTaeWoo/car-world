extends Node2D
## 월드맵: 바다 위 섬에 길로 이어진 마을 5개. 열린 마을을 누르면 자동차가 길을 따라가고, 다 오면 `arrived`를 보낸다.

signal arrived(id: String)

const World := preload("res://data/world_data.gd")
const VillageIcon := preload("res://scripts/village_icon.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const Burst := preload("res://scripts/burst.gd")
const LOCK := preload("res://assets/sprites/lock.svg")
const MapSky := preload("res://scripts/map_sky.gd")
const Scenery := preload("res://scripts/scenery.gd")
const Tracks := preload("res://scripts/tracks.gd")
const Car := preload("res://scripts/car.gd")

var travelling := false
var car := Car.new()
var bubble := PictureBubble.new()
var icons := {}                          # 마을 id → VillageIcon

var _route: Curve2D


func _ready() -> void:
	var island := Sprite2D.new()
	island.texture = preload("res://assets/sprites/map.webp")
	island.position = World.SIZE / 2.0
	add_child(island)
	Scenery.dress_once(island, 0.7)
	island.material = Scenery.solid()
	add_child(Tracks.new(self, "map", Scenery.season() == "winter", Car.MAP_UNIT))
	for v in World.VILLAGES:
		var icon := VillageIcon.new()
		add_child(icon)
		icon.setup(v)
		icon.pressed.connect(choose.bind(v.id))
		icons[v.id] = icon
	# 화살표 키로 마을을 순서대로 고른다
	for i in World.VILLAGES.size():
		var icon: Button = icons[World.VILLAGES[i].id]
		var before: Button = icons[World.VILLAGES[maxi(0, i - 1)].id]
		var after: Button = icons[World.VILLAGES[mini(World.VILLAGES.size() - 1, i + 1)].id]
		for side in [SIDE_LEFT, SIDE_TOP]:
			icon.set_focus_neighbor(side, icon.get_path_to(before))
		for side in [SIDE_RIGHT, SIDE_BOTTOM]:
			icon.set_focus_neighbor(side, icon.get_path_to(after))
	car.position = World.stop(GameState.current_village)
	add_child(car)
	add_child(MapSky.new())
	add_child(bubble)
	icons[GameState.current_village].grab_focus()
	if GameState.to_celebrate != "":
		_celebrate(GameState.to_celebrate)
	elif GameState.cleared.is_empty():
		_invite(World.FIRST_VILLAGE)


func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		for icon in icons.values():
			icon.key_focus = event is InputEventKey


func choose(id: String) -> void:
	if travelling:
		return
	if not GameState.is_unlocked(id):
		Sound.play("locked")
		icons[id].shake()
		var first := GameState.last_unlocked()
		bubble.accent = World.village(first).color
		bubble.popup(_above(id), [LOCK, _picture(first)], "%s 먼저 가요!" % World.village(first).name, 2.8, _aside(id))
		return
	bubble.dismiss()
	Sound.play("tap")
	travelling = true
	if id != GameState.current_village:
		Sound.car(car.kind(), "drive")
		_route = World.route(GameState.current_village, id)
		var length := _route.get_baked_length()
		var time := maxf(World.CAR_MIN_TIME, length / World.CAR_SPEED)
		car.speed = length / time
		var tween := create_tween()
		tween.tween_method(_place, 0.0, length, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tween.finished
		car.speed = 0.0
		Sound.car(car.kind(), "brake")
	GameState.current_village = id
	car.heading = Vector2.DOWN           # 도착하면 이쪽을 보고 웃는다
	car.cheer()
	await get_tree().create_timer(0.6).timeout
	arrived.emit(id)


## 처음 온 아이에게 갈 곳을 알려 준다
func _invite(id: String) -> void:
	await get_tree().create_timer(0.8).timeout
	if not travelling and not bubble.visible:
		bubble.popup(_above(id), [_picture(id)], "%s로 가요!" % World.village(id).name, 6.0, _aside(id))


## 새 마을이 열렸다: 자물쇠가 풀리고 폭죽이 터진다. 그동안에도 다른 마을은 누를 수 있다.
func _celebrate(id: String) -> void:
	GameState.celebrated()
	await icons[id].play_opening()
	Sound.play("success")
	Burst.fire(self, World.plot(id), 48)
	if not travelling:
		car.cheer()
		bubble.popup(_above(id), [_picture(id)], "%s이 열렸어요!" % World.village(id).name, 5.0, _aside(id))


## 말풍선 꼬리 자리. 윗줄 마을은 화면 위로 나가지 않게 조금 내린다.
func _above(id: String) -> Vector2:
	var plot := World.plot(id)
	return Vector2(plot.x + (90.0 if _aside(id) > 0.0 else 0.0), maxf(plot.y - 90.0, 385.0 if _aside(id) > 0.0 else 250.0))


## 왼쪽 위 마을은 말풍선이 코인 표시에 가리지 않게 오른쪽으로 민다
static func _aside(id: String) -> float:
	var plot := World.plot(id)
	return 260.0 if plot.x < 600.0 and plot.y < 500.0 else 0.0


static func _picture(id: String) -> Texture2D:
	return load("res://assets/sprites/village_%s.webp" % id)


func _place(offset: float) -> void:
	Sound.engine(car.kind(), 0.45)
	car.position = _route.sample_baked(offset)
	var ahead := minf(offset + 24.0, _route.get_baked_length())
	var direction := _route.sample_baked(ahead) - _route.sample_baked(ahead - 24.0)
	if direction.length() > 1.0:
		car.heading = direction
