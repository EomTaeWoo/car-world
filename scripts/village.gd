extends Node2D
## 마을 화면: 비스듬히 내려다본 마을 한 채와 그 둘레를 도는 길, 내 자동차, 안내자, 돌아다니는 친구들. 놀 곳은 큰 그림 카드로 고르고, 맨 오른쪽 초록 카드는 산책길이다.

signal mission_chosen(id: String)
signal street_chosen                     # 산책길로 간다

const World := preload("res://data/world_data.gd")
const Missions := preload("res://data/mission_data.gd")
const Cars := preload("res://data/car_data.gd")
const Snacks := preload("res://data/snack_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const TrophyShelf := preload("res://scripts/trophy_shelf.gd")
const RaceAlbum := preload("res://scripts/race_album.gd")
const RankBoard := preload("res://scripts/rank_board.gd")
const Streets := preload("res://data/street_data.gd")
const Strollers := preload("res://scripts/strollers.gd")
const Scenery := preload("res://scripts/scenery.gd")
const HEART := preload("res://assets/sprites/heart.svg")
const STAR := preload("res://assets/sprites/star.svg")
const Iso := preload("res://scripts/iso.gd")
const Stage := preload("res://scripts/iso_stage.gd")
const CAR_AT := Vector2(-0.5, 4.5)        # 내 자동차와 안내자가 서는 타일
const GUIDE_AT := Vector2(4.5, -0.5)
const CARD := Vector2(262, 262)           # 거리가 보이게 아래쪽에 낮게 놓는다
const CARD_GAP := 22.0
const CARD_TOP := 800.0

var village: Dictionary = World.VILLAGES[0]
var car := Car.new(true)
var stage := Stage.new()                  # 건물과 자동차가 앞뒤 순서대로 서는 무대
var guide := NpcCar.new("guide", Iso.to_screen(GUIDE_AT, "village"), 0.72)
var bubble := PictureBubble.new()
var shelf_button: PictureButton           # 트로피를 주는 마을에만 있다
var shelf: TrophyShelf
var album_button: PictureButton            # 레이싱 스티커 도감. 레이싱마을에만 있다
var album: RaceAlbum
var rank_button: PictureButton            # 무지개 레이싱의 시간 랭킹. 레이싱마을에만 있다
var ranks: RankBoard
var friends: Strollers
var street_button: PictureButton
var cards := {}                          # 미션 id → PictureButton


func _ready() -> void:
	var scenery := Scenery.new(village.id)
	add_child(scenery)
	add_child(stage)
	scenery.furnish(stage)
	add_child(scenery.air)
	friends = Strollers.new(_who_is_here(), stage, "village", 0.6)
	var stand := Iso.to_screen(CAR_AT, "village")
	car.position = stand - Vector2(2, 1) * 460.0      # 왼쪽 위에서 길을 따라 들어온다
	car.scale = Vector2(0.72, 0.72)
	stage.add_child(car)
	_add_touch(car, Rect2(-200, -290, 400, 370), _tap_car)
	stage.add_child(guide)
	stage.arrange()
	var missions := Missions.cards(village.id)
	var next: Dictionary = GameState.next_mission(village.id)
	if village.id == "tuning":           # 미션 대신 가게 세 곳
		missions = Cars.PLACES
		next = Cars.PLACES[0 if GameState.garage.size() == 1 else 1]
	elif village.id == "cinema":
		missions = Snacks.PLACES
		next = Snacks.PLACES[0 if GameState.snacks.is_empty() else 2]
	var left := (World.SIZE.x - (missions.size() + 1) * CARD.x - missions.size() * CARD_GAP) / 2.0
	for i in missions.size():
		var m: Dictionary = missions[i]
		var card := PictureButton.new(_picture(m.picture), Vector2(left + i * (CARD.x + CARD_GAP), CARD_TOP), CARD)
		card.caption = m.name
		card.badge = STAR if GameState.is_cleared(village.id, m.id) else null
		card.pulse = not next.is_empty() and next.id == m.id
		if m in Missions.RACES:           # 달리기 두 가지: 지난번에 고른 것이 노란 카드로 먼저 보인다
			card.badge = STAR if GameState.is_cleared(village.id, "run") else null
			card.pulse = m.id == GameState.race and (next.is_empty() or next.id == "run")
			if m.id == GameState.race:
				card.fill = Color("ffe9a0")
		card.pressed.connect(func() -> void: mission_chosen.emit(m.id))
		add_child(card)
		cards[m.id] = card
	street_button = PictureButton.new(load("res://assets/sprites/prop_tree.webp"), Vector2(left + missions.size() * (CARD.x + CARD_GAP), CARD_TOP), CARD)
	street_button.caption = Streets.NAME
	street_button.fill = Color("dff7c4")
	street_button.badge = HEART if GameState.street_waiting(village.id) else null
	street_button.pulse = street_button.badge != null and next.is_empty()
	street_button.pressed.connect(func() -> void: street_chosen.emit())
	add_child(street_button)
	if not missions.is_empty():
		var first: String = next.id if not next.is_empty() else missions[0].id
		cards[GameState.race if first == "run" else first].grab_focus()
	add_child(friends)                    # 인사 말풍선이 카드보다 앞에 보인다
	add_child(bubble)
	if missions.any(func(m: Dictionary) -> bool: return m.has("trophy")):
		shelf_button = PictureButton.new(preload("res://assets/sprites/trophy_run.webp"), Vector2(1700, 180), Vector2(170, 170))
		shelf_button.margin = 18.0
		shelf_button.pressed.connect(_open_shelf)
		add_child(shelf_button)
	if village.id == "racing":
		album_button = PictureButton.new(preload("res://assets/sprites/race_sticker_flag.svg"), Vector2(1700, 375), Vector2(170, 170))
		album_button.margin = 14.0
		album_button.fill = Color("fff3c4")
		album_button.pressed.connect(_open_album)
		add_child(album_button)
		rank_button = PictureButton.new(preload("res://assets/sprites/icon_clock.svg"), Vector2(1700, 570), Vector2(170, 170))
		rank_button.margin = 16.0
		rank_button.fill = Color("dff1ff")
		rank_button.pressed.connect(_open_ranks)
		add_child(rank_button)
	var arrive := car.drive_to(stand.x, 1.2, stand.y)
	arrive.tween_callback(func() -> void:
		Sound.play("arrive")
		_guide(next))


## 이 마을에 나와 있는 친구 둘. 아기 자동차는 엄마를 찾은 뒤에 놀러 다닌다
func _who_is_here() -> Array:
	var all: Array = Streets.FRIENDS.duplicate()
	if "garage" in GameState.stories:
		all.append("baby")
	var first := World.index_of(village.id)
	return [all[first % all.size()], all[(first + 1) % all.size()]]


## 내 자동차를 누르면 빵빵 하고 한마디 한다
func _tap_car() -> void:
	car.cheer()
	Sound.chat("me")


func _open_shelf() -> void:
	if not is_instance_valid(shelf):
		shelf = TrophyShelf.new()
		add_child(shelf)


func _open_album() -> void:
	if not is_instance_valid(album):
		album = RaceAlbum.new()
		add_child(album)


func _open_ranks() -> void:
	if not is_instance_valid(ranks):
		ranks = RankBoard.new()
		add_child(ranks)


## 안내자가 다음에 할 일 하나를 그림으로 알려 준다
func _guide(next: Dictionary) -> void:
	var here := World.index_of(village.id)
	var picture := ""
	var words := ""
	if not next.is_empty():
		picture = next.picture
		words = next.guide
	else:
		picture = "village_%s" % World.VILLAGES[mini(here + 1, World.VILLAGES.size() - 1)].id
		words = "참 잘했어요!"
	var shown: Array[Texture2D] = [_picture(picture)]
	if next.get("id") == "run":          # 두 카드의 그림을 나란히 보여 준다
		shown.assign(Missions.RACES.map(func(r: Dictionary) -> Texture2D: return _picture(r.picture)))
	bubble.popup(guide.position - Vector2(-30, 235), shown, words)
	bubble.either = next.get("id") == "run"


static func _picture(file: String) -> Texture2D:
	return load("res://assets/sprites/%s" % (file if "." in file else file + ".webp"))


## 그림 위에 보이지 않는 누름 영역을 붙인다
static func _add_touch(parent: Node, rect: Rect2, action: Callable) -> Button:
	var touch := Button.new()
	touch.flat = true
	touch.focus_mode = Control.FOCUS_NONE
	touch.position = rect.position
	touch.size = rect.size
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	touch.pressed.connect(action)
	parent.add_child(touch)
	return touch
