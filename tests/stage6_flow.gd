extends "res://tests/flow_helper.gd"
## 단계 6 완료 기준을 실제 터치·키 입력으로 확인한다: 마을마다 다른 음악, 음성 안내, 음소거, 자동차 표정, 부모님 설정.

const FULL_SAVE := '{"version":1,"coins":4,"stickers":8,"unlocked":["garage","racing","tuning","cinema","study"],"car":"truck","car_color":"red","garage":{"basic":{"color":"blue","sticker":"none","wheel":"basic"},"truck":{"color":"red","sticker":"heart","wheel":"flower"}},"items":["wheel/flower"],"snacks":{"popcorn":1},"finale_seen":true,"intro_done":true,"cleared":["garage/tire","garage/fuel","garage/wash","racing/run","racing/signal","study/count","study/shape","study/sign"],"trophies":["trophy_run","trophy_signal"],"to_celebrate":""}'

var _settings := ""


func _ready() -> void:
	prefix = "st6"
	SaveStore.key = "test-stage6"
	_settings = SaveStore.read(Sound.SETTINGS)
	SaveStore.write(FULL_SAVE)
	GameState.load_game()
	files()
	await start()
	await music()
	await voice()
	await mute()
	await faces()
	await parents()
	SaveStore.write(_settings, Sound.SETTINGS)
	finish_test()


func files() -> void:
	var missing: Array[String] = []
	for line: Dictionary in Sound.LINES.data:
		var file := load("res://assets/voice/%s.ogg" % line.id) as AudioStream
		if file == null or file.get_length() < 0.2 or file.get_length() > 4.0:
			missing.append(line.text)
	check(missing.is_empty(), "음성 %d개가 모두 있고 짧다 %s" % [Sound.LINES.data.size(), str(missing)])
	for v in World.VILLAGES:
		var song := load("res://assets/music/%s.ogg" % v.id) as AudioStreamOggVorbis
		if song == null or not song.loop:
			missing.append(v.id)
	check(missing.is_empty(), "마을마다 되풀이되는 음악이 있다")
	check(ThemeDB.get_project_theme() == null and ProjectSettings.get_setting("gui/theme/custom_font") == "res://assets/fonts/Pretendard-SemiBold.otf"
		and FileAccess.file_exists("res://assets/fonts/Pretendard-SemiBold.otf.import") and load("res://assets/fonts/Pretendard-SemiBold.otf").has_char("뷁".unicode_at(0)), "모든 글자가 한글 글꼴(Pretendard)로 나온다")


func music() -> void:
	check(Sound.song == "map" and Sound.music_playing(), "월드맵 음악")
	var heard := {}
	for v in World.VILLAGES:
		await visit(v.id)
		heard[v.id] = Sound.song == v.id and Sound.music_playing() and Sound._decks[Sound._deck].volume_db > -25.0 and not Sound._decks[1 - Sound._deck].playing
		await shot("village_%s" % v.id)
		press(KEY_ESCAPE)
		await until(func() -> bool: return main.place == "map" and not main.switching, 3.0)
		heard[v.id] = heard[v.id] and Sound.song == "map"
		await wait(0.3)
	check(heard.values().all(func(ok: bool) -> bool: return ok), "마을마다 음악이 바뀌고 앞의 곡은 잦아든다 %s" % str(heard))
	check(Sound.counts.get("engine", 0) >= 5 and Sound.counts.get("horn", 0) >= 5, "달릴 때 엔진, 도착하면 경적")


func voice() -> void:
	await visit("garage")
	check(Sound.spoken == main.screen.bubble.text and Sound._speaker.stream != null, "안내자 말풍선을 소리로도 말한다: %s" % Sound.spoken)
	await enter("tire")
	await until(func() -> bool: return not main.screen._busy, 6.0)
	check(Sound.spoken == "똑같은 타이어를 찾아요!", "미션을 시작하면 말로 알려 준다")
	var m: Node2D = main.screen
	for c: Control in m.choices:
		if c.get_meta("shape") != m.target:
			tap(center(c))
			break
	await wait(0.3)
	check(Sound.spoken == "이 타이어를 찾아 줘요!" and m.guide.mood() == "wow" and m.guide._sprite.texture == m.guide._moods, "틀리면 안내자가 놀란 얼굴로 다시 말한다")
	await shot("wow")
	await wait(1.0)
	Sound._speaker.stop()
	tap(m.guide.get_global_transform_with_canvas().origin - Vector2(0, 120))
	await wait(0.1)
	check(Sound._speaker.playing and m.guide.mood() == "happy", "안내자를 누르면 방금 한 말을 다시 해 준다")
	for c: Control in m.choices:
		if c.get_meta("shape") == m.target:
			tap(center(c))
			break
	await wait(1.0)
	check(Sound.spoken == "딩동댕!", "맞히면 말로 칭찬한다")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.in_village() and not main.switching, 3.0)


func mute() -> void:
	await wait(1.4)
	tap(center(main.hud.sound))
	await wait(0.2)
	check(Sound.muted and not Sound.music_playing() and not Sound._speaker.playing, "소리 끄기: 음악과 음성이 함께 꺼진다")
	var before: int = Sound.counts.get("horn", 0)
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.place == "map" and not main.switching, 3.0)
	await visit("racing")
	check(not Sound.music_playing() and not Sound._speaker.playing and Sound.counts.get("horn", 0) == before, "끈 채로 마을을 옮겨도 조용하다")
	Sound.muted = false
	Sound._load_settings()
	check(Sound.muted, "소리 설정은 다시 켜도 남아 있다")
	key(KEY_M, true)
	key(KEY_M, false)
	await wait(0.2)
	check(not Sound.muted and Sound.song == "racing" and Sound.music_playing(), "다시 켜면 지금 마을의 음악이 나온다")


func faces() -> void:
	var v: Node2D = main.screen
	check(v.car.mood() == "", "보통 얼굴")
	tap(v.car.get_global_transform_with_canvas().origin - Vector2(0, 120))
	await wait(0.2)
	check(v.car.mood() == "happy" and v.car._lift > 0.0, "누르면 기뻐서 폴짝 뛴다")
	await wait(Idle.SLEEP_AFTER + 0.5)
	check(v.car.mood() == "sleepy" and v.guide.mood() == "sleepy" and v.car._sprite.frame == 1 and v.car._sheet == "mood", "가만히 두면 졸린 얼굴로 존다")
	await shot("sleepy")
	tap(Vector2(960, 330))
	await wait(0.2)
	check(v.car.mood() == "wow" and v.guide.mood() == "wow", "다시 누르면 깜짝 깬다")
	await shot("awake")
	await wait(1.2)
	check(v.car.mood() == "" and v.car._sheet == "big", "다시 보통 얼굴로 돌아온다")
	var complete: Array[String] = []
	for c in v.Cars.CARS:                # 자동차마다 표정 그림이 있다
		v.car.wear(GameState.look().merged({"car": c.id}, true))
		v.car._show_sheet("mood")
		if v.car._sprite.texture != null and v.car._sprite.texture.get_width() == 1280:
			complete.append(c.id)
	v.car.wear({})
	check(complete.size() == v.Cars.CARS.size(), "자동차 %d종 모두 표정이 있다" % complete.size())


func parents() -> void:
	check(not main.hud.parents.visible, "톱니바퀴는 월드맵에만 있다")
	press(KEY_ESCAPE)
	await until(func() -> bool: return main.place == "map" and not main.switching, 3.0)
	var gear := center(main.hud.parents)
	await shot("map")
	tap(gear)
	await wait(0.5)
	check(main.parents == null, "톱니바퀴를 톡 눌러서는 열리지 않는다")
	touch(gear, true)
	await wait(2.2)
	touch(gear, false)
	await wait(0.2)
	check(is_instance_valid(main.parents), "2초 꾹 누르면 부모님 설정이 열린다")
	var p: Control = main.parents
	tap(center(p.switches.music))
	await wait(0.2)
	check(not Sound.music_on and not Sound.music_playing() and not Sound.muted, "배경음악만 끈다")
	tap(center(p.switches.voice))
	await wait(0.2)
	Sound.speak("안녕!")
	check(not Sound.voice_on and not Sound._speaker.playing, "음성 안내만 끈다")
	await shot("parents")
	tap(center(p.switches.music))
	tap(center(p.switches.voice))
	await wait(0.2)
	check(Sound.music_on and Sound.voice_on and Sound.music_playing(), "다시 켠다")
	tap(World.plot("study"))
	await wait(0.3)
	check(not main.screen.travelling, "설정이 열려 있으면 뒤의 월드맵이 눌리지 않는다")
	press(KEY_ESCAPE)
	await wait(0.2)
	check(not is_instance_valid(main.parents) and main.place == "map", "뒤로 가기로 닫는다")
	touch(gear, true)
	await wait(2.2)
	touch(gear, false)
	await wait(0.1)
	p = main.parents
	tap(center(p.reset))
	touch(center(p.reset), true)
	await wait(1.5)
	await shot("reset")
	touch(center(p.reset), false)
	await wait(0.3)
	check(GameState.stickers == 8 and is_instance_valid(main.parents), "진행 초기화는 짧게 눌러서는 되지 않는다")
	touch(center(p.reset), true)
	await wait(3.2)
	touch(Vector2(960, 540), false)
	await until(func() -> bool: return main.place == "intro" and not main.switching, 3.0)
	check(GameState.coins == 0 and GameState.stickers == 0 and GameState.unlocked == ["garage"] and GameState.garage.size() == 1 and not GameState.intro_done and SaveStore.read() == "",
		"3초 꾹 누르면 처음부터 다시 시작한다")
	check(not is_instance_valid(main.parents) and Sound.music_on, "소리 설정은 그대로다")
