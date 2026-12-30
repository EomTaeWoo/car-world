extends "res://scripts/mission.gd"
## 공부마을 문제 공통: 칠판에 문제가 나오고 아래에서 하나를 고른다. 틀려도 벌칙 없이 다시 고르고,
## 몇 번 틀리면 정답이 살짝 커졌다 작아지며 알려 준다.

const BOARD := Rect2(150, 160, 1160, 400)          # 칠판 안쪽(classroom 그림과 맞춘다)
const CARD := Vector2(240, 240)
const CARD_GAP := 36.0
const CARD_TOP := 690.0
const MODEL := Vector2(430, 360)                    # 보여 주는 그림과 똑같은 것을 놓을 자리
const SLOT := Vector2(1030, 360)
const PICTURE := 290.0
const PRAISE: Array[String] = ["딩동댕!", "맞았어요!", "참 잘했어요!", "최고예요!"]

var round_index := 0
var target: Variant                                 # 정답 보기의 값
var choices: Array[PictureButton] = []
var misses := 0
var busy := true

var board := Node2D.new()                           # 이번 문제에 쓴 것들. 다음 문제에서 비운다


func _backdrop() -> void:
	var room := Sprite2D.new()
	room.texture = preload("res://assets/sprites/classroom.webp")
	room.position = World.SIZE / 2.0
	add_child(room)
	say_lean = 60.0


func _build() -> void:
	add_child(board)


func _start() -> void:
	_next_round()


## 자식이 채운다: 문제 개수
func _rounds() -> int:
	return 0


## 자식이 채운다: board에 문제를 그리고 target을 정해, 보기 버튼들을 돌려준다(값은 meta "value")
func _ask() -> Array[PictureButton]:
	return []


## 자식이 채운다: 안내 말
func _hint() -> void:
	pass


## 자식이 채운다: 맞힌 뒤 보여 줄 것. 끝날 때까지 기다린다
func _right(_b: PictureButton) -> void:
	pass


## 자식이 채운다: 틀린 뒤 도와줄 것
func _wrong() -> void:
	_hint()


func _next_round() -> void:
	busy = true
	misses = 0
	for old in board.get_children():
		old.queue_free()
	choices = _ask()
	var wide := choices.size() * CARD.x + (choices.size() - 1) * CARD_GAP
	for i in choices.size():
		var b := choices[i]
		b.position = Vector2(BOARD.get_center().x - wide / 2.0 + i * (CARD.x + CARD_GAP), CARD_TOP)
		b.silent = true
		b.pressed.connect(choose.bind(b))
		add_child(b)
	choices[0].grab_focus()
	_hint()
	busy = false


func choose(b: PictureButton) -> void:
	if busy:
		return
	if b.get_meta("value") != target:
		Sound.play("boing")              # 벌칙 느낌이 없게 부드러운 소리와 흔들림만
		b.shake()
		misses += 1
		if misses >= Data.QUIZ_HELP:
			for c in choices:
				c.pulse = c.get_meta("value") == target
		_wrong()
		return
	busy = true
	Sound.layer("right")
	b.boing()
	sparks.spray("star", b.position + b.size / 2.0, 12, 70.0)
	await _right(b)
	Burst.fire(self, BOARD.get_center(), 26, 800.0)
	Sound.play("yum")
	guide.cheer()
	await wait(1.1)
	for c in choices:
		c.queue_free()
	choices.clear()
	round_index += 1
	if round_index == _rounds():
		complete()
	else:
		_next_round()


func praise(picture: Texture2D) -> void:
	say(picture, PRAISE[round_index % PRAISE.size()])


func card(picture: Texture2D, value: Variant) -> PictureButton:
	var b := PictureButton.new(picture, Vector2.ZERO, CARD)
	b.margin = 28.0
	b.set_meta("value", value)
	return b


## 칠판 왼쪽에 보여 줄 그림, 오른쪽에 똑같은 것을 놓을 점선 자리
func show_model(picture: Texture2D) -> void:
	var paper := Node2D.new()
	paper.draw.connect(func() -> void:
		paper.draw_line(Vector2(655, 360), Vector2(790, 360), Color(1, 1, 1, 0.9), 16.0, true)
		paper.draw_colored_polygon(PackedVector2Array([Vector2(780, 325), Vector2(830, 360), Vector2(780, 395)]), Color(1, 1, 1, 0.9))
		for i in 24:
			paper.draw_arc(SLOT, 165.0, TAU * i / 24.0, TAU * (i + 0.55) / 24.0, 6, Color(1, 1, 1, 0.75), 9.0, true))
	board.add_child(paper)
	var model := put(picture, MODEL, PICTURE)
	var big := model.scale
	model.scale = Vector2.ZERO
	create_tween().tween_property(model, "scale", big, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func put(picture: Texture2D, at: Vector2, wide: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = picture
	s.scale = Vector2.ONE * wide / picture.get_width()
	s.position = at
	board.add_child(s)
	return s


## 고른 그림이 점선 자리로 날아간다
func fly_to_slot(b: PictureButton) -> void:
	await wait(0.18)                     # 카드가 말랑하게 눌리는 것을 보여 주고
	var s := put(b.picture, b.position + b.size / 2.0, CARD.x - 56.0)
	b.modulate.a = 0.0
	var go := create_tween().set_parallel()
	go.tween_property(s, "position", SLOT, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	go.tween_property(s, "scale", Vector2.ONE * PICTURE * 0.82 / s.texture.get_width(), 0.5)
	await go.finished
	Juice.squash(s, 0.2)
	sparks.spray("shine", SLOT, 7, 130.0)
