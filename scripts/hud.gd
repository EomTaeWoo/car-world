extends Control
## 화면 위 표시: 뒤로 가기, 코인, 별 스티커, 소리 끄기. 화면 크기에 맞추는 일은 main.gd가 한다.

signal back_pressed

const World := preload("res://data/world_data.gd")
const SOUND_ON := preload("res://assets/sprites/icon_sound_on.svg")
const SOUND_OFF := preload("res://assets/sprites/icon_sound_off.svg")

@onready var back: Button = $Back
@onready var sound: Button = $SoundButton
@onready var coin_label: Label = $Coins/Label
@onready var sticker_label: Label = $Stickers/Label


func _ready() -> void:
	back.pressed.connect(func() -> void: back_pressed.emit())
	sound.pressed.connect(Sound.toggle_mute)
	Sound.muted_changed.connect(_refresh)
	GameState.changed.connect(_refresh)
	_refresh()


func set_back_visible(on: bool) -> void:
	back.visible = on
	# 뒤로 가기가 없으면 코인·스티커가 왼쪽 끝으로 붙는다
	var x := 220.0 if on else 40.0
	$Coins.position.x = x
	$Stickers.position.x = x + 280.0


## 날아온 코인이 닿을 곳(화면 좌표)
func coin_target() -> Vector2:
	return $Coins/Icon.get_global_rect().get_center()


func _refresh() -> void:
	coin_label.text = str(GameState.coins)
	sticker_label.text = str(GameState.stickers)
	sound.picture = SOUND_OFF if Sound.muted else SOUND_ON
