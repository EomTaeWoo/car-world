extends Node2D
## 미션 화면 공통: 정비소 안 배경, 오른쪽 아래 안내자와 말풍선. 다 하면 complete()를 부른다.
## 실패는 없다. 틀리면 부드럽게 흔들리고 다시 안내한다.

signal completed

const World := preload("res://data/world_data.gd")
const Data := preload("res://data/mission_data.gd")
const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const PictureBubble := preload("res://scripts/picture_bubble.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const Burst := preload("res://scripts/burst.gd")
const FLOOR := 965.0

var done := false
var guide := NpcCar.new("guide", Vector2(1670, 1010), 0.85)
var bubble := PictureBubble.new()


func _ready() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/room.webp")
	room.position = World.SIZE / 2.0
	add_child(room)
	_build()
	add_child(guide)
	add_child(bubble)
	_start()


## 자식이 채운다: 안내자보다 뒤에 놓일 것들
func _build() -> void:
	pass


## 자식이 채운다: 첫 차례 시작
func _start() -> void:
	pass


func say(picture: Texture2D, words: String) -> void:
	bubble.popup(Vector2(1590, 770), [picture], words, 0.0, -230.0)


func complete() -> void:
	if done:
		return
	done = true
	bubble.dismiss()
	guide.cheer()
	completed.emit()


func wait(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout
