extends Control
## 화면 위 표시: 뒤로 가기, 코인, 별 스티커, 소리 끄기. 화면 크기에 맞추는 일은 main.gd가 한다.

signal back_pressed
signal cards_opened                      # 업적 카드를 본다
signal parents_opened                    # 톱니바퀴를 꾹 눌렀다

const Juice := preload("res://scripts/juice.gd")
const World := preload("res://data/world_data.gd")
const BigButton := preload("res://scripts/big_button.gd")
const SOUND_ON := preload("res://assets/sprites/icon_sound_on.svg")
const HoldButton := preload("res://scripts/hold_button.gd")
const SOUND_OFF := preload("res://assets/sprites/icon_sound_off.svg")

@onready var back: Button = $Back
@onready var sound: Button = $SoundButton
@onready var coin_label: Label = $Coins/Label
@onready var sticker_label: Label = $Stickers/Label


var parents := HoldButton.new()          # 부모님 설정. 월드맵에만 있고 꾹 눌러야 열린다
var cards := BigButton.new()             # 업적 카드. 월드맵, 마을, 산책길에 있다
var _coins_flying := 0                   # HUD로 날아오는 중이라 아직 숫자에 넣지 않은 것
var _stickers_flying := 0


func _ready() -> void:
	back.pressed.connect(func() -> void: back_pressed.emit())
	sound.pressed.connect(Sound.toggle_mute)
	Sound.muted_changed.connect(_refresh)
	parents.picture = preload("res://assets/sprites/icon_gear.svg")
	parents.seconds = 2.0
	parents.size = Vector2(100, 100)
	parents.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	parents.offset_left = -300.0
	parents.offset_right = -200.0
	parents.offset_top = 39.0
	parents.offset_bottom = 139.0
	parents.held.connect(func() -> void: parents_opened.emit())
	add_child(parents)
	cards.picture = preload("res://assets/sprites/icon_cards.svg")
	cards.color = Color("ffb84d")
	cards.size = Vector2(130, 130)
	cards.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	cards.pressed.connect(func() -> void: cards_opened.emit())
	cards.draw.connect(func() -> void:       # 새로 받은 카드가 있으면 별이 붙는다
		if not GameState.cards_new.is_empty():
			cards.draw_texture_rect(preload("res://assets/sprites/star.svg"), Rect2(82, -14, 64, 64), false))
	add_child(cards)
	GameState.changed.connect(_refresh)
	_refresh()


func set_back_visible(on: bool) -> void:
	back.visible = on
	# 뒤로 가기가 없으면 코인·스티커가 왼쪽 끝으로 붙는다
	var x := 220.0 if on else 40.0
	$Coins.position.x = x
	$Stickers.position.x = x + 280.0


func set_parents_visible(on: bool) -> void:
	parents.visible = on


## 톱니바퀴가 있는 월드맵에서는 그 왼쪽에 놓는다
func set_cards_visible(on: bool, beside_gear: bool) -> void:
	cards.visible = on
	var right := -320.0 if beside_gear else -190.0
	cards.offset_left = right - 130.0
	cards.offset_right = right
	cards.offset_top = 24.0
	cards.offset_bottom = 154.0


func cards_target() -> Vector2:
	return cards.get_global_rect().get_center()


## 날아온 코인이 닿을 곳(화면 좌표)
func coin_target() -> Vector2:
	return $Coins/Icon.get_global_rect().get_center()


func sticker_target() -> Vector2:
	return $Stickers/Icon.get_global_rect().get_center()


## 보상을 날려 보내기 전에 부른다. 하나 닿을 때마다 landed()로 숫자가 오른다.
func expect(coins: int, stickers: int) -> void:
	_coins_flying += coins
	_stickers_flying += stickers
	_refresh()


func landed(sticker: bool) -> void:
	if sticker:
		_stickers_flying -= 1
	else:
		_coins_flying -= 1
	Sound.coin()
	var icon: Control = $Stickers/Icon if sticker else $Coins/Icon      # 받은 쪽이 말랑하게 튄다
	icon.pivot_offset = icon.size / 2.0
	Juice.squash(icon, 0.2, 0.3)
	_refresh()


func _refresh() -> void:
	coin_label.text = str(GameState.coins - _coins_flying)
	sticker_label.text = str(GameState.stickers - _stickers_flying)
	cards.queue_redraw()
	sound.picture = SOUND_OFF if Sound.muted else SOUND_ON
