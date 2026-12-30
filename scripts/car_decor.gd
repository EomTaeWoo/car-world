extends Node2D
## 자동차 옆면의 스티커와 바꾼 바퀴. 자동차 그림(Sprite2D)의 자식으로, 렌더링 카메라와 같은 계산으로
## 옆면에 맞게 기울여 그린다. 그래서 자동차 종류나 방향마다 그림을 따로 만들지 않아도 된다.

const Cars := preload("res://data/car_data.gd")
const WHEEL_HALF := 0.36                 # 타이어 그림 한 변의 반(바퀴 반지름 0.33)
const WHEEL_OUT := 0.17                  # 바퀴 가운데에서 바깥 면까지
const STICKER_HALF := 0.27
const EDGE_ON := 0.12                    # 이보다 비스듬하면 안 보이는 것으로 친다

var shape: Dictionary = Cars.SHAPES.data[Cars.FIRST_CAR]
var turn := 0.0                          # 자동차가 돌아선 각도(라디안)
var elevation := 0.0                     # 카메라가 내려다보는 각도(라디안)
var unit := 100.0                        # 모델 1단위의 그림 px
var lift := 0.0                          # 그림 가운데의 높이
var base := Vector2.ZERO                 # 그림 가운데 자리
var roll := 0.0
var sticker: Texture2D
var pop := Vector2.ONE                   # 스티커를 막 붙일 때 커졌다 눌리는 크기
var wheel: Texture2D


func wear(look: Dictionary) -> void:
	sticker = Cars.picture(Cars.item("sticker", look.sticker)) if look.sticker != "none" else null
	wheel = Cars.picture(Cars.item("wheel", look.wheel)) if look.wheel != "basic" else null


func _draw() -> void:
	for side: float in [-1.0, 1.0]:
		if -side * sin(turn) * cos(elevation) < EDGE_ON:
			continue
		if wheel:
			for y: float in shape.wheels:
				_face(wheel, Vector3(side * (shape.wheel_x + WHEEL_OUT), y, 0.33), side, WHEEL_HALF, -side * roll)
		if sticker:
			_face(sticker, Vector3(side * shape.sticker[0], shape.sticker[1], shape.sticker[2]), side, STICKER_HALF, 0.0, pop)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## 옆면(side)에 붙은 그림 한 장
func _face(picture: Texture2D, at: Vector3, side: float, half: float, angle: float, stretch := Vector2.ONE) -> void:
	var flat := Transform2D(_project(Vector3(0, side, 0)), _project(Vector3(0, 0, -1)), base + _project(at - Vector3(0, 0, lift)))
	draw_set_transform_matrix(flat * Transform2D(angle, Vector2.ZERO))
	draw_texture_rect(picture, Rect2(-half * stretch, half * 2.0 * stretch), false)


## 보이는 쪽 옆면의 스티커 자리(그림 px)
func sticker_spot() -> Vector2:
	var side := -signf(sin(turn))
	return base + _project(Vector3(side * shape.sticker[0], shape.sticker[1], shape.sticker[2] - lift))


## 모델 좌표(x 오른쪽, y 뒤쪽, z 위) → 그림 px
func _project(v: Vector3) -> Vector2:
	var x := v.x * cos(turn) - v.y * sin(turn)
	var y := v.x * sin(turn) + v.y * cos(turn)
	return Vector2(x, -(v.z * cos(elevation) + y * sin(elevation))) * unit
