extends "res://tests/flow_helper.gd"
## 단계 3 완료 기준을 실제 터치·키 입력으로 확인한다: 자동차 사기, 코인 부족 안내, 꾸미기, 골라 타기, 자동차극장 해금.
## 단계 2까지 마친 저장(차고 항목이 없던 때의 것)에서 시작한다.

const Cars := preload("res://data/car_data.gd")
const STAGE2_SAVE := '{"version":1,"coins":8,"stickers":5,"unlocked":["garage","racing","tuning"],"car_color":"blue","intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash","racing/run","racing/signal"],"trophies":["trophy_run","trophy_signal"],"to_celebrate":""}'


func _ready() -> void:
	prefix = "st3"
	SaveStore.key = "test-stage3"
	prices()
	SaveStore.write(STAGE2_SAVE)
	GameState.load_game()
	await start()
	check(GameState.car == "basic" and GameState.car_color == "blue" and GameState.garage.size() == 1 and GameState.trophies.size() == 2, "단계 2의 저장에서 이어진다(타던 색 그대로)")
	await visit("tuning")
	check(main.screen.cards.keys() == ["shop", "dress", "mine"] and main.screen.bubble.visible, "튜닝마을: 가게 카드 3장과 안내자 말풍선")
	await shot("village")
	await short()
	await buy()
	await opened()
	await dress()
	await mine()
	await second()
	await saves()
	finish_test()


## 값이 미션 보상에 맞는지
func prices() -> void:
	var sold := Cars.CARS.filter(func(c: Dictionary) -> bool: return c.price > 0)
	var first := 0
	for village: String in Data.MISSIONS:
		first += Data.of(village).size() * Data.FIRST_COINS
	check(sold.size() >= 6 and sold.all(func(c: Dictionary) -> bool: return Cars.SHAPES.data.has(c.id)), "파는 자동차가 6대 이상이다 (%d대)" % sold.size())
	check(sold.map(func(c: Dictionary) -> int: return c.price).min() <= first / 2, "미션을 처음 한 번씩 깬 코인(%d개)의 절반이면 첫 자동차를 산다" % first)


func short() -> void:
	await enter("shop")
	var m: Node2D = main.screen
	check(m.cards.size() == 6 and m.cards.truck.price == 10, "상점: 자동차 6대와 값이 보인다")
	await wait(0.5)
	await shot("shop")
	tap(center(m.cards.sports))
	await wait(0.3)
	check(m.car.shown().car == "sports" and m.buy_button.visible and m.buy_button.price == 30 and GameState.garage.size() == 1, "상점: 카드를 누르면 사지 않고 먼저 보여 준다")
	tap(center(m.cards.truck))
	await wait(0.3)
	tap(center(m.buy_button))
	await wait(0.5)
	check(GameState.coins == 8 and not GameState.owns_car("truck") and not GameState.is_unlocked("cinema"), "코인이 모자라면 살 수 없고 코인도 그대로다")
	check(m.bubble.visible and m.bubble.pictures.size() == 2 and m.earn_button.visible, "모자란다는 그림 안내와 미션으로 가는 버튼이 나온다")
	await shot("short")
	tap(center(m.earn_button))
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	check(main.village_id == "racing" and GameState.current_village == "racing", "버튼을 누르면 미션이 있는 마을로 간다")
	await wait(1.6)


func buy() -> void:
	GameState.add_coins(17)              # 미션을 더 해서 25개가 됐다
	back()
	await wait(0.9)
	await visit("tuning")
	await enter("shop")
	var m: Node2D = main.screen
	tap(center(m.cards.truck))
	await wait(0.3)
	tap(center(m.buy_button))
	tap(center(m.buy_button))            # 두 번 눌러도 한 번만 산다
	check(GameState.coins == 15 and GameState.garage.keys() == ["basic", "truck"] and GameState.car == "truck", "트럭을 사면 코인 10개가 나가고 바로 탄다")
	await wait(0.6)
	check(main.hud.coin_label.text == "15", "코인 표시도 줄어든다")
	await shot("pay")
	await wait(3.4)
	check(m.home.position.y > 0.0 and m.bubble.visible, "자동차가 차고에 들어간다")
	await shot("parked")
	await until(func() -> bool: return main.place == "map" and not main.switching, 5.0)


func opened() -> void:
	check(GameState.is_unlocked("cinema") and not GameState.is_unlocked("study"), "자동차를 사면 자동차극장만 열린다")
	check(main.screen.icons.cinema.locked, "월드맵에서 자물쇠가 풀리는 연출을 한다")
	check(main.screen.car.shown().car == "truck" and "truck_map" in sprite(main.screen.car).texture.resource_path, "월드맵 캐릭터가 트럭으로 바뀐다")
	await until(func() -> bool: return not main.screen.icons.cinema.locked, 5.0)
	await wait(0.5)
	check(main.screen.bubble.visible and GameState.to_celebrate == "", "축하 연출은 한 번만 한다")
	await shot("opened")


func dress() -> void:
	await visit("tuning")
	check("truck_big" in sprite(main.screen.car).texture.resource_path, "마을 캐릭터도 트럭이다")
	await enter("dress")
	var m: Node2D = main.screen
	check(m.cards.size() == 9 and GameState.look().color == "yellow", "꾸미기: 색 9가지")
	tap(center(m.cards.red))
	await wait(0.3)
	check(GameState.look().color == "red" and GameState.coins == 15 and not m.buy_button.visible, "가진 색은 바로 바뀐다")
	tap(center(m.cards.mint))
	await wait(0.4)
	check(m.car.shown().color == "mint" and GameState.look().color == "red" and m.buy_button.price == 3, "사지 않은 색은 먼저 입혀 본다")
	await shot("dress_color")
	tap(center(m.tabs.sticker))
	await wait(0.3)
	check(m.car.shown().color == "red" and m.cards.size() == 8 and not m.buy_button.visible, "사지 않고 넘어가면 원래 색으로 돌아온다")
	tap(center(m.cards.heart))
	await wait(0.3)
	check(GameState.look().sticker == "heart" and GameState.coins == 15, "하트 스티커를 붙인다")
	tap(center(m.tabs.wheel))
	await wait(0.3)
	tap(center(m.cards.flower))
	await wait(0.3)
	tap(center(m.buy_button))
	tap(center(m.buy_button))
	await wait(0.2)
	check(GameState.look().wheel == "flower" and GameState.coins == 11 and GameState.items == ["wheel/flower"], "꽃 바퀴를 코인 4개로 사서 끼운다")
	await wait(1.2)
	await shot("dress_wheel")
	GameState.add_coins(-10)
	tap(center(m.cards.star))
	await wait(0.3)
	tap(center(m.buy_button))
	await wait(0.3)
	check(GameState.coins == 1 and GameState.look().wheel == "flower" and m.earn_button.visible, "꾸미기도 코인이 모자라면 살 수 없고 안내가 나온다")
	back()
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	await wait(1.4)
	check(main.screen.car.shown() == {"color": "red", "sticker": "heart", "wheel": "flower", "car": "truck"}, "꾸민 모습이 마을 캐릭터에 보인다")
	await shot("dressed")


func mine() -> void:
	await enter("mine")
	var m: Node2D = main.screen
	check(m.cards.size() == 7, "내 차고: 자동차 목록이 보인다")
	await wait(0.4)
	await shot("mine")
	tap(center(m.cards.camper))
	await wait(0.4)
	check(GameState.car == "truck" and m.bubble.visible, "없는 자동차는 탈 수 없고 상점을 알려 준다")
	tap(center(m.cards.basic))
	await wait(0.4)
	check(GameState.car == "basic" and m.car.shown().car == "basic" and GameState.car_color == "blue", "승용차로 갈아탄다(자동차마다 꾸민 모습이 따로다)")
	back()
	await wait(0.9)
	back()
	await wait(0.9)
	check(main.place == "map" and main.screen.car.shown().car == "basic", "골라 탄 자동차가 월드맵에 보인다")
	await visit("tuning")
	main.screen.cards.mine.grab_focus()
	press(KEY_ENTER)
	await until(func() -> bool: return main.place == "mission" and not main.switching, 3.0)
	main.screen.cards.truck.grab_focus()
	press(KEY_ENTER)
	await wait(0.2)
	check(GameState.car == "truck", "키보드로도 고른다")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)
	await wait(1.4)


## 두 번째부터는 해금 없이 상점에 남는다. 연출 도중에 나가도 산 것은 남는다.
func second() -> void:
	GameState.add_coins(89)
	await enter("shop")
	var m: Node2D = main.screen
	tap(center(m.cards.camper))
	await wait(0.3)
	tap(center(m.buy_button))
	await until(func() -> bool: return m.busy, 1.0)
	await until(func() -> bool: return not m.busy, 9.0)
	check(main.place == "mission" and main.screen == m and GameState.car == "camper" and GameState.coins == 55, "다음 자동차도 산다")
	tap(center(m.cards.sports))
	await wait(0.3)
	tap(center(m.buy_button))
	await wait(0.2)
	back()
	await wait(1.0)
	check(main.in_village() and GameState.owns_car("sports") and GameState.coins == 25, "연출 도중에 나가도 산 자동차는 남는다")
	await wait(1.2)
	# 모든 종류가 월드맵과 마을에서 제대로 그려지는지 남긴다
	for id: String in ["bus", "police", "fire"]:
		GameState.add_coins(50)
		GameState.buy_car(id)
		GameState.dress("sticker", "star")
		GameState.garage[id].wheel = "circle"
		GameState.ride(id)
		await wait(0.2)
		await shot("village_%s" % id)
	GameState.ride("truck")


func saves() -> void:
	var before := SaveStore.read()
	var coins := GameState.coins
	GameState.garage = {"basic": Cars.PLAIN.duplicate()}
	GameState.car = "basic"
	GameState.items = []
	GameState.load_game()
	check(GameState.look() == {"color": "red", "sticker": "heart", "wheel": "flower", "car": "truck"} and GameState.garage.size() == 7
		and GameState.look("basic").color == "blue" and GameState.items == ["wheel/flower"] and GameState.coins == coins and GameState.is_unlocked("cinema"), "다시 켜도 자동차·꾸미기·고른 자동차가 남아 있다")
	GameState.ride("truck")
	check(SaveStore.read() == before, "불러왔다 다시 저장해도 같다")
	SaveStore.write('{"coins":2,"car":"rocket","garage":{"truck":{"color":"mint","sticker":7,"wheel":"star"},"rocket":{},"bus":3},"items":["wheel/star","sticker/없는것",4]}')
	GameState.load_game()
	check(GameState.garage.keys() == ["basic", "truck"] and GameState.car == "basic" and GameState.items == ["wheel/star"]
		and GameState.look("truck") == {"color": "yellow", "sticker": "none", "wheel": "star", "car": "truck"}, "깨진 차고 저장은 그 항목만 처음 값으로 둔다")


func back() -> void:
	tap(center(main.hud.back))


func sprite(car: Node2D) -> Sprite2D:
	return car.get_children().filter(func(n: Node) -> bool: return n is Sprite2D)[0]
