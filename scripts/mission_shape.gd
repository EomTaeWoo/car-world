extends "res://scripts/quiz.gd"
## 색깔·모양 맞추기: 칠판에 나온 것과 색도 모양도 똑같은 것을 고른다. 처음에는 색만, 다음에는 모양만 다르고, 그다음에 섞인다.

const ShapeArt := preload("res://scripts/shape_art.gd")

var _picture: Texture2D


func _rounds() -> int:
	return Data.SHAPE_ROUNDS.size()


## 보기의 값은 "색/모양"
func _ask() -> Array[PictureButton]:
	var ask := Data.SHAPE_ROUNDS[round_index]
	var before: Variant = target
	var colors := Data.SHAPE_COLORS.keys()
	var shapes := Data.SHAPES.keys()
	while true:
		colors.shuffle()
		shapes.shuffle()
		target = "%s/%s" % [colors[0], shapes[0]]
		if target != before:
			break
	var values: Array = [target]
	match ask.by:
		"color":
			for i in range(1, ask.choices):
				values.append("%s/%s" % [colors[i], shapes[0]])
		"shape":
			for i in range(1, ask.choices):
				values.append("%s/%s" % [colors[0], shapes[i]])
		_:                               # 색만 같은 것, 모양만 같은 것, 둘 다 다른 것
			values.append_array(["%s/%s" % [colors[0], shapes[1]], "%s/%s" % [colors[1], shapes[0]], "%s/%s" % [colors[1], shapes[1]]].slice(0, ask.choices - 1))
	values.shuffle()
	_picture = _draw_value(target)
	show_model(_picture)
	var made: Array[PictureButton] = []
	for value: String in values:
		made.append(card(_draw_value(value), value))
	return made


func _hint() -> void:
	var parts: PackedStringArray = target.split("/")
	say(_picture, "%s %s, 어디 있나요?" % [Data.SHAPE_COLORS[parts[0]][0], Data.SHAPES[parts[1]]])


func _right(b: PictureButton) -> void:
	await fly_to_slot(b)
	praise(_picture)


static func _draw_value(value: String) -> Texture2D:
	var parts := value.split("/")
	return ShapeArt.texture(parts[1], Data.SHAPE_COLORS[parts[0]][1])
