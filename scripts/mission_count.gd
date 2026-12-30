extends "res://scripts/quiz.gd"
## 숫자 세기: 칠판의 자동차나 바퀴를 세어 같은 숫자를 고른다. 하나씩 누르면 몇 번째인지 숫자가 붙는다.
## 틀리면 안내자와 함께 처음부터 세어 본다.

const NumberCard := preload("res://scripts/number_card.gd")
const Cars := preload("res://data/car_data.gd")
const NUMBERS: Array[String] = ["하나", "둘", "셋", "넷", "다섯"]
const LINE := 515.0                      # 칠판에서 바퀴가 닿는 줄
const STEP := 0.6                        # 함께 셀 때 하나에 걸리는 시간(초)

var things: Array[Node2D] = []
var counted: Array[int] = []             # 센 차례대로 things의 번호

var _marks := Node2D.new()
var _counting := 0                       # 세는 도중에 새로 세기 시작하면 앞의 것은 멈춘다


func _build() -> void:
	super()
	_marks.z_index = 6
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


func _rounds() -> int:
	return Data.COUNT_ROUNDS.size()


func _ask() -> Array[PictureButton]:
	var ask := Data.COUNT_ROUNDS[round_index]
	var before: Variant = target
	while target == before:              # 앞 문제와 다른 수
		target = randi_range(ask.from, ask.to)
	_counting += 1
	things.clear()
	counted.clear()
	_marks.queue_redraw()
	var road := Node2D.new()
	road.draw.connect(func() -> void: road.draw_line(Vector2(BOARD.position.x + 40, LINE + 8), Vector2(BOARD.end.x - 40, LINE + 8), Color(1, 1, 1, 0.8), 8.0, true))
	board.add_child(road)
	var models := Cars.CARS.map(func(c: Dictionary) -> String: return c.id)
	models.shuffle()
	var paints := World.CAR_COLORS.keys()
	paints.shuffle()
	var wheel: String = Data.TIRES.pick_random()
	for i: int in target:
		var at := Vector2(BOARD.get_center().x + (i - (target - 1) / 2.0) * 222.0, LINE - (34.0 if ask.thing == "car" else 0.0))
		var thing: Node2D
		if ask.thing == "car":
			thing = Car.new(true)
			thing.look = Cars.PLAIN.merged({"car": models[i % models.size()], "color": paints[i % paints.size()]}, true)
			thing.scale = Vector2(0.44, 0.44)
		else:
			thing = Node2D.new()
			var tire := Sprite2D.new()
			tire.texture = load("res://assets/sprites/tire_%s.webp" % wheel)
			tire.scale = Vector2.ONE * 185.0 / tire.texture.get_width()
			tire.position.y = -92.0
			thing.add_child(tire)
			tire.rotation = -TAU
			create_tween().tween_property(tire, "rotation", 0.0, 0.6 + i * 0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		thing.position = Vector2(BOARD.position.x + 60.0, at.y)
		thing.modulate.a = 0.0
		var drive := create_tween().set_parallel()
		drive.tween_property(thing, "position", at, 0.6 + i * 0.08).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		drive.tween_property(thing, "modulate:a", 1.0, 0.25)
		board.add_child(thing)
		things.append(thing)
		var touch := Button.new()
		touch.flat = true
		touch.focus_mode = Control.FOCUS_NONE
		touch.position = Vector2(at.x - 108, LINE - 230)
		touch.size = Vector2(216, 250)
		for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			touch.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		touch.pressed.connect(_touch.bind(i))
		board.add_child(touch)
	var numbers := range(1, Data.COUNT_MAX + 1)
	numbers.erase(target)
	numbers.shuffle()
	numbers = numbers.slice(0, Data.COUNT_CHOICES - 1) + [target]
	numbers.sort()
	var made: Array[PictureButton] = []
	for n: int in numbers:
		var b := NumberCard.new(null, Vector2.ZERO, CARD)
		b.number = n
		b.set_meta("value", n)
		made.append(b)
	return made


func _hint() -> void:
	var car: bool = Data.COUNT_ROUNDS[round_index].thing == "car"
	say(preload("res://assets/sprites/icon_count.svg"), "자동차가 몇 대일까요?" if car else "바퀴가 몇 개일까요?")


## 아이가 하나씩 눌러 센다. 다 셌는데 또 누르면 처음부터
func _touch(i: int) -> void:
	if busy:
		return
	_counting += 1
	if counted.size() == things.size():
		counted.clear()
	if i not in counted:
		_mark(i)


func _mark(i: int) -> void:
	counted.append(i)
	Sound.play("bubble")
	Sound.speak(NUMBERS[counted.size() - 1])
	_marks.queue_redraw()
	var hop := create_tween()
	hop.tween_property(things[i], "position:y", LINE - 34.0, 0.12).set_ease(Tween.EASE_OUT)
	hop.tween_property(things[i], "position:y", LINE, 0.2).set_ease(Tween.EASE_IN)
	hop.tween_callback(Juice.squash.bind(things[i], 0.1, 0.3))


## 처음부터 하나씩 센다
func _count_all() -> void:
	_counting += 1
	var mine := _counting
	counted.clear()
	for i in things.size():
		_mark(i)
		await wait(STEP)
		if mine != _counting:
			return


func _wrong() -> void:
	say(preload("res://assets/sprites/icon_count.svg"), "같이 세어 봐요!")
	_count_all()


func _right(b: PictureButton) -> void:
	for c in choices:
		c.pulse = c == b
	bubble.dismiss()
	await _count_all()
	for thing in things:
		if thing is Car:
			thing.smile(1.5)
	say(preload("res://assets/sprites/star.svg"), PRAISE[round_index % PRAISE.size()])


func _draw_marks() -> void:
	var font := PictureBubble.FONT
	for n in counted.size():
		var at := Vector2(things[counted[n]].position.x, 235.0)
		_marks.draw_circle(at, 46.0, Color.WHITE, true, -1.0, true)
		_marks.draw_string(font, at + Vector2(-46, 26), str(n + 1), HORIZONTAL_ALIGNMENT_CENTER, 92, 72, NumberCard.COLORS[n % NumberCard.COLORS.size()])
