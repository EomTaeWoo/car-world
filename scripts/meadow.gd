extends MultiMeshInstance2D
## 풀밭: 꽃과 풀 수백 포기(또는 나무숲)를 그리기 호출 한 번으로 그린다. 바람에 흔들리는 것은 셰이더가 해서 게임은 하는 일이 없다.
## 땅 그림 바로 위, 자동차보다 뒤에 있다. 길과 집터에는 심지 않는다. 마을마다 늘 같은 자리에 핀다.

const Data := preload("res://data/light_data.gd")
const Iso := preload("res://scripts/iso.gd")
const Streets := preload("res://data/street_data.gd")
const SHADER := preload("res://scripts/meadow.gdshader")
const SEEN := Rect2(-360, -60, 2640, 1240)

var spots: Array[Vector2] = []           # 심은 자리(화면 px)


static func flowers(place: String, view: String) -> MultiMeshInstance2D:
	var m := new()
	m.texture = load("res://assets/sprites/bits.webp")
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(place + view)
	var plants: Array = []
	for i in range(-22, 23):
		for j in range(-22, 23):
			if not is_grass(Vector2(i, j), view):
				continue
			for k in Data.MEADOW_EACH:
				if rng.randf() < 0.42:
					continue
				var at := Iso.to_screen(Vector2(i + rng.randf_range(-0.32, 0.32), j + rng.randf_range(-0.32, 0.32)), "lane" if view == "lane" else "village")
				if SEEN.has_point(at):
					plants.append([at, Data.MEADOW[place][rng.randi() % 5], rng.randf_range(0.42, 0.62), rng.randf()])
	while plants.size() > Data.MEADOW_MOST:
		plants.remove_at(rng.randi() % plants.size())
	m._plant(plants, 4.0, Rect2(-64, -94, 128, 128), 7.0, Rect2(0.19, 0.28, 0.75, 0.58))      # 그림 칸의 빈 둘레는 그리지 않는다
	return m


## 산책길 맨 뒤를 두르는 나무숲. 자동차가 가지 않는 곳에만 있다
static func forest() -> MultiMeshInstance2D:
	var m := new()
	var shape: Dictionary = Streets.SHAPES.data.tree
	m.texture = Streets.thing("tree")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var plants: Array = []
	for i in range(-22, 23):
		for j in range(-22, 23):
			var at := Iso.to_screen(Vector2(i, j))
			if mini(absi(i), absi(j)) > 2 and i + j <= -13 and i + j >= -14 and at.x > -340 and at.x < 2260 and rng.randf() < 0.75:
				plants.append([at + Vector2(rng.randf_range(-24, 24), rng.randf_range(-8, 8)), 0, rng.randf_range(0.8, 1.05), rng.randf()])
	var unit: float = shape.size[0] / shape.view / Iso.UNIT
	var size := Vector2(shape.size[0], shape.size[1]) / unit
	m._plant(plants.slice(0, Data.FOREST_MOST), 1.0, Rect2(Vector2(-size.x / 2.0, -size.y / 2.0 - shape.lift * 86.6), size), 5.0, Rect2(0.10, 0.14, 0.76, 0.67))
	return m


## 풀이 나는 타일인가(길, 집터, 마을 건물 자리는 아니다)
static func is_grass(at: Vector2, view: String) -> bool:
	if view == "lane":
		if minf(absf(at.x), absf(at.y)) < 2.0:
			return false
		for s: Array in Iso.LAYOUT.data.scene.lane.solid:
			if at == Vector2(s[0], s[1]):
				return false
		return true
	if (at.x < -8 and at.y < 3) or (at.y < -8 and at.x < 3) or (at.x >= -5 and at.x <= 4 and at.y >= -5 and at.y <= 4):
		return false                     # 하늘, 건물 자리
	var ring := maxf(at.x if at.x >= 0 else -at.x - 1, at.y if at.y >= 0 else -at.y - 1)
	return not (ring in [4.0, 5.0] or (at.y in [4.0, 5.0] and at.x < 0) or (at.x in [4.0, 5.0] and at.y < 0))


func _plant(plants: Array, cells: float, cell: Rect2, sway: float, part := Rect2(0, 0, 1, 1)) -> void:
	plants.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("cells", cells)
	material = paint
	cell = Rect2(cell.position + part.position * cell.size, part.size * cell.size)
	var quad := []
	quad.resize(Mesh.ARRAY_MAX)
	quad[Mesh.ARRAY_VERTEX] = PackedVector2Array([cell.position, cell.position + Vector2(cell.size.x, 0), cell.end, cell.position + Vector2(0, cell.size.y)])
	quad[Mesh.ARRAY_TEX_UV] = PackedVector2Array([part.position, Vector2(part.end.x, part.position.y), part.end, Vector2(part.position.x, part.end.y)])
	quad[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var one := ArrayMesh.new()
	one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, quad, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_2D
	many.use_custom_data = true
	many.mesh = one
	many.instance_count = plants.size()
	for i in plants.size():
		var p: Array = plants[i]
		spots.append(p[0])
		many.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ONE * p[2], 0.0, p[0]))
		many.set_instance_custom_data(i, Color(p[1], p[3], sway, 0.0))
	multimesh = many
