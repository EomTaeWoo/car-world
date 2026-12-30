extends Node2D
## 물보라: 자동차가 웅덩이를 지나면 양옆으로 물이 튀고, 비 오는 날 달리면 바퀴에서 물방울이 튄다. 자동차보다 앞에 그린다.
## 물방울은 한꺼번에 MOST개까지만 있다.

const Data := preload("res://data/light_data.gd")
const Glow := preload("res://scripts/glow.gd")
const Puddles := preload("res://scripts/puddles.gd")
const MOST: int = Data.SPLASH_MOST
const PULL := 1500.0                     # 떨어지는 빠르기

var puddles: Puddles
var drops: Array[Dictionary] = []

var _last := {}
var _next := {}


func _init(water: Puddles) -> void:
	puddles = water


func _process(delta: float) -> void:
	var busy := not drops.is_empty()
	for d in drops:
		d.rise -= PULL * delta
		d.up += d.rise * delta
		d.at += d.way * delta
	drops = drops.filter(func(d: Dictionary) -> bool: return d.up > 0.0)
	for car: Node in puddles.stage.get_children():
		if not car.has_method("cheer"):
			continue
		var from: Vector2 = _last.get(car, car.position)
		_last[car] = car.position
		var speed := from.distance_to(car.position) / maxf(delta, 0.001)
		_next[car] = _next.get(car, 0.0) - delta
		if speed < 60.0 or speed > 4000.0 or _next[car] > 0.0:
			continue
		var wet := puddles.is_wet(car.position)
		if wet:
			_next[car] = 0.05
			for side: float in [-1.0, 1.0]:
				_throw(car, side, randf_range(330.0, 560.0), randf_range(9.0, 17.0))
		elif puddles.raining:
			_next[car] = 0.13
			_throw(car, [-1.0, 1.0].pick_random(), randf_range(190.0, 300.0), randf_range(6.0, 10.0))
	if busy or not drops.is_empty():
		queue_redraw()


func _throw(car: Node2D, side: float, rise: float, size: float) -> void:
	if drops.size() < MOST:
		drops.append({"at": car.position + Vector2(side * randf_range(70.0, 120.0) * car.scale.x / 0.7, randf_range(-26.0, 26.0)),
			"way": Vector2(side * randf_range(60.0, 210.0), randf_range(-30.0, 40.0)), "up": 6.0, "rise": rise, "size": size})


func _draw() -> void:
	for d in drops:
		var at: Vector2 = d.at - Vector2(0, d.up)
		Glow.dot(self, at, d.size, Color(0.5, 0.8, 1.0, 0.85))
		Glow.dot(self, at - Vector2(d.size, d.size) * 0.25, d.size * 0.5, Color(1, 1, 1, 0.95))
