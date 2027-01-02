extends Node
## 실행 씬. 시작 의식·월드맵·마을·미션 화면을 갈아 끼우고, 미션 보상을 준다.
## 화면비가 달라도 1920x1080 내용을 가운데 둔다.

const World := preload("res://data/world_data.gd")
const Missions := preload("res://data/mission_data.gd")
const Cars := preload("res://data/car_data.gd")
const Snacks := preload("res://data/snack_data.gd")
const Races := preload("res://data/race_data.gd")
const Flyer := preload("res://scripts/flyer.gd")
const Burst := preload("res://scripts/burst.gd")
const Finale := preload("res://scripts/finale.gd")
const Movie := preload("res://scripts/movie.gd")
const Street := preload("res://scripts/street.gd")
const CardAlbum := preload("res://scripts/card_album.gd")
const CardToast := preload("res://scripts/card_toast.gd")
const Parents := preload("res://scripts/parents.gd")
const Intro := preload("res://scripts/intro.gd")
const MAP := preload("res://scenes/world_map.tscn")
const VILLAGE := preload("res://scenes/village.tscn")
const COIN := preload("res://assets/sprites/coin.svg")
const STAR := preload("res://assets/sprites/star.svg")
const FADE := 0.25

var place := ""                          # intro / map / village / mission(미션과 튜닝마을·자동차극장의 놀 곳) / street(산책길) / finale
var screen: Node2D                       # 지금 화면
var village_id := ""                     # 지금 있는 마을
var switching := false
var album: CardAlbum                     # 업적 카드 화면
var toasts: Array[String] = []           # 아직 보여 주지 않은 새 카드
var parents: Parents                     # 부모님 설정 창

@onready var hud: Control = $HUD/Bar
@onready var veil: ColorRect = $Cover/Veil


func _ready() -> void:
	hud.back_pressed.connect(go_back)
	hud.parents_opened.connect(_open_parents)
	hud.cards_opened.connect(_open_cards)
	GameState.card_earned.connect(func(id: String) -> void:
		toasts.append(id)
		if toasts.size() == 1:
			_toast())
	get_viewport().size_changed.connect(_fit)
	if GameState.intro_done and GameState.finale_waiting():
		_show("finale", _make_finale())     # 축하를 보기 전에 껐다
	elif GameState.intro_done:
		_show("map", _make_map())
	else:
		_show("intro", _make_intro())


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.physical_keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
		go_back()


## 안드로이드의 뒤로 가기 단추. 더 돌아갈 곳이 없으면 앱을 닫는다(저장은 그때그때 해 두었다)
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if at_home():
			get_tree().quit()
		else:
			go_back()


## 더 돌아갈 곳이 없는 화면인지
func at_home() -> bool:
	return place in ["map", "intro"] and not switching and not is_instance_valid(parents) and not is_instance_valid(album)


func in_village() -> bool:
	return place == "village"


func go_back() -> void:
	if is_instance_valid(parents):
		parents.queue_free()
		return
	if is_instance_valid(album):
		album.queue_free()
		return
	if in_village() and is_instance_valid(screen.get("album")):      # 레이싱 스티커 도감만 닫는다
		screen.album.close()
		return
	if in_village() and is_instance_valid(screen.get("ranks")):      # 시간 랭킹만 닫는다
		screen.ranks.close()
		return
	match place:
		"mission", "street":
			go_village(village_id)
		"village", "finale":
			go_map()


## 월드맵으로. 마을 5개를 막 다 했으면 축하부터 한다.
func go_map() -> void:
	if GameState.finale_waiting():
		_switch("finale", _make_finale)
	else:
		_switch("map", _make_map)


func go_village(id: String) -> void:
	_switch("village", _make_village.bind(id))


func go_mission(id: String) -> void:
	_switch("mission", _make_mission.bind(id))


func go_street() -> void:
	_switch("street", _make_street)


func _open_cards() -> void:
	if is_instance_valid(album) or is_instance_valid(parents) or switching or place not in ["map", "village", "street"]:
		return
	album = CardAlbum.new()
	$HUD.add_child(album)


## 새 카드를 하나씩 차례로 보여 준다
func _toast() -> void:
	var toast := CardToast.new(toasts[0], hud.cards_target(), get_viewport().get_visible_rect().size.x)
	toast.tree_exited.connect(func() -> void:
		if not is_inside_tree():
			return
		toasts.pop_front()
		if not toasts.is_empty():
			_toast.call_deferred())
	$HUD.add_child(toast)


func _open_parents() -> void:
	if is_instance_valid(parents) or is_instance_valid(album) or switching or place != "map":
		return
	parents = Parents.new()
	parents.reset_chosen.connect(func() -> void:
		parents.queue_free()
		GameState.reset()
		_switch("intro", _make_intro))
	$HUD.add_child(parents)


func _make_intro() -> Node2D:
	var intro := Intro.new()
	intro.finished.connect(go_map)
	return intro


func _make_map() -> Node2D:
	var map := MAP.instantiate()
	map.arrived.connect(go_village)
	return map


func _make_finale() -> Node2D:
	var finale := Finale.new()
	finale.finished.connect(go_map)
	return finale


func _make_village(id: String) -> Node2D:
	village_id = id
	var v := VILLAGE.instantiate()
	v.village = World.village(id)
	v.mission_chosen.connect(go_mission)
	v.street_chosen.connect(go_street)
	return v


func _make_street() -> Node2D:
	var street := Street.new(village_id)
	street.earned.connect(func(coins: int, at: Vector2) -> void:
		hud.expect(coins, 0)
		for i in coins:
			_fly(COIN, screen.position + at + Vector2((i - (coins - 1) / 2.0) * 110.0, 130), 0.55, 0.5 + i * 0.12, false))
	street.helped.connect(func(at: Vector2) -> void:
		var stars := GameState.finish_story(village_id)
		hud.expect(0, stars)
		Sound.play("success")
		for side: float in [-420.0, 0.0, 420.0]:
			Burst.fire($HUD, screen.position + at + Vector2(side, 0), 26)
		for i in stars:
			_fly(STAR, screen.position + at, 2.4, 1.0, true))
	return street


func _make_mission(id: String) -> Node2D:
	for spot: Dictionary in [Cars.place(id), Snacks.place(id), Cars.YARD if id == "yard" else {}]:
		if not spot.is_empty():
			return _make_place(spot)
	var want := Missions.find(village_id, id)
	for race in Missions.RACES:          # 달리기 두 가지는 한 미션이다. 고른 것을 기억한다
		if village_id == "racing" and race.id == id:
			GameState.choose_race(id)
			want = race
			id = "run"
	var mission: Node2D = load(want.script).new()
	mission.completed.connect(_reward.bind(mission, id))
	return mission


func _make_place(spot: Dictionary) -> Node2D:
	var shop: Node2D = load(spot.script).new()
	if not shop.has_signal("paid"):      # 영상: 끝나면 마을로 돌아간다
		shop.completed.connect(func() -> void: go_village(village_id))
		return shop
	shop.paid.connect(_pay)
	if shop.has_signal("yard_chosen"):
		shop.yard_chosen.connect(go_mission.bind("yard"))
	shop.village_opened.connect(go_map)
	shop.earn_chosen.connect(func(village: String) -> void:
		GameState.current_village = village
		go_village(village))
	return shop


func _switch(where: String, make: Callable) -> void:
	if switching:
		return
	switching = true
	veil.show()
	veil.mouse_filter = Control.MOUSE_FILTER_STOP      # 바뀌는 동안 눌러도 아무 일 없게
	await create_tween().tween_property(veil, "color:a", 1.0, FADE).finished
	screen.queue_free()
	_show(where, make.call())
	await create_tween().tween_property(veil, "color:a", 0.0, FADE).finished
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.hide()                          # 투명해도 화면 전체를 그리므로 숨긴다
	switching = false


func _show(where: String, next: Node2D) -> void:
	place = where
	screen = next
	Sound.hush()
	Sound.music(_music(where, next))
	hud.set_parents_visible(where == "map")
	hud.set_cards_visible(where in ["map", "village", "street"], where == "map")
	add_child(next)
	_fit()
	hud.set_back_visible(where in ["village", "mission", "street", "finale"])


## 화면마다 흐르는 음악: 마을과 그 안의 미션·가게는 마을의 곡, 나머지는 월드맵의 곡. 영상은 제 음악이 있다.
func _music(where: String, next: Node2D) -> String:
	if next is Movie:
		return ""
	return village_id if where in ["village", "mission", "street"] else "map"


func _fit() -> void:
	var view := get_viewport().get_visible_rect().size
	var margin := (view - World.SIZE) / 2.0
	screen.position = margin
	var hole := _camera_hole(view.x)
	hud.position = Vector2(hole, margin.y)
	hud.size = Vector2(view.x - hole * 2.0, World.SIZE.y)


## 안드로이드 폰의 앞 카메라 구멍이나 노치 너비. 폰을 반대로 돌려도 되게 양쪽을 같이 비운다
func _camera_hole(width: float) -> float:
	if not OS.has_feature("android"):
		return 0.0
	var full := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if full.x <= 0 or safe.size.x <= 0:
		return 0.0
	return clampf(maxi(safe.position.x, full.x - safe.end.x) * width / full.x, 0.0, 160.0)


## 미션을 깼다: 저장부터 하고(도중에 꺼도 보상은 남는다) 폭죽, 코인과 별이 HUD로 날아간다.
func _reward(mission: Node2D, id: String) -> void:
	var reward := GameState.clear_mission(village_id, id)
	hud.expect(reward.coins, reward.stickers)
	Sound.layer("party")
	Sound.speak("참 잘했어요!")
	var center := screen.position + World.SIZE / 2.0 + Vector2(0, -60)
	for at: Vector2 in [Vector2(0, 0), Vector2(-520, 120), Vector2(520, 120)]:
		Burst.fire($HUD, center + at, 30)
	var more := create_tween()           # 친구들이 함께 외치고 세 번 더 터진다
	more.tween_interval(0.35)
	more.tween_callback(Sound.crowd.bind(["다 같이 만세!", "우리가 해냈다!", "정말 최고야!"]))
	for at: Vector2 in [Vector2(-640, -120), Vector2(640, -120), Vector2(0, -220)]:
		more.tween_interval(0.4)
		more.tween_callback(Burst.fire.bind($HUD, center + at, 26, 760.0))
	more.tween_interval(0.5)
	more.tween_callback(Sound.chat.bind("me"))
	var cup: String = reward.trophy
	var sticker: String = reward.race_sticker
	if cup != "":
		_show_trophy(load("res://assets/sprites/%s.webp" % cup), center + Vector2(-430 if sticker != "" else -190, -40))
	if sticker != "":                    # 완주 스티커 한 장
		_show_trophy(Races.sticker(sticker), center + Vector2(0, -60), 1.35)
		more.parallel().tween_callback(func() -> void:
			Sound.play("twinkle")
			Sound.speak("스티커를 받았어요!"))
	for i: int in reward.stickers:
		_fly(STAR, center + Vector2(430 if sticker != "" else 230 if cup != "" else 0, 0), 2.2 if cup != "" else 3.2, 1.0, true)
	for i: int in reward.coins:
		_fly(COIN, center + Vector2((i - (reward.coins - 1) / 2.0) * 150.0, 230), 0.7, 1.2 + i * 0.15, false)
	await get_tree().create_timer(Missions.PARTY_TIME).timeout
	if screen != mission:                # 그새 뒤로 갔다
		return
	if reward.opened != "" or GameState.finale_waiting():
		go_map()
	else:
		go_village(village_id)


## 코인을 냈다: 코인이 HUD에서 자동차 쪽으로 날아간다. 저장과 숫자는 이미 바뀌어 있다.
func _pay(amount: int, at: Vector2) -> void:
	var pay := create_tween()
	for i in mini(amount, 10):
		pay.tween_callback(func() -> void:
			Flyer.send($HUD, COIN, hud.coin_target(), at + screen.position, 0.42, 0.55).landed.connect(Sound.coin))
		pay.tween_interval(0.07)


## 새로 받은 트로피를 크게 보여 준다. 진열장은 마을 화면에서 볼 수 있다.
func _show_trophy(picture: Texture2D, at: Vector2, how_big := 0.9) -> void:
	var s := Sprite2D.new()
	s.texture = picture
	s.scale = Vector2.ZERO
	s.position = at
	s.z_index = 20
	$HUD.add_child(s)
	var tween := create_tween()
	tween.tween_property(s, "scale", Vector2(how_big, how_big), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(Missions.PARTY_TIME - 1.0)
	tween.tween_property(s, "scale", Vector2.ZERO, 0.3)
	tween.tween_callback(s.queue_free)


## 그림 하나가 튀어나와 잠시 머문 뒤 HUD로 날아간다
func _fly(picture: Texture2D, from: Vector2, how_big: float, stay: float, sticker: bool) -> void:
	var s := Sprite2D.new()
	s.texture = picture
	s.scale = Vector2.ZERO
	s.position = from
	s.z_index = 40
	$HUD.add_child(s)
	var tween := create_tween()
	tween.tween_property(s, "scale", Vector2.ONE * how_big, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(stay)
	# 닿을 곳은 떠날 때 정한다(그새 화면이 바뀌면 HUD 자리도 바뀐다)
	tween.tween_callback(func() -> void:
		Flyer.send($HUD, picture, s.position, hud.sticker_target() if sticker else hud.coin_target(), how_big).landed.connect(hud.landed.bind(sticker))
		s.queue_free())
