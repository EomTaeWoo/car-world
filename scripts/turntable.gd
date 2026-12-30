extends Node2D
## 전시장의 회전 플랫폼. 자동차를 올려 한 바퀴 돌려 보인다. 가장자리 전구가 플랫폼을 따라 돈다.

const Car := preload("res://scripts/car.gd")
const Iso := preload("res://scripts/iso.gd")
const SIZE := Vector2(296, 148)
const TALL := 30.0
const LAMPS := 16
const STEP := 0.17                       # 45도 도는 시간(초)

var turns := 0                           # 돌린 횟수(테스트가 본다)
var spinning := false

var _angle := 0.0
var _speed := 0.0
var _round := 0                          # 도는 도중에 새로 돌리면 앞의 것은 멈춘다


func _process(delta: float) -> void:
	_speed = move_toward(_speed, TAU / (STEP * 8.0) if spinning else 0.12, delta * 12.0)
	_angle += _speed * delta
	queue_redraw()


## 자동차를 한 바퀴 돌려 모든 면을 보여 주고 다시 앞을 보게 한다
func spin(car: Car) -> void:
	_round += 1
	var mine := _round
	turns += 1
	spinning = true
	for i in range(1, 9):
		await get_tree().create_timer(STEP).timeout
		if mine != _round:
			return
		car.heading = Iso.toward((Car.FRONT_RIGHT + i) % 8)
	spinning = false
	car.wobble(0.07)


func _draw() -> void:
	_plate(Vector2(0, TALL + 10.0), 1.06, Color(0.25, 0.15, 0.35, 0.18))
	_plate(Vector2(0, TALL), 1.0, Color("8a3fd0"))
	draw_rect(Rect2(-SIZE.x, 0, SIZE.x * 2.0, TALL), Color("8a3fd0"))
	_plate(Vector2.ZERO, 1.0, Color("c79bf2"))
	_plate(Vector2.ZERO, 0.93, Color("f6ecff"))
	for i in 8:                          # 도는 것이 보이게 부챗살 무늬
		var a := _angle + i * TAU / 8.0
		var fan := PackedVector2Array([Vector2.ZERO])
		for k in 5:
			fan.append(Vector2.from_angle(a + k * TAU / 64.0) * SIZE * 0.9)
		draw_colored_polygon(fan, Color("e6d2fa"))
	for i in LAMPS:                      # 앞쪽 옆면의 전구
		var a := fposmod(_angle + i * TAU / LAMPS, TAU)
		if a < PI:
			draw_circle(Vector2.from_angle(a) * SIZE + Vector2(0, TALL * 0.5), 8.0, Color("ffe27a") if i % 2 else Color.WHITE, true, -1.0, true)


func _plate(at: Vector2, big: float, color: Color) -> void:
	draw_set_transform(at, 0.0, Vector2(1.0, SIZE.y / SIZE.x))
	draw_circle(Vector2.ZERO, SIZE.x * big, color, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
