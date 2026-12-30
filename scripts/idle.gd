extends Node
## 아이가 한동안 아무것도 누르지 않았는지(autoload `Idle`). 그러면 자동차들이 졸고, 다시 누르면 깜짝 깬다.

signal woke

const Face := preload("res://scripts/car_face.gd")
const SLEEP_AFTER := 20.0                # 이만큼 가만히 있으면 존다(초)
const FONT := preload("res://assets/fonts/Pretendard-SemiBold.otf")

var asleep := false
var _still := 0.0


func _process(delta: float) -> void:
	_still += delta
	Face.clock += delta
	asleep = _still > SLEEP_AFTER


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or not event.is_pressed() and not event is InputEventScreenDrag:
		return
	if event is InputEventMouseButton:   # 자동차들이 누른 곳을 바라본다
		Face.touched = event.position
		Face.touched_at = Face.clock
	if asleep:
		woke.emit()
	stay_awake()


## 영상이나 축하처럼 보기만 하는 동안 부른다
func stay_awake() -> void:
	_still = 0.0
	asleep = false


## 졸고 있는 자동차 위로 떠오르는 z
static func draw_zzz(on: CanvasItem, at: Vector2, time: float) -> void:
	for i in 3:
		var t := fposmod(time * 0.35 + i / 3.0, 1.0)
		var spot := at + Vector2(sin(t * 5.0) * 14.0 + t * 40.0, -t * 110.0)
		var how_big := int(30 + t * 34)
		var alpha := sin(t * PI)
		on.draw_string_outline(FONT, spot, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, how_big, 10, Color(1, 1, 1, alpha))
		on.draw_string(FONT, spot, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, how_big, Color(0.36, 0.45, 0.8, alpha))
