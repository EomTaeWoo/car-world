extends Node2D
## 미션의 작은 조각들: 별, 하트, 반짝이, 비눗방울, 물방울, 팝콘, 부스러기. 화면마다 하나씩 두고 spray()로 뿌린다.
## 조각이 몇 개든 그림 한 장(sparks.svg)으로 한 번에 그린다. 폭죽과 합쳐 Data.BITS_MOST개를 넘지 않는다.

const Data := preload("res://data/juice_data.gd")
const Burst := preload("res://scripts/burst.gd")
const SHEET := preload("res://assets/sprites/sparks.svg")
const CELL := 100.0

var bits: Array[Dictionary] = []
var seen := {}                           # 종류 → 지금까지 뿌린 개수(테스트가 본다)


func _init() -> void:
	z_index = 12


## at 둘레 spread(px) 안에서 count개를 뿌린다. push는 모두에게 더해지는 빠르기
func spray(kind: String, at: Vector2, count: int, spread := 0.0, push := Vector2.ZERO) -> void:
	var s: Dictionary = Data.SPARKS[kind]
	count = mini(count, mini(Data.SPARKS_MOST - bits.size(), Data.BITS_MOST - Burst.alive))
	for i in maxi(0, count):
		var angle: float = s.aim[0] + randf_range(-s.aim[1], s.aim[1])
		bits.append({"at": at + Vector2.from_angle(randf() * TAU) * spread * sqrt(randf()), "v": Vector2.from_angle(angle) * randf_range(s.speed[0], s.speed[1]) + push,
			"age": -i * 0.018, "size": randf_range(s.size[0], s.size[1]), "turn": randf_range(-0.4, 0.4), "spin": randf_range(-s.spin, s.spin), "sway": randf() * TAU,
			"what": s, "color": Color(s.colors.pick_random()) if s.has("colors") else Color.WHITE})
		Burst.alive += 1
		seen[kind] = seen.get(kind, 0) + 1
	set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		Burst.alive -= bits.size()


func _process(delta: float) -> void:
	var left: Array[Dictionary] = []
	for b in bits:
		b.age += delta
		if b.age > 0.0:
			b.v.y += b.what.pull * delta
			b.at += b.v * delta
		if b.age < b.what.life:
			left.append(b)
	Burst.alive -= bits.size() - left.size()
	bits = left
	queue_redraw()
	if bits.is_empty():
		set_process(false)


func _draw() -> void:
	for b in bits:
		if b.age <= 0.0:
			continue
		var t: float = b.age / b.what.life
		var grow := minf(1.0, t * 6.0) * (1.0 - smoothstep(0.6, 1.0, t) * 0.6)      # 톡 나타나 작아지며 사라진다
		var half: float = b.size * grow / 2.0
		var color: Color = b.color
		color.a *= 1.0 - smoothstep(0.65, 1.0, t)
		draw_set_transform(b.at + Vector2(sin(b.age * 4.0 + b.sway) * b.what.sway, 0), b.turn + b.spin * b.age, Vector2.ONE)
		draw_texture_rect_region(SHEET, Rect2(-half, -half, half * 2.0, half * 2.0), cell(b.what.cell), color)


static func cell(i: int) -> Rect2:
	return Rect2((i % 4) * CELL, (i / 4) * CELL, CELL, CELL)
