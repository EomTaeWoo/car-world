extends Node2D
## 전시장의 회전 플랫폼. 자동차를 올려 한 바퀴 돌려 보인다. 가장자리 전구가 플랫폼을 따라 돈다.

const Car := preload("res://scripts/car.gd")
const Iso := preload("res://scripts/iso.gd")
const PLATE := preload("res://assets/sprites/turntable.svg")
const DOT := preload("res://assets/sprites/dot.svg")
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


## 멈춰 있는 판은 그림 한 장, 도는 부챗살과 전구는 한 번에 그린다
func _draw() -> void:
	draw_texture_rect(PLATE, Rect2(-320, -168, 640, 376), false)
	var points := PackedVector2Array([Vector2.ZERO])
	var faces := PackedInt32Array()
	for i in 8:                          # 도는 것이 보이게 부챗살 무늬
		for k in 5:
			points.append(Vector2.from_angle(_angle + i * TAU / 8.0 + k * TAU / 64.0) * SIZE * 0.9)
			if k > 0:
				faces.append_array([0, points.size() - 2, points.size() - 1])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), faces, points, PackedColorArray([Color("e6d2fa")]))
	for i in LAMPS:                      # 앞쪽 옆면의 전구
		var a := fposmod(_angle + i * TAU / LAMPS, TAU)
		if a < PI:
			draw_texture_rect(DOT, Rect2(Vector2.from_angle(a) * SIZE + Vector2(-8.5, TALL * 0.5 - 8.5), Vector2(17, 17)), false, Color("ffe27a") if i % 2 else Color.WHITE)
