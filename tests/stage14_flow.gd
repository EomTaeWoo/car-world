extends "res://tests/flow_helper.gd"
## v1.7 완료 기준: 앞유리의 눈과 범퍼의 입(표정, 시선, 눈 깜박임, 말하는 입, 몸짓, 차종별 성격)과
## 실제 장소에서 실제 순서대로 하는 미션(주유, 바퀴, 세차), 레이싱·튜닝·극장·공부마을의 새 소품.

const Car := preload("res://scripts/car.gd")
const NpcCar := preload("res://scripts/npc_car.gd")
const Face := preload("res://scripts/car_face.gd")
const Cars := preload("res://data/car_data.gd")
const Iso := preload("res://scripts/iso.gd")
const CAST: Array[String] = ["guide", "friend_bus", "friend_fire", "friend_police", "friend_baby"]
const SAVE := '{"version":1,"coins":90,"stickers":8,"unlocked":["garage","racing","tuning","cinema","study"],"car":"basic","garage":{"basic":{"color":"red"}},"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash"],"trophies":[],"stories":["garage","racing","tuning","cinema","study"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st14"
	SaveStore.key = "test-stage14"
	SaveStore.write(SAVE)
	GameState.load_game()
	places()
	await alive()
	await start()
	await fuel()
	await tire()
	await wash()
	await race()
	await tuning()
	await cinema()
	await study()
	finish_test()


## 그림 한 칸에서 마스크의 색(1 초록: 눈 자리, 2 파랑: 입 자리)이 차지하는 점의 수와 평균 높이(0 위 ~ 1 아래)
func patch(mask: Image, cell: Rect2i, channel: int) -> Vector2:
	var count := 0
	var high := 0.0
	for y in range(cell.position.y, cell.end.y, 6):
		for x in range(cell.position.x, cell.end.x, 6):
			if mask.get_pixel(x, y)[channel] > 0.5:
				count += 1
				high += float(y - cell.position.y) / cell.size.y
	return Vector2(count, high / maxi(count, 1))


## 눈은 앞유리, 입은 앞 범퍼 위 그릴에 있다. 뒷모습에는 얼굴이 없다
func places() -> void:
	var wrong: Array[String] = []
	for who: String in ["car", "truck", "bus", "police", "fire", "sports", "camper"] + CAST:
		var shape: Dictionary = Face.SHAPES.data["basic" if who == "car" else who]
		if shape.eyes[1] - shape.mouth[1] < 0.4 or shape.eyes[1] < shape.cheek[2] + 0.3:
			wrong.append(who + " 높이")
		var front: Image = load("res://assets/sprites/%s_big_mask.webp" % who).get_image()
		var eyes := patch(front, Rect2i(0, 0, 640, 640), 1)
		var mouth := patch(front, Rect2i(0, 0, 640, 640), 2)
		if eyes.x < 60 or mouth.x < 25 or eyes.y > mouth.y - 0.08:
			wrong.append("%s 앞 %s %s" % [who, eyes, mouth])
		var turned: Image = load("res://assets/sprites/%s_dir_mask.webp" % who).get_image()
		if patch(turned, Rect2i(0, 0, 480, 480), 1).x < 80 or patch(turned, Rect2i(1440, 0, 480, 480), 2).x > 4:
			wrong.append(who + " 방향")
	check(wrong.is_empty(), "자동차 7종과 등장인물 5명: 눈은 앞유리, 입은 그릴에 있다 %s" % str(wrong))
	var tempers := {}
	for id: String in ["truck", "sports", "bus", "fire", "police"]:
		var k: Dictionary = Face.Data.kind(id)
		tempers["%s %s %s %s %s" % [k.lid, k.slant, k.body, k.calm, k.thick]] = true
	var kind := func(id: String) -> Dictionary: return Face.Data.kind(id)
	check(tempers.size() == 5 and kind.call("truck").thick > kind.call("police").thick and kind.call("sports")["raise"] > 0.0 and kind.call("bus").calm > 1.5
		and kind.call("fire").body > 1.0 and kind.call("police").eye > 1.0, "차종마다 성격이 다르다: 듬직한 트럭, 자신감 스포츠카, 느긋한 버스, 씩씩한 소방차, 또렷한 경찰차")


func alive() -> void:
	var car := Car.new(true)
	car.position = Vector2(700, 600)
	add_child(car)
	var npc := NpcCar.new("friend_bus", Vector2(1300, 600), 0.8)
	add_child(npc)
	var blinked := false
	var looked := {}
	for i in 3000:                       # 언제 어디를 볼지는 무작위라, 다 볼 때까지 넉넉히 기다린다
		if blinked and looked.size() >= 4:
			break
		await get_tree().process_frame
		blinked = blinked or car.face.blink > 0.9
		looked[Vector2i((car.face.gaze * 4.0).round())] = true
	check(blinked and looked.size() >= 4, "눈을 깜박이고 여기저기를 본다(%d곳)" % looked.size())
	tap(Vector2(200, 600))
	await wait(0.5)
	var left: float = car.face.gaze.x
	tap(Vector2(1800, 600))
	await wait(0.5)
	check(left < -0.4 and car.face.gaze.x > 0.4 and npc.face.gaze.x > 0.4, "아이가 누른 곳을 바라본다")
	var faces := {}
	for mood in ["", "happy", "wow"]:
		car._happy = 0.0
		car._wow = 0.0
		if mood == "happy":
			car.smile(2.0)
		elif mood == "wow":
			car.surprise(2.0)
		await wait(0.8)
		faces[mood] = car.face.now.duplicate()
	check(faces.happy.cheek > 0.4 and faces.happy.open > faces[""].open + 0.3 and faces.wow["round"] > 0.9 and faces.wow.eye > 1.05 and faces.wow.pupil < 0.85,
		"표정: 웃으면 눈이 초승달, 놀라면 눈이 커지고 입이 동그래진다")
	car._wow = 0.0
	await wait(0.6)
	Sound.speak("하나")
	var lips := {}
	var mine := false
	var other := false
	for i in 30:
		await get_tree().process_frame
		lips[snappedf(car.face.sent("lips").y, 0.1)] = true
		mine = mine or car.face.talking
		other = other or npc.face.talking
	check(mine and not other and lips.size() >= 4, "말하는 자동차만 입 모양이 바뀐다(%d가지)" % lips.size())
	Sound._speaker.stop()
	await wait(0.2)
	check(not car.face.talking, "말이 끝나면 입도 멈춘다")
	var bend := 0.0
	var perk := 0.0
	car.drive_to(1200.0, 0.6)
	for i in 80:
		await get_tree().process_frame
		bend = maxf(bend, absf(car.face.antenna))
	car.smile(0.6)
	for i in 30:
		await get_tree().process_frame
		perk = maxf(perk, car.face.ears)
	check(bend > 0.03 and perk > 0.6, "몸짓: 달리고 멈추면 안테나가 휘고(%.2f), 기쁘면 옆거울이 쫑긋한다" % bend)
	car.heading = Iso.toward(4)
	car.face_us()
	await get_tree().process_frame
	await get_tree().process_frame
	check(car.steer != 0.0 and car._sprite.frame >= Car.STEER_LEFT, "돌아서면 앞바퀴를 꺾는다")
	car.free()
	npc.free()


func go(village: String, id := "") -> Node2D:
	if main.place == "mission" and main.screen.done:
		await until(func() -> bool: return main.place != "mission", 9.0)
	await until(func() -> bool: return not main.switching, 2.0)
	main.go_village(village)
	await until(func() -> bool: return main.in_village() and not main.switching and main.village_id == village, 4.0)
	if id != "":
		tap(center(main.screen.cards[id]))
		await until(func() -> bool: return not main.in_village() and not main.switching, 4.0)
	return main.screen


func backdrop(m: Node2D) -> String:
	return (m.get_child(0) as Sprite2D).texture.resource_path.get_file()


func fuel() -> void:
	var m: Node2D = await go("garage", "fuel")
	var origin := m.get_global_transform_with_canvas()
	await until(func() -> bool: return not m.busy, 4.0)
	check(backdrop(m) == "gas.webp" and m.engine and m.steps.size() == 8, "주유: 주유소에 시동이 걸린 채 선다")
	check(not main.veil.visible, "화면을 바꾸지 않을 때는 가림막을 그리지 않는다")
	await shot("fuel_key")
	tap(origin * m._pump(Vector3(0, -0.46, 2.0)))      # 순서와 다른 곳
	await wait(0.3)
	check(m.step == 0 and m.strayed == 1 and m.bubble.visible and m.bubble.text == "먼저 시동을 꺼요!" and GameState.coins == 90, "순서가 틀려도 벌칙 없이 할 일을 다시 알려 준다")
	await play_steps("nozzle")
	check(not m.engine and m.opened > 0.95, "주유: 시동을 끄고 뚜껑을 열었다")
	await shot("fuel_open")
	await play_steps("fill")
	await shot("fuel_nozzle")
	touch(origin * m.spot(), true)
	await wait(1.5)
	var half := int(m.level * Data.FUEL_LITERS)
	await shot("fuel_fill")
	await until(func() -> bool: return m.level >= 1.0, 3.0)
	await wait(0.2)
	var clicked: int = Sound.layered.get("click", 0)
	check(half > 5 and half < Data.FUEL_LITERS and not m._holding and clicked >= 2, "주유: 숫자가 올라가고(%d), 가득 차면 누르고 있어도 딸깍 멈춘다" % half)
	touch(origin * m.spot(), false)
	await play_steps("bye")
	check(m.opened == 0.0 and m._nozzle.position.distance_to(m._pump(Vector3(-0.84, -0.12, 1.42))) < 30.0, "주유: 뚜껑을 닫고 주유선이 주유기에 걸렸다")
	await shot("fuel_done")
	await play_steps()
	check(m.order == ["key", "open", "nozzle", "fill", "out", "close", "hang", "bye"], "주유: 실제 순서대로 8단계 %s" % str(m.order))


func tire() -> void:
	var m: Node2D = await go("garage", "tire")
	await until(func() -> bool: return not m.busy, 4.0)
	check(backdrop(m) == "room.webp" and m.up == 0.0, "바퀴: 정비소 리프트에 오른다")
	await play_steps("loosen")
	check(m.up == Data.LIFT_HEIGHT, "바퀴: 리프트가 올라간다")
	await wait(0.4)
	tap(m.get_global_transform_with_canvas() * m.spot())
	await until(func() -> bool: return not m.busy, 2.0)
	await shot("tire_loosen")
	await play_steps("off")
	check(m.bolts.max() == 0.0 and not m._car.bare, "바퀴: 볼트 네 개를 풀었다")
	await play_steps("new")
	check(m._car.bare and m._old.visible and m._old.position.distance_to(m.ASIDE) < 2.0, "바퀴: 헌 타이어를 빼서 옆에 굴려 놓았다")
	await shot("tire_new")
	await play_steps("tighten")
	tap(m.get_global_transform_with_canvas() * m.spot())
	await until(func() -> bool: return not m.busy, 2.0)
	await shot("tire_tighten")
	await play_steps("down")
	check(m.tightened == Data.BOLT_CROSS and not m._car.bare and m.bolts.min() == 1.0, "바퀴: 새 타이어의 볼트를 십자 순서로 조였다")
	await play_steps("shelf")
	check(m.up == 0.0, "바퀴: 리프트가 내려와 통통 확인한다")
	await play_steps()
	check(m._old.position.distance_to(m.SHELF) < 2.0 and m.order == ["up", "loosen", "off", "new", "tighten", "down", "shelf"], "바퀴: 헌 타이어를 선반에 정리하며 끝난다")
	await shot("tire_done")


func wash() -> void:
	var m: Node2D = await go("garage", "wash")
	await until(func() -> bool: return not m.busy, 4.0)
	check(backdrop(m) == "carwash.webp" and m._car.position.y < m.STOP.y, "세차: 세차기 앞에 선다")
	await shot("wash_enter")
	await play_steps("foam")
	check(m._car.position.distance_to(m.STOP) < 2.0, "세차: 문을 지나 들어간다")
	var origin := m.get_global_transform_with_canvas()
	tap(origin * m.spot())
	await wait(0.9)
	check(m.blowing == "foam" and m.foam.size() > 5 and m.arch < m.REST, "세차: 세차기가 훑으며 거품을 뿌린다")
	await shot("wash_foam")
	await play_steps("brush")
	await rub(m, 4)
	await shot("wash_brush")
	await play_steps("rinse")
	tap(origin * m.spot())
	await wait(0.9)
	check(m.blowing == "water", "세차: 물로 헹군다")
	await shot("wash_rinse")
	await play_steps("dry")
	check(m.foam.is_empty(), "세차: 거품이 씻겨 내려갔다")
	tap(origin * m.spot())
	await wait(0.9)
	await shot("wash_dry")
	await play_steps()
	check(m.order == ["enter", "foam", "brush", "rinse", "dry", "shine"] and m._car.position.x > m.STOP.x + 100.0, "세차: 말리고 반짝이며 나온다")
	await shot("wash_done")


func race() -> void:
	var m: Node2D = await go("racing", "run")
	var lamps: Array[String] = []
	while not m.started:
		if lamps.is_empty() or lamps[-1] != m.light:
			lamps.append(m.light)
			if m.light == "yellow":
				await shot("race_grid")
		await get_tree().process_frame
	lamps.append(m.light)
	check(lamps == ["red", "yellow", "green"] and m.road.gates[0].visible, "레이싱: 출발 아치 앞에서 신호등이 빨강, 노랑, 초록으로 바뀐다")
	await until(func() -> bool: return m.finished, 70.0)
	await until(func() -> bool: return m.podium != null, 6.0)
	await until(func() -> bool: return m.car.mood() == "happy" and m.car.z_index == 7 and m.car._lift > 0.0, 4.0)
	await wait(1.0)
	var team: Array = [m.car] + m.friends
	check(team.all(func(c: Node2D) -> bool: return absf(c.position.y - (m.PODIUM_AT.y - 100.0)) < 60.0) and absf(m.car.position.x - m.PODIUM_AT.x) < 2.0
		and m.friends[0].position.x < m.PODIUM_AT.x - 200.0 and m.friends[1].position.x > m.PODIUM_AT.x + 200.0, "레이싱: 모두 함께 시상대에 오르고 내가 가운데 선다")
	await shot("race_podium")


func tuning() -> void:
	var s: Node2D = await go("tuning", "dress")
	await wait(0.5)
	check(backdrop(s) == "showroom.webp" and s.table != null, "튜닝: 전시장의 회전 플랫폼에 선다")
	s.choose("blue")
	var ways := {}
	for i in 100:
		await get_tree().process_frame
		ways[Iso.facing(s.car.heading)] = true
		if i == 20:
			await shot("showroom_turn")
	check(ways.size() == 8 and not s.table.spinning and s.table.turns == 1, "튜닝: 색을 바꾸면 한 바퀴 돌며 모든 면을 보여 준다")
	await wait(0.6)
	await shot("showroom")


func cinema() -> void:
	var s: Node2D = await go("cinema", "snack")
	await wait(1.0)
	await shot("snack")
	s = await go("cinema", "movie")
	check(s.curtain < 0.1, "극장: 커튼이 닫힌 채 시작한다")
	await until(func() -> bool: return s.curtain > 0.4, 3.0)
	await shot("curtain")
	await wait(1.4)
	check(s.curtain == 1.0 and Sound.spoken == "영화가 시작돼요!", "극장: 커튼이 열리고 영화가 시작된다")
	await shot("movie")


func study() -> void:
	var s: Node2D = await go("study", "sign")
	await wait(0.8)
	check(backdrop(s) == "classroom.webp", "공부: 책상과 신호등·표지판 모형이 있는 교실")
	await shot("study")
