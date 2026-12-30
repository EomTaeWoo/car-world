extends Node2D
## 비 온 뒤의 웅덩이: 하늘빛이 고인 납작한 물웅덩이에 지나가는 자동차와 가로등 불빛이 거꾸로 비친다.
## 화면을 다시 그리지 않고, 가까운 자동차만 뒤집어 한 번 더 그린다(최대 MOST대).

const Glow := preload("res://scripts/glow.gd")
const SHADER := preload("res://scripts/mirror.gdshader")
const MOST := 2                          # 한꺼번에 비치는 자동차
const FLAT := 0.44                       # 웅덩이의 세로 비율
const NEAR := 330.0                      # 이만큼 가까우면 비친다(px)

var stage: Node2D
var pools: Array = []                    # [가운데, 가로 반지름]
var fill := 1.0                          # 고인 정도. 비가 오는 동안 차오른다
var raining := false
var showing := 0                         # 지금 비치는 자동차 수

var _lights: Array = []                  # 비칠 불빛 [자리(땅), 높이, 색]
var _sky: Color
var _images: Array[Sprite2D] = []
var _time := 0.0
var _shine := Node2D.new()


func _init(where: Array, sky: Color, lights: Array) -> void:
	pools = where
	_sky = sky
	_lights = lights
	_shine.material = Glow.adding()
	_shine.draw.connect(_draw_shine)


func _ready() -> void:
	for i in MOST:
		var s := Sprite2D.new()
		var m := ShaderMaterial.new()
		m.shader = SHADER
		s.material = m
		s.hide()
		add_child(s)
		_images.append(s)
	add_child(_shine)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()
	_shine.queue_redraw()
	showing = 0
	if stage == null or fill < 0.3:
		for s in _images:
			s.hide()
		return
	for car: Node in stage.get_children():
		if showing < MOST and car.has_method("cheer"):
			var pool := _nearest(car.position)
			if pool[0].distance_to(car.position) < NEAR and car.position.y < pool[0].y + pool[1] * FLAT:      # 웅덩이보다 앞에 있으면 비치지 않는다
				_reflect(car, _images[showing], pool)
				showing += 1
	for i in range(showing, MOST):
		_images[i].hide()


func _nearest(at: Vector2) -> Array:
	var best: Array = pools[0]
	for p: Array in pools:
		if p[0].distance_squared_to(at) < best[0].distance_squared_to(at):
			best = p
	return best


## 그 자리에 물이 고여 있는가
func is_wet(at: Vector2) -> bool:
	return fill > 0.3 and pools.any(func(p: Array) -> bool: return ((at - p[0]) / Vector2(1.0, FLAT)).length() < p[1] * fill)


## 자동차 그림을 발밑을 축으로 뒤집어 놓는다
func _reflect(car: Node2D, s: Sprite2D, pool: Array) -> void:
	var from: Sprite2D = car._sprite
	s.show()
	s.texture = from.texture
	s.hframes = 1                        # 칸 수를 먼저 줄여야 번호가 넘치지 않는다
	s.vframes = 1
	s.frame = 0
	s.hframes = from.hframes
	s.vframes = from.vframes
	s.frame = from.frame
	s.flip_h = from.flip_h
	s.offset = from.offset
	s.transform = Transform2D(0.0, Vector2(1, -1), 0.0, car.position) * Transform2D(0.0, car.scale, 0.0, Vector2.ZERO) * from.transform
	var m: ShaderMaterial = s.material
	m.set_shader_parameter("pool", Vector3(pool[0].x, pool[0].y, pool[1] * fill))
	m.set_shader_parameter("to_stage", Projection(Transform3D(
		Vector3(s.transform.x.x, s.transform.x.y, 0), Vector3(s.transform.y.x, s.transform.y.y, 0), Vector3(0, 0, 1), Vector3(s.transform.origin.x, s.transform.origin.y, 0))))
	var worn := from.material as ShaderMaterial
	m.set_shader_parameter("painted", worn != null)
	if worn:
		m.set_shader_parameter("mask", worn.get_shader_parameter("mask"))
		m.set_shader_parameter("paint", worn.get_shader_parameter("paint"))


func _draw() -> void:
	for i in pools.size():
		var at: Vector2 = pools[i][0]
		var r: float = pools[i][1] * fill
		if r < 8.0:
			continue
		draw_set_transform(at, 0.0, Vector2(1.0, FLAT))
		Glow.dot(self, Vector2.ZERO, r * 1.05, Color(0.45, 0.36, 0.25, 0.22))      # 젖은 가장자리
		Glow.dot(self, Vector2.ZERO, r, Color(_sky.darkened(0.12), 0.72))
		Glow.dot(self, Vector2(0, -r * 0.1), r * 0.82, Color(_sky.lightened(0.25), 0.4))
		if raining:                      # 빗방울이 그리는 동그라미
			for k in 2:
				var t := fposmod(_time * 0.9 + i * 0.37 + k * 0.5, 1.0)
				draw_arc(Vector2(sin(i * 5.0 + k * 3.0 + floorf(_time * 0.9 + i * 0.37 + k * 0.5)) * r * 0.5, 0), r * 0.32 * t, 0.0, TAU, 18, Color(1, 1, 1, 0.55 * (1.0 - t)), 4.0)
	draw_set_transform(Vector2.ZERO)


## 불빛이 물에 길게 비친 줄기와, 천천히 흐르는 물빛 반짝임
func _draw_shine() -> void:
	for i in pools.size():
		var at: Vector2 = pools[i][0]
		var r: float = pools[i][1] * fill
		if r < 8.0:
			continue
		var slide := sin(_time * 0.6 + i * 1.7) * r * 0.25
		_shine.draw_texture_rect(Glow.soft(), Rect2(at + Vector2(slide - r * 0.5, -r * 0.2), Vector2(r, r * 0.16)), false, Color(1, 1, 1, 0.3))
		for light: Array in _lights:     # 가까운 불빛만, 물 안에서 길게
			var far: float = absf(light[0].x - at.x)
			if far < r * 3.2 and light[0].y < at.y + 40.0:
				var x := clampf((light[0].x - at.x) * 0.3, -r * 0.55, r * 0.55) + sin(_time * 1.8 + i) * 3.0
				_shine.draw_texture_rect(Glow.soft(), Rect2(at + Vector2(x - r * 0.2, -r * FLAT * 0.85), Vector2(r * 0.4, r * FLAT * 1.7)), false, Color(light[1], 0.45))
