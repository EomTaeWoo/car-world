extends Node2D
## 뒤에서 본 길(무지개 레이싱): 먼 언덕과 하늘, 풀밭과 세 차선의 길, 무지개 구간, 길가의 나무와 꽃, 문.
## 길과 길가는 토막마다 한 번만 만들어 두고, 원근은 셰이더(road_ahead.gdshader)가 그린다. 달릴 때는 숫자 몇 개만 보낸다.

const Rush := preload("res://data/rush_data.gd")
const ROAD_SHADER := preload("res://scripts/road_ahead.gdshader")
const PROPS_SHADER := preload("res://scripts/road_ahead_props.gdshader")
const SKY := preload("res://assets/sprites/rush_sky.webp")
const PROPS := preload("res://assets/sprites/rush_props.webp")
const TRIMS := preload("res://data/rush_trims.json")
const GATE := preload("res://assets/sprites/rush_gate.webp")
const ARCH := preload("res://assets/sprites/rush_arch.webp")
const HORIZON := 366.0                   # 지평선의 화면 y
const FEET := 945.0                      # 자동차가 선 곳의 화면 y
const DEPTH := 1150.0                    # 카메라에서 자동차까지의 거리
const SIGHT := 10500.0                   # 이보다 먼 길은 언덕 너머라 보이지 않는다
const CENTER := 960.0
const GATE_SIZE := 1.5                   # 문 그림의 크기(자동차 자리에서)
const GATE_FEET := 780.0                 # 문 그림에서 땅의 높이
const STEP := 300.0                      # 길 조각 하나의 길이. 연석과 풀밭의 색이 바뀐다
const OVER := 3000.0
const World := Vector2(1920, 1080)
const ALL := Rect2(-1e5, -1e5, 2e5, 2e5)
const TOP := Color("2f8ef6")
const GRASS: Array[Color] = [Color("6fdc52"), Color("7fe664")]
const KERB: Array[Color] = [Color("ffffff"), Color("f0524f"), Color("ffffff"), Color("ffc42e"), Color("ffffff"), Color("3fa0f5"), Color("ffffff"), Color("ff7fb2")]
const ASPHALT := Color("8b93d6")
const RAINBOW: Array[Color] = [Color("ff625d"), Color("ffa147"), Color("ffd941"), Color("73d662"), Color("5fb3f8"), Color("ac83f3")]

var place := 0.0
var side := 0.0
var gates: Array[Node2D] = []          # 가까운 차례: 출발, 무지개 구간마다 하나, 결승

var _here := 0.0
var _slope := 0.0
var _hills: Array[Sprite2D] = []
var _ground := ShaderMaterial.new()
var _stand := ShaderMaterial.new()
var _pieces: Array[Node2D] = []          # 길 토막과 길가 토막. meta "at"이 시작하는 거리
var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _order := PackedInt32Array()


func _ready() -> void:
	for i in 3:
		var hill := Sprite2D.new()
		hill.texture = SKY
		hill.centered = false
		add_child(hill)
		_hills.append(hill)
	for look: ShaderMaterial in [_ground, _stand]:
		look.shader = ROAD_SHADER if look == _ground else PROPS_SHADER
		look.set_shader_parameter("bends", Vector4(Rush.BENDS[0], Rush.BENDS[1], Rush.BENDS[2], Rush.BENDS[3]))
		look.set_shader_parameter("waves", Vector4(Rush.WAVES[0], Rush.WAVES[1], Rush.WAVES[2], Rush.WAVES[3]))
		look.set_shader_parameter("lens", Vector4(HORIZON, FEET, DEPTH, SIGHT))
	var many := int(Rush.LENGTH / Rush.PIECE) + 6
	for i in range(-1, many):
		_lay(i * Rush.PIECE, _ground, _road_piece.bind(i * Rush.PIECE), RID())
	var arches := {0.0: GATE, Rush.LENGTH: GATE}
	for at in Rush.RAINBOWS:
		arches[at] = ARCH
	for i in range(many - 1, -2, -1):    # 먼 것부터 그려서 가까운 것이 앞에 온다
		var from := i * Rush.PIECE
		_lay(from, _stand, _roadside.bind(from), PROPS.get_rid())
		if arches.has(from):
			var gate := Node2D.new()
			gate.draw.connect(_draw_gate.bind(gate, arches[from]))
			gate.set_meta("at", from + (260.0 if from == 0.0 else 0.0))
			add_child(gate)
			gates.push_front(gate)
	look_from(0.0, 0.0)


## 문은 가운데가 비어 있어서 그림이 있는 토막만 그린다(data/rush_trims.json)
func _draw_gate(gate: Node2D, picture: Texture2D) -> void:
	for r: Array in TRIMS.data[picture.resource_path.get_file().get_basename()]:
		var part := Rect2(r[0], r[1], r[2], r[3])
		gate.draw_texture_rect_region(picture, Rect2(part.position - Vector2(picture.get_width() / 2.0, GATE_FEET), part.size), part, Color.WHITE, false, false)


## 카메라를 옮긴다. at은 달린 거리, across는 옆으로 벗어난 거리
func look_from(at: float, across: float) -> void:
	place = at
	side = across
	_here = Rush.curve(at)
	_slope = Rush.slope(at)
	for look: ShaderMaterial in [_ground, _stand]:
		look.set_shader_parameter("place", place)
		look.set_shader_parameter("side", side)
		look.set_shader_parameter("here", _here)
		look.set_shader_parameter("slope", _slope)
	var wide := float(SKY.get_width())
	for i in _hills.size():              # 굽이를 돌면 먼 풍경이 옆으로 흐른다
		_hills[i].position = Vector2((i - 1) * wide - fposmod(_slope * DEPTH + side * 0.04 - 200.0, wide), 0)
	for piece in _pieces:
		var from: float = piece.get_meta("at") - place
		piece.visible = from < SIGHT and from > -Rush.PIECE - 500.0
	for gate in gates:
		var ahead: float = gate.get_meta("at") - place
		gate.visible = ahead < SIGHT and ahead > -DEPTH * 0.55
		if gate.visible:
			var s := near(ahead) * smoothstep(SIGHT, SIGHT * 0.86, ahead) * GATE_SIZE
			gate.scale = Vector2(s, s)
			gate.position = spot(0.0, ahead)


## 가까울수록 큰 비율. 자동차가 선 곳에서 1
static func near(ahead: float) -> float:
	return DEPTH / (DEPTH + maxf(ahead, -900.0))


## 길 위의 자리(옆으로 벗어난 거리, 앞으로 떨어진 거리)가 화면의 어디인지
func spot(across: float, ahead: float) -> Vector2:
	var last := near(SIGHT)
	var x := across + Rush.curve(place + ahead) - _here - _slope * ahead - side
	return Vector2(CENTER + x * near(ahead), HORIZON + (FEET - HORIZON) * (near(ahead) - last) / (1.0 - last))


func _draw() -> void:
	draw_rect(Rect2(-OVER, -OVER, OVER * 2.0 + World.x, OVER + 1.0), TOP)      # 하늘 그림의 위쪽
	draw_rect(Rect2(-OVER, HORIZON - 1.0, OVER * 2.0 + World.x, OVER), GRASS[0])


func _lay(at: float, look: ShaderMaterial, build: Callable, picture: RID) -> void:
	var piece := Node2D.new()
	piece.material = look
	piece.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	piece.set_meta("at", at)
	add_child(piece)
	_pieces.append(piece)
	_points.clear()
	_colors.clear()
	_uvs.clear()
	_order.clear()
	build.call()
	if _order.is_empty():
		return
	var item := piece.get_canvas_item()
	piece.draw.connect(RenderingServer.canvas_item_add_triangle_array.bind(item, _order.duplicate(), _points.duplicate(), _colors.duplicate(), _uvs.duplicate(), PackedInt32Array(), PackedFloat32Array(), picture))
	RenderingServer.canvas_item_set_custom_rect(item, true, ALL)      # 셰이더가 자리를 옮기므로 점의 자리로 화면 밖인지 가리지 않는다


func _quad(corners: Array[Vector2], colors: Array[Color], uvs: Array[Vector2]) -> void:
	var k := _points.size()
	for i in 4:
		_points.append(corners[i])
		_colors.append(colors[i])
		_uvs.append(uvs[i])
	_order.append_array([k, k + 1, k + 2, k, k + 2, k + 3])


## 길을 따라 놓인 띠 한 조각. soft면 양옆 가장자리를 부드럽게 번지게 한다
func _band(left: float, right: float, from: float, to: float, color: Color, soft := true) -> void:
	var c: Array[Color] = [color, color, color, color]
	_quad([Vector2(left, from), Vector2(right, from), Vector2(right, to), Vector2(left, to)], c, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	if not soft:
		return
	var none := Color(color, 0.0)
	_quad([Vector2(left, from), Vector2(left, from), Vector2(left, to), Vector2(left, to)], [none, color, color, none], [Vector2(-1, 0), Vector2.ZERO, Vector2.ZERO, Vector2(-1, 0)])
	_quad([Vector2(right, from), Vector2(right, from), Vector2(right, to), Vector2(right, to)], [color, none, none, color], [Vector2.ZERO, Vector2(1, 0), Vector2(1, 0), Vector2.ZERO])


func _road_piece(start: float) -> void:
	var rainbow := Rush.is_rainbow(start)
	for i in int(Rush.PIECE / STEP):
		var from := start + i * STEP
		var to := from + STEP
		var n := posmod(roundi(from / STEP), 8)
		if n % 2 == 1:                   # 짙은 풀밭은 바탕에 이미 칠해져 있다
			_band(-9000.0, 9000.0, from, to, GRASS[1], false)
		for half in 2:                   # 색색의 연석
			var a := from + half * STEP / 2.0
			for way: float in [-1.0, 1.0]:
				var edges := [way * (Rush.ROAD - 8.0), way * (Rush.ROAD + 62.0)]
				_band(edges.min(), edges.max(), a, a + STEP / 2.0, KERB[(n * 2 + half) % 8])
		if not rainbow:
			_band(-Rush.ROAD, Rush.ROAD, from, to, ASPHALT)
	if rainbow:
		var wide := Rush.ROAD * 2.0 / RAINBOW.size()
		for i in int(Rush.PIECE / STEP):
			for k in RAINBOW.size():
				var x := -Rush.ROAD + k * wide
				_band(x, x + wide, start + i * STEP, start + (i + 1) * STEP, RAINBOW[k])
				_band(x + 6.0, x + 24.0, start + i * STEP, start + (i + 1) * STEP, RAINBOW[k].lightened(0.45))
		for i in 26:                     # 드문드문 하얀 별
			_sparkle(Vector2(-Rush.ROAD + (posmod(i * 5, 6) + 0.55) * wide, start + 90.0 + i * 88.0), 34.0 if i % 3 else 48.0)
	else:
		for i in int(Rush.PIECE / STEP):  # 차선 사이의 하얀 점선
			for x: float in [-0.5, 0.5]:
				_band(x * Rush.LANE - 11.0, x * Rush.LANE + 11.0, start + i * STEP + 40.0, start + i * STEP + 190.0, Color.WHITE)
	if start == 0.0:                     # 출발선
		_band(-Rush.ROAD, Rush.ROAD, 170.0, 215.0, Color.WHITE)
	if start == Rush.LENGTH:             # 체커 무늬 결승선
		for i in 12:
			for j in 3:
				var w := Rush.ROAD * 2.0 / 12.0
				_band(-Rush.ROAD + i * w, -Rush.ROAD + (i + 1) * w, start + j * w, start + (j + 1) * w, Color("4a3a52") if (i + j) % 2 else Color.WHITE)


func _sparkle(at: Vector2, size: float) -> void:
	var k := _points.size()
	_points.append(at)
	_colors.append(Color.WHITE)
	_uvs.append(Vector2.ZERO)
	for i in 8:                          # 길에 누운 그림이라 앞뒤로 길게 그려야 눈에는 고르게 보인다
		_points.append(at + Vector2.from_angle(i * PI / 4.0) * (size if i % 2 == 0 else size * 0.32) * Vector2(1.0, 1.9))
		_colors.append(Color.WHITE)
		_uvs.append(Vector2.ZERO)
	for i in 8:
		_order.append_array([k, k + 1 + i, k + 1 + (i + 1) % 8])


## 길가의 나무와 꽃. 먼 것부터 담는다
func _roadside(start: float) -> void:
	var all: Array[Array] = []           # [거리, 옆, 칸, 크기]
	var first := ceili(start / Rush.ROADSIDE_GAP)
	var i := first
	while i * Rush.ROADSIDE_GAP < start + Rush.PIECE:
		for way: float in [-1.0, 1.0]:
			var kind: Array = Rush.ROADSIDE[posmod(i * 2 + (9 if way > 0.0 else 0), Rush.ROADSIDE.size())]
			all.append([i * Rush.ROADSIDE_GAP + (150.0 if way > 0.0 else 0.0), way * (Rush.ROAD + 62.0 + kind[2]), Rush.CELLS[kind[0]], kind[1]])
			if posmod(i, 2) == int(way > 0.0):      # 뒤쪽 숲은 양옆에 번갈아 성기게. 그림이 겹칠수록 느려진다
				continue
			var far: Array = Rush.ROADSIDE[[0, 3, 5, 9][posmod(i / 2 + int(way), 4)]]
			all.append([i * Rush.ROADSIDE_GAP + 220.0, way * (Rush.ROAD + 1300.0 + 420.0 * posmod(i * 7, 5)), Rush.CELLS[far[0]], far[1] * 1.15])
		i += 1
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for one: Array in all:
		var cell := Vector2(one[2] % 5, one[2] / 5)
		var at := Vector2(one[1], one[0])
		var big := Color(one[3] / 4.0, 1, 1)
		var uvs: Array[Vector2] = []
		var t: Array = TRIMS.data["rush_props"][one[2]]      # 비어 있는 둘레는 칠하지 않는다
		for c: Vector2 in [Vector2(t[0], t[1]), Vector2(t[2], t[1]), Vector2(t[2], t[3]), Vector2(t[0], t[3])]:
			uvs.append((cell + c) / Vector2(5, 3))
		_quad([at, at, at, at], [big, big, big, big], uvs)
