extends "res://scripts/picture_button.gd"
## 큰 숫자 카드. 숫자를 아직 모르는 아이를 위해 아래에 점도 같은 수만큼 찍는다.

const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const COLORS: Array[Color] = [Color("f04a3c"), Color("e8860c"), Color("3aa63f"), Color("2f83e0"), Color("8f54e0")]

var number := 1


func _looks() -> Array:
	return super() + [number]


func _draw() -> void:
	super()
	var color := COLORS[(number - 1) % COLORS.size()]
	draw_string(FONT, Vector2(0, size.y * 0.7), str(number), HORIZONTAL_ALIGNMENT_CENTER, size.x, int(size.y * 0.72), color)
	for i in number:
		draw_circle(Vector2(size.x / 2.0 + (i - (number - 1) / 2.0) * 32.0, size.y - 38.0), 11.0, color, true, -1.0, true)
