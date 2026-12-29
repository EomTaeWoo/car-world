extends "res://scripts/quiz.gd"
## 신호 표지판 맞추기: 칠판의 표지판과 똑같은 것을 고르면, 그 표지판의 뜻을 그림으로 보여 준다.

var _order: Array = Data.SIGNS.keys()


func _build() -> void:
	super()
	_order.shuffle()


func _rounds() -> int:
	return Data.SIGN_ROUNDS.size()


func _ask() -> Array[PictureButton]:
	target = _order[round_index]
	show_model(_sign(target))
	var values := _order.filter(func(id: String) -> bool: return id != target)
	values.shuffle()
	values = values.slice(0, Data.SIGN_ROUNDS[round_index] - 1) + [target]
	values.shuffle()
	var made: Array[PictureButton] = []
	for id: String in values:
		made.append(card(_sign(id), id))
	return made


func _hint() -> void:
	say(_sign(target), "똑같은 표지판은 어디?")


func _right(b: PictureButton) -> void:
	await fly_to_slot(b)
	Sound.play("success")
	await wait(0.35)
	for old in board.get_children():
		old.queue_free()
	# 뜻 그림: 왼쪽에 표지판, 오른쪽에 무슨 뜻인지
	put(_sign(target), Vector2(350, 360), 250.0)
	var sight := put(load("res://assets/sprites/sight_%s.svg" % target), Vector2(890, 360), 620.0)
	var big := sight.scale
	sight.scale = big * 0.3
	create_tween().tween_property(sight, "scale", big, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	say(_sign(target), Data.SIGNS[target])
	await wait(Data.SIGN_SHOW)


static func _sign(id: String) -> Texture2D:
	return load("res://assets/sprites/sign_%s.svg" % id)
