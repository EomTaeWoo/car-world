extends Button
## 월드맵의 마을 하나: 렌더링한 마을 그림과 이름표. 잠겨 있으면 흐린 색과 자물쇠. 마을 어디를 눌러도 된다.

const Scenery := preload("res://scripts/scenery.gd")
const World := preload("res://data/world_data.gd")
const SIZE := Vector2(400, 310)          # 누를 수 있는 크기(이름표 포함)
const LOCK := preload("res://assets/sprites/lock.svg")
const PICTURE_SCALE := 0.4713            # 그림 속 판이 지도 타일 다섯 장에 꼭 맞는 크기
const PICTURE_UP := 138.6                # 그림 가운데가 마당 가운데보다 이만큼 위(그림 px)

var data: Dictionary
var locked := true
var key_focus := false:                  # 키보드로 고르는 중일 때만 테두리를 보인다
	set(value):
		key_focus = value
		queue_redraw()

var _picture := Sprite2D.new()
var _lock := Sprite2D.new()
var _time := 0.0
var _shake: Tween
var _opening := false                    # 열리는 연출 동안은 아직 잠긴 모습


func setup(village: Dictionary) -> void:
	data = village
	name = village.id
	size = SIZE
	pivot_offset = Vector2(SIZE.x / 2.0, 185)      # 마당 가운데
	position = World.plot(village.id) - pivot_offset
	flat = true
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_picture.texture = load("res://assets/sprites/village_%s.webp" % village.id)
	_picture.offset = Vector2(0, -PICTURE_UP)
	_picture.position = pivot_offset
	_picture.scale = Vector2.ONE * PICTURE_SCALE
	_picture.show_behind_parent = true
	var fade := ShaderMaterial.new()
	fade.shader = preload("res://scripts/locked.gdshader")
	fade.set_shader_parameter("season", Scenery.dressing())
	Scenery.theme_guard(fade, village.id)
	_picture.material = fade
	add_child(_picture)
	_lock.texture = LOCK
	_lock.scale = Vector2(0.45, 0.45)
	_lock.position = pivot_offset + Vector2(0, -30)
	add_child(_lock)
	_time = World.index_of(village.id) * 0.7
	refresh()
	GameState.changed.connect(refresh)


func refresh() -> void:
	if _opening:
		return
	locked = not GameState.is_unlocked(data.id)
	_lock.visible = locked
	(_picture.material as ShaderMaterial).set_shader_parameter("amount", 1.0 if locked else 0.0)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if locked:
		_picture.scale = Vector2.ONE * PICTURE_SCALE
		return
	# 열린 마을은 "눌러 봐!" 하고 통통 튄다
	var bounce := sin(_time * 4.0) * 0.022
	_picture.scale = Vector2(1.0 - bounce * 0.5, 1.0 + bounce) * PICTURE_SCALE * (0.94 if is_pressed() else 1.0)


## 새로 열린 마을: 잠긴 모습에서 자물쇠가 튀어 오르며 색이 돌아온다
func play_opening() -> void:
	_opening = true
	locked = true
	_lock.show()
	var fade := _picture.material as ShaderMaterial
	fade.set_shader_parameter("amount", 1.0)
	var home := _lock.position
	var tween := create_tween()
	tween.tween_interval(0.7)
	tween.tween_callback(shake)
	tween.tween_interval(0.5)
	tween.tween_property(_lock, "position:y", home.y - 90.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(_lock, "rotation", 0.5, 0.3)
	tween.tween_property(_lock, "modulate:a", 0.0, 0.25)
	tween.parallel().tween_property(fade, "shader_parameter/amount", 0.0, 0.5)
	await tween.finished
	_lock.position = home
	_lock.rotation = 0.0
	_lock.modulate.a = 1.0
	_opening = false
	refresh()


## 잠긴 마을: 부드럽게 좌우로 흔든다
func shake() -> void:
	if _shake:
		_shake.kill()
	rotation = 0.0
	_shake = create_tween()
	for angle: float in [0.05, -0.05, 0.035, -0.02, 0.0]:
		_shake.tween_property(self, "rotation", angle, 0.1).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	var sign_box := StyleBoxFlat.new()
	sign_box.bg_color = Color("8f8a9e") if locked else data.color
	sign_box.border_color = Color.WHITE
	sign_box.set_border_width_all(5)
	sign_box.set_corner_radius_all(28)
	sign_box.corner_detail = 12
	sign_box.shadow_color = Color(0.1, 0.15, 0.1, 0.25)
	sign_box.shadow_size = 5
	var rect := Rect2(SIZE.x / 2.0 - 112, SIZE.y - 56, 224, 56)
	draw_style_box(sign_box, rect)
	draw_string(get_theme_font("font"), rect.position + Vector2(0, 41), data.name,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 36, Color.WHITE)
	if key_focus and has_focus():
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Color.WHITE
		ring.set_border_width_all(8)
		ring.set_corner_radius_all(40)
		draw_style_box(ring, Rect2(Vector2(-8, -8), size + Vector2(16, 16)))
