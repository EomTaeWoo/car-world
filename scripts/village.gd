extends Node2D
## 마을 화면: 거리 풍경, 내 자동차, 안내자. 미션이 있는 마을은 큰 그림 카드로 고른다.
## 아직 미션이 없는 마을은 안내자가 "곧 열려요" 하고 알려 준다.

signal mission_chosen(id: String)

const World := preload("res://data/world_data.gd")
const Missions := preload("res://data/mission_data.gd")
const Cars := preload("res://data/car_data.gd")
const Snacks := preload("res://data/snack_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const TrophyShelf := preload("res://scripts/trophy_shelf.gd")
const STAR := preload("res://assets/sprites/star.svg")
const GROUND := 965.0                     # 자동차 바퀴가 닿는 길의 높이
const CARD := Vector2(300, 350)
const CARD_GAP := 34.0
const CARD_TOP := 620.0

var village: Dictionary = World.VILLAGES[0]
var car := Car.new(true)
var guide := NpcCar.new("guide", Vector2(1670, GROUND), 0.95)
var bubble := PictureBubble.new()
var shelf_button: PictureButton           # 트로피를 주는 마을에만 있다
var shelf: TrophyShelf
var cards := {}                          # 미션 id → PictureButton


func _ready() -> void:
	var street := Sprite2D.new()
	street.texture = load("res://assets/sprites/street_%s.webp" % village.id)
	street.position = World.SIZE / 2.0
	add_child(street)
	car.position = Vector2(-620, GROUND)
	car.scale = Vector2(0.9, 0.9)
	add_child(car)
	_add_touch(car, Rect2(-210, -320, 420, 340), car.cheer)
	add_child(guide)
	var missions := Missions.of(village.id)
	var next: Dictionary = GameState.next_mission(village.id)
	if village.id == "tuning":           # 미션 대신 가게 세 곳
		missions = Cars.PLACES
		next = Cars.PLACES[0 if GameState.garage.size() == 1 else 1]
	elif village.id == "cinema":
		missions = Snacks.PLACES
		next = Snacks.PLACES[0 if GameState.snacks.is_empty() else 2]
	var left := (World.SIZE.x - missions.size() * CARD.x - (missions.size() - 1) * CARD_GAP) / 2.0
	for i in missions.size():
		var m: Dictionary = missions[i]
		var card := PictureButton.new(_picture(m.picture), Vector2(left + i * (CARD.x + CARD_GAP), CARD_TOP), CARD)
		card.caption = m.name
		card.badge = STAR if GameState.is_cleared(village.id, m.id) else null
		card.pulse = not next.is_empty() and next.id == m.id
		card.pressed.connect(func() -> void: mission_chosen.emit(m.id))
		add_child(card)
		cards[m.id] = card
	if not missions.is_empty():
		cards[next.id if not next.is_empty() else missions[0].id].grab_focus()
	add_child(bubble)
	if missions.any(func(m: Dictionary) -> bool: return m.has("trophy")):
		shelf_button = PictureButton.new(preload("res://assets/sprites/trophy_run.webp"), Vector2(1700, 180), Vector2(170, 170))
		shelf_button.margin = 18.0
		shelf_button.pressed.connect(_open_shelf)
		add_child(shelf_button)
	var arrive := car.drive_to(255.0 if not missions.is_empty() else 700.0, 1.2)
	arrive.tween_callback(func() -> void:
		Sound.play("arrive")
		_guide(next))


func _open_shelf() -> void:
	if not is_instance_valid(shelf):
		shelf = TrophyShelf.new()
		add_child(shelf)


## 안내자가 다음에 할 일 하나를 그림으로 알려 준다
func _guide(next: Dictionary) -> void:
	var here := World.index_of(village.id)
	var picture := ""
	var words := ""
	if not next.is_empty():
		picture = next.picture
		words = next.guide
	elif Missions.of(village.id).is_empty():
		picture = "village_%s" % village.id
		words = "곧 놀 수 있어요!"
	else:
		picture = "village_%s" % World.VILLAGES[mini(here + 1, World.VILLAGES.size() - 1)].id
		words = "참 잘했어요!"
	bubble.popup(Vector2(1640, 640), [_picture(picture)], words)


static func _picture(file: String) -> Texture2D:
	return load("res://assets/sprites/%s" % (file if "." in file else file + ".webp"))


## 그림 위에 보이지 않는 누름 영역을 붙인다
static func _add_touch(parent: Node, rect: Rect2, action: Callable) -> void:
	var touch := Button.new()
	touch.flat = true
	touch.focus_mode = Control.FOCUS_NONE
	touch.position = rect.position
	touch.size = rect.size
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	touch.pressed.connect(action)
	parent.add_child(touch)
