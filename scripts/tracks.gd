extends MultiMeshInstance2D
## 바퀴 자국: 달리는 자동차 뒤로 두 줄이 남았다가 서서히 옅어진다. 눈 위는 푸르스름하게 파이고, 길은 흙빛, 풀밭은 눌린 풀빛이다.
## 자국은 자동차가 STEP만큼 움직일 때만 새로 놓고, 옅어지는 것은 셰이더가 한다. MOST개를 돌려 써서 늘어나지 않고 그리기 호출도 한 번이다.

const Data := preload("res://data/light_data.gd")
const Iso := preload("res://scripts/iso.gd")
const Meadow := preload("res://scripts/meadow.gd")
const SHADER := preload("res://scripts/tracks.gdshader")
const MOST: int = Data.TRACK_MOST

var stage: Node                          # 자국을 남기는 자동차들이 선 곳
var scene := "lane"                      # 땅의 종류: lane, village, map
var snowy := false
var unit := 159.0                        # 자동차 그림에서 모델 1단위(px)
var laid := 0                            # 지금까지 놓은 자국 수(테스트가 본다)

var _last := {}                          # 자동차 → 마지막으로 자국을 놓은 자리
var _born := PackedFloat32Array()
var _now := 0.0


func _init(where: Node, view: String, snow: bool, how_big := 159.0) -> void:
	stage = where
	scene = view
	snowy = snow
	unit = how_big
	var paint := ShaderMaterial.new()
	paint.shader = SHADER
	paint.set_shader_parameter("life", Data.TRACK_LIFE)
	paint.set_shader_parameter("rim", 0.5 if snow else 0.0)
	material = paint
	var quad := []
	quad.resize(Mesh.ARRAY_MAX)
	quad[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	quad[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	quad[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var one := ArrayMesh.new()
	one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, quad, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_2D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = one
	many.instance_count = MOST
	for i in MOST:                       # 아직 안 쓴 자국은 크기가 없다
		many.set_instance_transform_2d(i, Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO))
		many.set_instance_custom_data(i, Color(-100.0, 0, 0, 0))
		_born.append(-100.0)
	multimesh = many


## 아직 보이는 자국 수
func count() -> int:
	var n := 0
	for at in _born:
		n += 1 if _now - at < Data.TRACK_LIFE else 0
	return n


func _process(delta: float) -> void:
	_now += delta
	visible = count_recent()
	if visible:
		(material as ShaderMaterial).set_shader_parameter("now", _now)
	for car: Node in stage.get_children():
		if car.has_method("cheer"):
			_follow(car)


func count_recent() -> bool:
	return laid > 0 and _now - _born[(laid - 1) % MOST] < Data.TRACK_LIFE


func _follow(car: Node2D) -> void:
	var at := car.position
	var from: Vector2 = _last.get(car, Vector2.INF)
	var step := Data.TRACK_STEP * unit / 159.0
	if from != Vector2.INF and from.distance_to(at) < step:
		return
	_last[car] = at
	if from == Vector2.INF or from.distance_to(at) > step * 6.0 or car._lift > 30.0:
		return                           # 처음 나타났거나, 다른 길로 옮겨 왔거나, 뛰어올랐다
	var run := (at - from) / Vector2(1.0, Iso.DEPTH)
	var ahead := run.normalized()
	var big := car.scale.x * unit
	var back := at - (at - from) * 0.5 - _flat(ahead) * 0.62 * big      # 뒷바퀴 자리
	var color := _ground(back)
	for side: float in [-0.86, 0.86]:
		var i := laid % MOST
		laid += 1
		_born[i] = _now
		var across := _flat(ahead.orthogonal())
		multimesh.set_instance_transform_2d(i, Transform2D((at - from) * 1.04, across * 0.27 * big, back + across * side * big))
		multimesh.set_instance_color(i, color)
		multimesh.set_instance_custom_data(i, Color(_now, run.length() / (0.17 * big), 0, 0))


## 땅 위의 방향을 화면으로 눕힌다
static func _flat(way: Vector2) -> Vector2:
	return Vector2(way.x, way.y * Iso.DEPTH)


func _ground(at: Vector2) -> Color:
	if snowy:
		return Color(Data.TRACK.snow)
	if scene != "map" and Meadow.is_grass(Iso.to_tile(at, scene).round(), "lane" if scene == "lane" else "street"):
		return Color(Data.TRACK.grass)
	return Color(Data.TRACK.road)
