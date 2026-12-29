extends Node2D
## 월드맵: 바다 위 섬에 길로 이어진 마을 5개. 열린 마을을 누르면 자동차가 길을 따라가고, 다 오면 `arrived`를 보낸다.

signal arrived(id: String)

const World := preload("res://data/world_data.gd")
const VillageIcon := preload("res://scripts/village_icon.gd")
const HintBubble := preload("res://scripts/hint_bubble.gd")
const Car := preload("res://scripts/car.gd")

var travelling := false
var car := Car.new()
var bubble := HintBubble.new()
var icons := {}                          # 마을 id → VillageIcon

var _route: Curve2D


func _ready() -> void:
	var island := Sprite2D.new()
	island.texture = preload("res://assets/sprites/map.webp")
	island.position = World.SIZE / 2.0
	add_child(island)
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
	add_child(bubble)
	icons[GameState.current_village].grab_focus()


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
		# 윗줄 마을은 말풍선이 화면 위로 나가지 않게 조금 내린다
		var plot := World.plot(id)
		bubble.popup(Vector2(plot.x, maxf(plot.y - 90.0, 240.0)), World.village(GameState.last_unlocked()))
		return
	bubble.dismiss()
	Sound.play("tap")
	travelling = true
	if id != GameState.current_village:
		_route = World.route(GameState.current_village, id)
		var length := _route.get_baked_length()
		var time := maxf(World.CAR_MIN_TIME, length / World.CAR_SPEED)
		car.speed = length / time
		var tween := create_tween()
		tween.tween_method(_place, 0.0, length, time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await tween.finished
		car.speed = 0.0
	GameState.current_village = id
	car.heading = Vector2.DOWN           # 도착하면 이쪽을 보고 웃는다
	car.cheer()
	await get_tree().create_timer(0.6).timeout
	arrived.emit(id)


func _place(offset: float) -> void:
	car.position = _route.sample_baked(offset)
	var ahead := minf(offset + 24.0, _route.get_baked_length())
	var direction := _route.sample_baked(ahead) - _route.sample_baked(ahead - 24.0)
	if direction.length() > 1.0:
		car.heading = direction
