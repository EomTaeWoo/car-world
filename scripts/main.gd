extends Node
## 실행 씬. 월드맵과 마을 화면을 갈아 끼우고, 화면비가 달라도 1920x1080 내용을 가운데 둔다.

const World := preload("res://data/world_data.gd")
const MAP := preload("res://scenes/world_map.tscn")
const VILLAGE := preload("res://scenes/village.tscn")
const FADE := 0.25

var screen: Node2D                       # 지금 화면(world_map 또는 village)
var switching := false

@onready var hud: Control = $HUD/Bar
@onready var veil: ColorRect = $Cover/Veil


func _ready() -> void:
	hud.back_pressed.connect(go_map)
	get_viewport().size_changed.connect(_fit)
	_show(_make_map())


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.physical_keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
		go_map()


## 안드로이드의 뒤로 가기 단추도 월드맵으로
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_map()


func in_village() -> bool:
	return screen.scene_file_path == VILLAGE.resource_path


func go_map() -> void:
	if in_village():
		_switch(_make_map)


func go_village(id: String) -> void:
	_switch(_make_village.bind(id))


func _make_map() -> Node2D:
	var map := MAP.instantiate()
	map.arrived.connect(go_village)
	return map


func _make_village(id: String) -> Node2D:
	var v := VILLAGE.instantiate()
	v.village = World.village(id)
	v.coin_taken.connect(_fly_coin)
	return v


func _switch(make: Callable) -> void:
	if switching:
		return
	switching = true
	veil.mouse_filter = Control.MOUSE_FILTER_STOP      # 바뀌는 동안 눌러도 아무 일 없게
	await create_tween().tween_property(veil, "color:a", 1.0, FADE).finished
	screen.queue_free()
	_show(make.call())
	await create_tween().tween_property(veil, "color:a", 0.0, FADE).finished
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	switching = false


func _show(next: Node2D) -> void:
	screen = next
	add_child(next)
	_fit()
	hud.set_back_visible(in_village())


func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	var margin := (view - World.SIZE) / 2.0
	screen.position = margin
	hud.position = Vector2(0, margin.y)
	hud.size = Vector2(view.x, World.SIZE.y)


## 코인이 HUD로 날아가는 연출
func _fly_coin(from: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = preload("res://assets/sprites/coin.svg")
	s.scale = Vector2(0.8, 0.8)
	s.position = from
	$HUD.add_child(s)
	var tween := create_tween().set_parallel()
	tween.tween_property(s, "position", hud.coin_target(), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(s, "scale", Vector2(0.42, 0.42), 0.6)
	tween.chain().tween_callback(s.queue_free)
