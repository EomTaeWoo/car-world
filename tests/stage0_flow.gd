extends Node
## 단계 0 완료 기준을 실제 터치·키 입력으로 확인한다. PASS/FAIL과 종료 코드로 판정한다.

const SaveStore := preload("res://scripts/save_store.gd")
const World := preload("res://data/world_data.gd")
const MAIN := preload("res://scenes/main.tscn")

var main: Node
var failed := 0


func _ready() -> void:
	SaveStore.key = "test-stage0"
	Sound.muted = false                      # 소리 설정은 모든 테스트가 같은 파일을 쓴다
	SaveStore.write("")
	GameState.load_game()
	GameState.finish_intro()             # 시작 의식은 stage1_flow가 확인한다
	main = MAIN.instantiate()
	add_child(main)
	await wait(0.3)

	check(GameState.unlocked == ["garage"] and GameState.coins == 0, "처음에는 정비소마을만 열려 있다")
	for v in World.VILLAGES:
		check(main.screen.icons[v.id].locked == (v.id != "garage"), "%s 자물쇠 표시" % v.name)

	for v in World.VILLAGES.slice(1):
		tap(village_at(v.id))
		await wait(0.2)
		check(main.screen.bubble.visible and main.screen.icons[v.id].rotation != 0.0, "%s: 흔들리며 안내" % v.name)
		await wait(0.8)
		check(not main.in_village() and not main.screen.travelling, "%s: 들어가지 않는다" % v.name)

	tap(village_at("garage"))
	await wait(2.0)
	check(main.in_village() and main.screen.village.id == "garage", "정비소마을을 누르면 마을 화면으로 간다")
	check(main.hud.back.visible, "마을 화면에 뒤로 가기가 있다")
	await wait(0.5)
	check(main.screen.car.frames_seen.size() >= 4, "마을로 들어올 때 바퀴가 돈다")
	await wait(0.8)
	GameState.add_coins(1)
	await wait(0.2)
	check(GameState.coins == 1 and main.hud.coin_label.text == "1", "코인을 받으면 숫자가 오른다")
	tap(center(main.hud.back))
	tap(center(main.hud.back))
	await wait(0.9)
	check(not main.in_village() and not main.hud.back.visible, "뒤로 가기로 월드맵에 돌아온다")

	GameState.unlock("racing")
	GameState.unlock("tuning")
	GameState.add_stickers(3)
	GameState.set_car_color("blue")
	await wait(0.1)
	check(not main.screen.icons.tuning.locked, "해금하면 자물쇠가 바로 풀린다")
	var road := World.route("garage", "tuning")
	for a in World.VILLAGES:
		for b in World.VILLAGES:
			if a.id != b.id:
				var line := World.route(a.id, b.id)
				var ends := line.sample_baked(0.0).distance_to(World.stop(a.id)) + line.sample_baked(line.get_baked_length()).distance_to(World.stop(b.id))
				if ends > 1.0 or line.get_baked_length() < 300.0:
					check(false, "%s → %s 길이 이어지지 않는다" % [a.name, b.name])
	var car: Node2D = main.screen.car
	tap(village_at("tuning"))
	var off_road := 0.0
	var moved := 0.0
	for i in 200:
		await get_tree().process_frame
		if not main.screen.get("travelling") or not is_instance_valid(car) or car.speed == 0.0:
			break
		off_road = maxf(off_road, car.position.distance_to(road.get_closest_point(car.position)))
		moved = maxf(moved, car.position.x)
		if i == 20:
			tap(village_at("garage"))    # 달리는 중에 다른 마을을 눌러도 그대로 간다
	var turned: int = car.frames_seen.size() if is_instance_valid(car) else 0
	check(off_road < 2.0 and moved > 1250.0 and turned >= 3, "자동차가 길을 따라가며 방향을 튼다 (벗어남 %.1fpx)" % off_road)
	await wait(1.6)
	check(main.in_village() and main.screen.village.id == "tuning", "튜닝마을에 도착한다")
	key(KEY_ESCAPE)
	await wait(0.9)
	check(not main.in_village(), "Esc로도 돌아온다")
	check(main.screen.car.position.distance_to(World.stop("tuning")) < 2.0, "다녀온 마을 앞에 서 있다")
	key(KEY_LEFT)
	key(KEY_ENTER)
	await wait(3.2)
	while main.switching:                    # 화면이 다 바뀌어야 버튼이 눌린다
		await get_tree().process_frame
	check(main.in_village() and main.screen.village.id == "racing", "화살표와 Enter로 레이싱마을에 간다")

	tap(center(main.hud.sound))
	await wait(0.1)
	check(Sound.muted, "소리 끄기 버튼")
	key(KEY_M)
	await wait(0.1)
	check(not Sound.muted, "M 키로 다시 켜기")

	GameState.coins = 0
	GameState.stickers = 0
	GameState.unlocked = []
	GameState.car_color = "red"
	GameState.load_game()
	check(GameState.coins == 1 and GameState.stickers == 3 and GameState.car_color == "blue"
		and GameState.unlocked == ["garage", "racing", "tuning"], "다시 불러와도 코인·스티커·해금·색이 그대로다")
	for broken in ["{깨진 저장", "[1,2]", '{"coins":"많이","unlocked":5,"car_color":[1],"stickers":-4}', '{"unlocked":["없는마을"]}']:
		SaveStore.write(broken)
		GameState.load_game()
		check(GameState.coins == 0 and GameState.stickers == 0 and GameState.unlocked == ["garage"]
			and GameState.car_color == "yellow", "깨진 저장도 처음 값으로 시작: %s" % broken)

	SaveStore.write("")
	print("결과: %s" % ("PASS" if failed == 0 else "FAIL %d" % failed))
	get_tree().quit(1 if failed else 0)


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	failed += 0 if ok else 1


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func village_at(id: String) -> Vector2:
	return main.screen.get_global_transform_with_canvas() * World.plot(id)


func center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2.0)


func tap(at: Vector2) -> void:
	at = get_viewport().get_final_transform() * at
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()
