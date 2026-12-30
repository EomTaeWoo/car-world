extends Node
## 단계별 확인 스크립트가 함께 쓰는 도우미: 실제 터치·키 입력, 기다리기, 판정, 화면 저장.
## OUT_DIR을 주면 화면마다 <prefix>_*.png를 남긴다(화면이 있을 때만).
## 그때는 화면을 저장할 때만 그려서 빨리 끝난다. 시간이 실제보다 빨리 흐르므로 --fixed-fps 60이 꼭 필요하고,
## GPU 파티클을 쓰게 되면 이 방식은 빼야 한다.

const SaveStore := preload("res://scripts/save_store.gd")
const World := preload("res://data/world_data.gd")
const Data := preload("res://data/mission_data.gd")
const MAIN := preload("res://scenes/main.tscn")

var main: Node
var failed := 0
var prefix := "st"


func start() -> void:
	RenderingServer.render_loop_enabled = not shooting()
	if main:
		main.queue_free()
		await wait(0.1)
	main = MAIN.instantiate()
	add_child(main)
	await wait(0.2)


func enter(id: String) -> void:
	tap(center(main.screen.cards[id]))
	await until(func() -> bool: return main.place == "mission" and not main.switching, 3.0)


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	failed += 0 if ok else 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func until(done: Callable, limit: float) -> void:
	var left := limit
	while not done.call():
		left -= get_process_delta_time()
		if left < 0.0:
			check(false, "시간 안에 되지 않았다 (%s줄)" % get_stack()[1].line if get_stack().size() > 1 else "시간 안에 되지 않았다")
			return
		await get_tree().process_frame


func center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2.0)


func touch(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = get_viewport().get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func tap(at: Vector2) -> void:
	touch(at, true)
	touch(at, false)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func drag(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = get_viewport().get_final_transform() * at
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func shot(title: String) -> void:
	if not shooting():
		return
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [OS.get_environment("OUT_DIR"), prefix, title])
	RenderingServer.render_loop_enabled = false


func shooting() -> bool:
	return OS.has_environment("OUT_DIR") and DisplayServer.get_name() != "headless"


func press(code: Key) -> void:
	key(code, true)
	key(code, false)


## 월드맵에서 마을을 눌러 들어간다
func visit(id: String) -> void:
	tap(main.screen.get_global_transform_with_canvas() * World.plot(id))
	await until(func() -> bool: return main.in_village() and not main.switching, 8.0)
	await wait(1.6)


## 정비소마을 미션을 단계마다 실제로 눌러 진행한다. stop 단계가 되면 하지 않고 돌아온다
func play_steps(stop := "") -> void:
	var m: Node2D = main.screen
	var origin := m.get_global_transform_with_canvas()
	while not m.done:
		await until(func() -> bool: return m.done or not m.busy, 9.0)
		if m.done or m.now().id == stop:
			return
		match m.now().id:
			"new":
				for b: Button in m.choices.duplicate():
					if b.get_meta("shape") == m.target:
						tap(center(b))
			"fill":
				touch(origin * m.spot(), true)
				await until(func() -> bool: return m.level >= 1.0, Data.FUEL_TIME + 0.5)
				touch(origin * m.spot(), false)
			"brush":
				await rub(m)
			_:
				tap(origin * m.spot())
		await get_tree().process_frame


## 때를 손가락으로 문질러 지운다. until_left개가 남으면 멈춘다
func rub(m: Node2D, until_left := 0) -> void:
	var origin := m.get_global_transform_with_canvas()
	touch(origin * m.STOP, true)
	for i in m.DIRT.size() - until_left:
		for k in 14:
			drag(origin * (m.STOP + m._spots[i] + Vector2(70 if k % 2 else -70, 0)))
			await get_tree().process_frame
	touch(origin * m.STOP, false)


func finish_test() -> void:
	check(Sound.unspoken.is_empty(), "말풍선 문장마다 음성이 있다 %s" % str(Sound.unspoken))
	SaveStore.write("")
	print("결과: %s" % ("PASS" if failed == 0 else "FAIL %d" % failed))
	get_tree().quit(1 if failed else 0)
