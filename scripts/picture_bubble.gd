extends Node2D
## 그림 말풍선: 그림 한두 개(두 개면 사이에 화살표)와 짧은 글. 원점은 꼬리 끝(말하는 쪽).

const World := preload("res://data/world_data.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const SIZE := Vector2(500, 200)

var pictures: Array[Texture2D] = []
var text := ""
var accent := Color("ff9f45")
var written := true                      # 거짓이면 글자 없이 그림만 크게 보인다. 말은 소리로 한다
var either := false                      # 그림 둘이 "이것 다음에 저것"이 아니라 "둘 가운데 하나"일 때. 화살표를 그리지 않는다
var lean := 0.0                          # 몸통을 꼬리에서 옆으로 얼마나 밀지
var _tween: Tween


func _ready() -> void:
	z_index = 20
	hide()


## seconds가 0이면 dismiss()할 때까지 남는다.
func popup(at: Vector2, with: Array[Texture2D], words: String, seconds := 0.0, shift := 0.0) -> void:
	position = at
	pictures = with
	text = words
	written = true
	either = false
	Sound.speak(words)               # 글을 못 읽는 아이도 알 수 있게 늘 소리로도 말한다
	lean = shift
	show()
	queue_redraw()
	if _tween:
		_tween.kill()
	scale = Vector2(0.3, 0.3)
	modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if seconds > 0.0:
		_tween.tween_interval(seconds)
		_tween.tween_property(self, "modulate:a", 0.0, 0.3)
		_tween.tween_callback(hide)


## 글자 없이 그림 하나만 크게 보여 주고, 말은 소리로 한다
func show_picture(at: Vector2, picture: Texture2D, words: String, shift := 0.0) -> void:
	popup(at, [picture], words, 0.0, shift)
	written = false


func dismiss() -> void:
	if _tween:
		_tween.kill()
	hide()


func _draw() -> void:
	# 화면 옆으로 나가지 않게 몸통만 안쪽으로 민다
	var left := clampf(position.x + lean - SIZE.x / 2.0, 20.0, World.SIZE.x - SIZE.x - 20.0) - position.x
	var rect := Rect2(Vector2(left, -SIZE.y - 34), SIZE)
	var root := clampf(0.0, left + 60.0, left + SIZE.x - 60.0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE
	box.set_corner_radius_all(48)
	box.corner_detail = 16
	box.shadow_color = Color(0.2, 0.2, 0.3, 0.2)
	box.shadow_size = 8
	draw_style_box(box, rect)
	draw_colored_polygon(PackedVector2Array([Vector2(root - 26, -36), Vector2(root + 26, -36), Vector2.ZERO]), Color.WHITE)
	var o := rect.position
	var spots := PackedFloat32Array([0.5]) if pictures.size() == 1 else PackedFloat32Array([0.27, 0.73])
	for i in pictures.size():
		var room := Vector2(170, 112) if written else Vector2(270, 176)
		var fit := minf(room.x / pictures[i].get_width(), room.y / pictures[i].get_height())
		if pictures[i].get_width() >= 1280:       # 마을 그림은 둘레가 비어 있어 더 크게 그린다
			fit *= 1.4
		var shown := pictures[i].get_size() * fit
		draw_texture_rect(pictures[i], Rect2(o + Vector2(SIZE.x * spots[i], 74 if written else 100) - shown / 2.0, shown), false)
	if pictures.size() == 2 and not either:
		var arrow := o + Vector2(SIZE.x / 2.0 - 40, 74)
		draw_line(arrow, arrow + Vector2(50, 0), accent, 14.0, true)
		draw_colored_polygon(PackedVector2Array([arrow + Vector2(44, -24), arrow + Vector2(80, 0), arrow + Vector2(44, 24)]), accent)
	if written:
		draw_string(FONT, o + Vector2(0, 176), text, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 42, World.INK)
