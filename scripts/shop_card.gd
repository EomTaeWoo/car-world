extends "res://scripts/picture_button.gd"
## 가게의 카드: 그림이나 자동차 미리 보기, 등급 별, 값(동전 그림 + 숫자). 코인이 모자라면 값이 흐려진다.

const Car := preload("res://scripts/car.gd")
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")
const COIN := preload("res://assets/sprites/coin.svg")
const STAR := preload("res://assets/sprites/star.svg")
const CHECK := preload("res://assets/sprites/badge_check.svg")

var price := 0                           # 0이면 값을 보이지 않는다
var grade := 0
var swatch := Color.TRANSPARENT          # 색 고르기용 물감
var preview: Car
var price_size := 44
var price_color := Color.TRANSPARENT     # 정하면 늘 이 색으로 또렷하게 적는다


func show_car(look: Dictionary, how_big: float, ground: float) -> void:
	preview = Car.new(true)
	preview.look = look
	preview.scale = Vector2(how_big, how_big)
	preview.position = Vector2(size.x / 2.0, ground)
	add_child(preview)


func _looks() -> Array:
	return super() + [price, grade, swatch, price_size, price_color, GameState.coins >= price]


func _draw() -> void:
	super()
	if swatch.a > 0.0:
		var at := Vector2(size.x / 2.0, size.y / 2.0 - (26.0 if price > 0 else 0.0))
		var r := minf(size.x, size.y) * (0.27 if price > 0 else 0.34)
		draw_circle(at, r + 5.0, Color(0.25, 0.2, 0.3, 0.15), true, -1.0, true)
		draw_circle(at, r, swatch, true, -1.0, true)
		draw_circle(at - Vector2(r, r) * 0.35, r * 0.22, Color(1, 1, 1, 0.55), true, -1.0, true)
	for i in grade:
		draw_texture_rect(STAR, Rect2(20 + i * 42, 16, 48, 48), false)
	if price > 0:
		var bold := price_color.a > 0.0
		var enough := bold or GameState.coins >= price
		var text := str(price)
		var wide := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, price_size).x
		var icon := price_size * 1.25
		var x := (size.x - icon - 10.0 - wide) / 2.0
		var base := size.y - 26.0 if picture or swatch.a > 0.0 or preview else size.y / 2.0 + price_size * 0.36
		draw_texture_rect(COIN, Rect2(x, base - price_size * 0.36 - icon / 2.0, icon, icon), false, Color(1, 1, 1, 1.0 if enough else 0.55))
		draw_string(FONT, Vector2(x + icon + 10.0, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, price_size, (price_color if bold else Color("4a4458")) if enough else Color("a79fb3"))
