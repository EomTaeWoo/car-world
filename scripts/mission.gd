extends Node2D
## 미션 화면 공통: 배경(보통은 정비소 안), 오른쪽 아래 안내자와 말풍선. 다 하면 complete()를 부른다.
## 실패는 없다. 틀리면 부드럽게 흔들리고 다시 안내한다.

signal completed

const World := preload("res://data/world_data.gd")
const Data := preload("res://data/mission_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const Rays := preload("res://scripts/sun_rays.gd")
const Burst := preload("res://scripts/burst.gd")
const Juice := preload("res://scripts/juice.gd")
const Sparks := preload("res://scripts/sparks.gd")
const Feel := preload("res://data/juice_data.gd")
const FLOOR := 860.0                     # 자동차가 서는 바닥 가운데

var done := false
var say_at := Vector2(1600, 740)         # 말풍선 꼬리 자리와 몸통을 미는 정도
var say_lean := -230.0
var guide := NpcCar.new("guide", Vector2(1690, 975), 0.72)
var bubble := PictureBubble.new()
var sparks := Sparks.new()               # 이 화면에서 튀는 작은 조각들


func _ready() -> void:
	_backdrop()
	_build()
	add_child(guide)
	add_child(sparks)
	add_child(bubble)
	_start()


func _backdrop() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/room.webp")
	room.position = World.SIZE / 2.0
	add_child(room)
	add_child(Rays.new([[Vector2(480, 330), Vector2(830, 960), 60.0, 190.0], [Vector2(1440, 330), Vector2(1090, 960), 60.0, 190.0]]))      # 창문에서 바닥으로 드는 햇살


## 자식이 채운다: 안내자보다 뒤에 놓일 것들
func _build() -> void:
	pass


## 자식이 채운다: 첫 차례 시작
func _start() -> void:
	pass


func say(picture: Texture2D, words: String) -> void:
	bubble.popup(say_at, [picture], words, 0.0, say_lean)


func complete() -> void:
	if done:
		return
	done = true
	bubble.dismiss()
	guide.cheer()
	completed.emit()


func wait(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout
