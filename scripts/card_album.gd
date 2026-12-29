extends Control
## 업적 카드 모음: 열두 장. 다 채우면 금빛 카드가 되고, 아직이면 얼마나 했는지 칸으로 보여 준다.
## 카드를 누르면 이름을 말해 준다. 큰 화살표나 바깥, 뒤로 가기로 닫는다.

const World := preload("res://data/world_data.gd")
const Cards := preload("res://data/card_data.gd")
const PictureButton := preload("res://scripts/picture_button.gd")
const STAR := preload("res://assets/sprites/star.svg")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const CARD := Vector2(272, 270)
const GAP := 20.0
const COLUMNS := 6
const PIPS := 5                          # 칸으로 보이는 최대 수. 더 많으면 막대로
const OUTSIDE := 3000.0

var buttons := {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var view := get_viewport_rect().size
	var origin := (view - World.SIZE) / 2.0
	var left := (World.SIZE.x - COLUMNS * CARD.x - (COLUMNS - 1) * GAP) / 2.0
	for i in Cards.CARDS.size():
		var card := Cards.CARDS[i]
		var got: bool = card.id in GameState.cards
		var b := PictureButton.new(Cards.picture(card), origin + Vector2(left + i % COLUMNS * (CARD.x + GAP), 350 + i / COLUMNS * (CARD.y + GAP + 14.0)), CARD)
		b.caption = card.name
		b.room_below = 34.0
		b.shadow = not got and GameState.card_progress(card) == 0
		b.fill = Color("ffe27a") if got else Color.WHITE
		b.badge = STAR if got else null
		b.pulse = card.id in GameState.cards_new
		b.pressed.connect(func() -> void:
			b.pulse = false
			Sound.speak(card.name + "!"))
		b.draw.connect(_draw_progress.bind(b, card, got))
		add_child(b)
		buttons[card.id] = b
	var close := PictureButton.new(preload("res://assets/sprites/icon_back.svg"), origin + Vector2(40, 24), Vector2(150, 140))
	close.fill = Color("ff8a7a")
	close.margin = 30.0
	close.pressed.connect(queue_free)
	add_child(close)
	buttons.values()[0].grab_focus()
	GameState.see_cards()
	Sound.speak("카드를 모아 봐요!")
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.2)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Sound.play("tap")
		queue_free()


func _draw() -> void:
	draw_rect(Rect2(-OUTSIDE, -OUTSIDE, OUTSIDE * 3.0, OUTSIDE * 3.0), Color(0.16, 0.13, 0.28, 0.6))
	var origin := (get_viewport_rect().size - World.SIZE) / 2.0
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fff6e0")
	box.border_color = Color("ffb84d")
	box.set_border_width_all(16)
	box.set_corner_radius_all(64)
	box.corner_detail = 16
	draw_style_box(box, Rect2(origin + Vector2(50, 200), Vector2(1820, 770)))
	# 별 스티커는 큰 별 하나와 수로
	draw_texture_rect(STAR, Rect2(origin + Vector2(700, 214), Vector2(124, 124)), false)
	draw_string(FONT, origin + Vector2(840, 306), "%d" % GameState.stickers, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, World.INK)
	draw_string(FONT, origin + Vector2(1010, 300), "카드 %d / %d" % [GameState.cards.size(), Cards.CARDS.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 60, World.INK)


## 이름 위의 진행 칸. 많이 해야 하는 것은 막대로
func _draw_progress(b: Control, card: Dictionary, got: bool) -> void:
	if got:
		return
	var now := GameState.card_progress(card)
	var y := CARD.y - 84.0
	if card.goal <= PIPS:
		for k: int in card.goal:
			b.draw_circle(Vector2(CARD.x / 2.0 + (k - (card.goal - 1) / 2.0) * 38.0, y), 14.0, Color("ffb52e") if k < now else Color("e3dde8"), true, -1.0, true)
		return
	for part: Array in [[1.0, Color("e3dde8")], [float(now) / card.goal, Color("ffb52e")]]:
		if part[0] > 0.0:
			b.draw_line(Vector2(50, y), Vector2(50 + (CARD.x - 100) * part[0], y), part[1], 20.0, true)
