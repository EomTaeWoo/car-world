extends Control
## 업적 카드를 새로 받았다: 위에서 금빛 카드가 내려와 잠시 머물다 카드 버튼 쪽으로 날아간다. 누르는 것을 막지 않는다.

const Cards := preload("res://data/card_data.gd")
const STAR := preload("res://assets/sprites/star.svg")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const SIZE := Vector2(520, 150)
const STAY := 1.9

var id := ""
var _picture: Texture2D


func _init(card_id: String, target: Vector2, wide: float) -> void:
	id = card_id
	_picture = Cards.picture(Cards.find(id))
	size = SIZE
	pivot_offset = SIZE / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	position = Vector2((wide - SIZE.x) / 2.0, -SIZE.y - 20.0)
	ready.connect(func() -> void:
		Sound.play("yum")
		var t := create_tween()
		t.tween_property(self, "position:y", 170.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(STAY)
		t.tween_property(self, "position", target - SIZE / 2.0, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.parallel().tween_property(self, "scale", Vector2(0.15, 0.15), 0.45)
		t.tween_callback(queue_free))


func _draw() -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color("ffe27a")
	box.border_color = Color.WHITE
	box.set_border_width_all(10)
	box.set_corner_radius_all(46)
	box.corner_detail = 14
	box.shadow_color = Color(0.2, 0.2, 0.3, 0.25)
	box.shadow_size = 10
	draw_style_box(box, Rect2(Vector2.ZERO, SIZE))
	var fit := minf(112.0 / _picture.get_width(), 112.0 / _picture.get_height())
	var shown := _picture.get_size() * fit
	draw_texture_rect(_picture, Rect2(Vector2(85, 75) - shown / 2.0, shown), false)
	draw_string(FONT, Vector2(150, 94), Cards.find(id).name, HORIZONTAL_ALIGNMENT_CENTER, 280, 50, Color("4a4458"))
	draw_texture_rect(STAR, Rect2(430, 38, 74, 74), false)
