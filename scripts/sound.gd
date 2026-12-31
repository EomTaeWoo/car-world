extends Node
## 소리(autoload `Sound`): 효과음 play("이름"), 배경음악 music("마을"), 음성 안내 speak("문장"), 소리 끄기.
## 자동차 소리 car("truck", "horn"), 달리는 동안 이어지는 엔진음 engine("truck", 0~1), 친구의 한마디 chat("bus").
## 효과음은 data/sound_data.gd의 음을 켤 때 합성하고, 음악·음성·자동차 소리는 tools/audio가 만든 파일을 쓴다.
## 소리 설정(모두·음악·음성)은 게임 기록과 따로 저장한다.

signal muted_changed

const Data := preload("res://data/sound_data.gd")
const LINES := preload("res://data/voice_lines.json")
const SaveStore := preload("res://scripts/save_store.gd")
const SETTINGS := "car-world.settings"
const RATE := 22050
const VOICES := 12
const CAR_VOICES := 4                    # 자동차 소리는 따로 두어, 여럿이 한꺼번에 울려도 시끄럽지 않게 한다
const SFX_DB := -7.0                     # 여러 소리가 겹쳐도 찢어지지 않게 저마다 여유를 둔다
const SPEAK_DB := -4.0
const CAR_DB := -7.0
const CROWD_TIME := 0.12                 # 이 시간 안에 시작하는 자동차 소리는 CROWD개까지만
const CROWD := 2
const ENGINE_DB := -11.0
const MUSIC_DB := -11.0
const DUCK_DB := -10.0                   # 말하는 동안 음악을 이만큼 줄인다
const Juice := preload("res://data/juice_data.gd")
const CHEER_DB := -9.0                   # 친구들이 함께 외치는 소리는 안내보다 작게
const FADE := 0.8                        # 음악이 바뀔 때 겹치는 시간(초)
const SILENT_DB := -50.0

var muted := false
var music_on := true
var voice_on := true
var counts := {}                         # 이름 → 낸 횟수(테스트가 본다)
var song := ""                           # 지금 화면의 곡
var spoken := ""                         # 마지막으로 말한 문장
var unspoken: Array[String] = []         # 녹음이 없는 문장(테스트가 본다)

var _streams := {}
var _whose := {}                         # 문장 → 말하는 자동차
var _saying := ""                        # 지금 말하는 자동차
var _crowd_who: Array[String] = ["", "", ""]
var _unmade: Array[String] = []          # 켠 뒤 한 프레임에 하나씩 만들 효과음. 시작이 늦어지지 않는다
var _car_streams := {}                   # "truck_horn" → 소리. 한 번 부른 것은 갖고 있는다
var _car_voices: Array[AudioStreamPlayer] = []
var _car_next := 0
var _car_times: Array[float] = []
var _engine := AudioStreamPlayer.new()
var _engine_left := 0.0                  # engine()을 더 부르지 않으면 잦아든다
var _clock := 0.0
var _chats := {}                         # 누구 → 한마디 파일들
var _chat_turn := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _lines := {}                         # 문장 → 파일 이름
var _speaker := AudioStreamPlayer.new()
var _crowd: Array[AudioStreamPlayer] = []    # 안내와 함께 울리는 친구들의 환호
var _waiting: Array[Array] = []          # 조금 뒤에 낼 소리 [시각, 효과음, 높낮이, 크기]
var layered := {}                        # 겹소리 이름 → 낸 횟수(테스트가 본다)
var _coin_step := 0
var _coin_time := -10.0
var _decks: Array[AudioStreamPlayer] = []    # 음악 둘을 번갈아 써서 부드럽게 바꾼다
var _deck := 0
var _duck := 0.0


func _ready() -> void:
	for id: String in Data.SFX:
		if id in Data.LATER:
			_unmade.append(id)
		else:
			_streams[id] = _synth(Data.SFX[id])
	for line: Dictionary in LINES.data:
		_whose[line.id] = line.who
		if line.get("chat", false):
			_chats[line.who] = _chats.get(line.who, []) + [line.id]
		else:
			_lines[line.text] = line.id
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = SFX_DB
		add_child(voice)
		_voices.append(voice)
	for i in CAR_VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_car_voices.append(voice)
	_engine.stream = load("res://assets/cars/loop.ogg")
	_engine.volume_db = SILENT_DB
	add_child(_engine)
	_speaker.volume_db = SPEAK_DB
	add_child(_speaker)
	for i in 3:
		var friend := AudioStreamPlayer.new()
		friend.volume_db = CHEER_DB
		add_child(friend)
		_crowd.append(friend)
	for i in 2:
		var deck := AudioStreamPlayer.new()
		deck.volume_db = SILENT_DB
		add_child(deck)
		_decks.append(deck)
	_load_settings()


func _process(delta: float) -> void:
	_clock += delta
	if not _unmade.is_empty():
		_sfx(_unmade[0])
	while not _waiting.is_empty() and _waiting[0][0] <= _clock:
		var next: Array = _waiting.pop_front()
		play(next[1], next[2], next[3])
	_engine_left -= delta
	if _engine_left <= 0.0 and _engine.playing:
		_engine.volume_db = move_toward(_engine.volume_db, SILENT_DB, delta * 120.0)
		if _engine.volume_db <= SILENT_DB:
			_engine.stop()
	_duck = move_toward(_duck, DUCK_DB if _speaker.playing else 0.0, delta * 40.0)
	for i in _decks.size():
		var deck := _decks[i]
		var goal := MUSIC_DB + _duck if i == _deck and song != "" else SILENT_DB
		var fading := absf(MUSIC_DB - SILENT_DB) / FADE * delta
		if absf(deck.volume_db - goal) > absf(DUCK_DB) + 1.0:
			deck.volume_db = move_toward(deck.volume_db, goal, fading)
		else:
			deck.volume_db = move_toward(deck.volume_db, goal, delta * 40.0)
		if deck.playing and deck.volume_db <= SILENT_DB:
			deck.stop()
		elif i == _deck and song != "" and not deck.playing and _music_allowed():
			deck.play()                  # 곡이 끝나면(되풀이가 안 되는 기기) 처음부터 다시


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.physical_keycode == KEY_M:
		toggle_mute()


# ---------------------------------------------------------------- 설정

func toggle_mute() -> void:
	muted = not muted
	if muted:
		for voice in _voices:
			voice.stop()
		for voice in _car_voices:
			voice.stop()
		_engine.stop()
		_speaker.stop()
		_waiting.clear()
		_quiet_crowd()
	_apply()


func set_music_on(on: bool) -> void:
	music_on = on
	_apply()


func set_voice_on(on: bool) -> void:
	voice_on = on
	if not on:
		_speaker.stop()
		_quiet_crowd()
	_apply()


func _apply() -> void:
	if not _music_allowed():
		for deck in _decks:
			deck.stop()
			deck.volume_db = SILENT_DB
	SaveStore.write(JSON.stringify({"muted": muted, "music": music_on, "voice": voice_on}), SETTINGS)
	muted_changed.emit()


func _load_settings() -> void:
	var json := JSON.new()
	if json.parse(SaveStore.read(SETTINGS)) != OK or not json.data is Dictionary:
		return
	muted = json.data.get("muted") is bool and json.data.muted
	music_on = not (json.data.get("music") is bool) or json.data.music
	voice_on = not (json.data.get("voice") is bool) or json.data.voice


func _music_allowed() -> bool:
	return music_on and not muted


# ---------------------------------------------------------------- 배경음악

## 이 곡으로 부드럽게 바꾼다. 같은 곡이면 그대로 이어지고, 빈 글이면 잦아든다.
func music(id: String) -> void:
	if id == song:
		return
	song = id
	if id == "":
		return
	_deck = 1 - _deck
	_decks[_deck].stop()
	_decks[_deck].stream = load("res://assets/music/%s.ogg" % id)
	_decks[_deck].volume_db = SILENT_DB
	if _music_allowed():
		_decks[_deck].play()


func music_playing() -> bool:
	return song != "" and _decks[_deck].playing


# ---------------------------------------------------------------- 음성 안내

## 문장을 말한다. 말하던 것은 멈춘다. 녹음이 없으면 조용히 넘어간다.
func speak(words: String) -> void:
	var id: String = _lines.get(words, "")
	if id == "":                         # "팝콘, 3번 먹었어요!"는 "팝콘!"만
		id = _lines.get(words.get_slice(",", 0) + "!", "")
	if id == "":
		unspoken.append(words)
		return
	spoken = words
	_saying = _whose.get(id, "")
	if muted or not voice_on:
		return
	_speaker.stop()
	_speaker.stream = load("res://assets/voice/%s.ogg" % id)
	_speaker.play()


## 이 문장을 말하는 데 걸리는 시간(초). 이야기의 다음 말을 언제 할지 정한다
func length_of(words: String) -> float:
	return (load("res://assets/voice/%s.ogg" % _lines[words]) as AudioStream).get_length() if _lines.has(words) else 1.0


## 방금 한 말을 다시 한다
func repeat() -> void:
	if spoken != "":
		speak(spoken)


## 친구나 내 자동차가 한마디 한다(돌아가며 다른 말). 누가 말하는 중이면 끼어들지 않는다.
func chat(who: String) -> bool:
	if muted or not voice_on or _speaker.playing or not _chats.has(who):
		return false
	var turn: int = _chat_turn.get(who, 0)
	_chat_turn[who] = turn + 1
	_saying = who
	_speaker.stream = load("res://assets/voice/%s.ogg" % _chats[who][turn % _chats[who].size()])
	_speaker.play()
	return true


## 지금 이 자동차가 말하고 있는가(me, guide, bus, fire, police, baby). 입을 움직일 때 본다
func talks(who: String) -> bool:
	if _speaker.playing and _saying == who:
		return true
	for i in _crowd.size():
		if _crowd[i].playing and _crowd_who[i] == who:
			return true
	return false


## 화면이 바뀌면 하던 말을 멈추고 잊는다
func hush() -> void:
	_speaker.stop()
	_quiet_crowd()
	_waiting.clear()
	spoken = ""


## 친구들이 한마디씩 겹쳐 외친다(미션을 마쳤을 때). 안내자의 말과 함께 울려도 되게 조금 작다
func crowd(lines: Array) -> void:
	if muted or not voice_on:
		return
	for i in mini(lines.size(), _crowd.size()):
		_crowd[i].stream = load("res://assets/voice/%s.ogg" % _lines[lines[i]])
		_crowd[i].play()
		_crowd_who[i] = _whose.get(_lines[lines[i]], "")


func _quiet_crowd() -> void:
	for friend in _crowd:
		friend.stop()


# ---------------------------------------------------------------- 효과음

## 여러 소리를 조금씩 어긋나게 겹쳐 낸다(data/juice_data.gd의 LAYERS)
func layer(id: String) -> void:
	if muted:
		return
	layered[id] = layered.get(id, 0) + 1
	for part: Array in Juice.LAYERS[id]:
		if part[1] <= 0.0:
			play(part[0], part[2], part[3])
		else:
			_waiting.append([_clock + part[1], part[0], part[2], part[3]])
	_waiting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## 코인이 닿는 소리. 잇달아 닿으면 한 음씩 올라가며 겹친다
func coin() -> void:
	_coin_step = _coin_step + 1 if _clock - _coin_time < Juice.COIN_REST else 0
	_coin_time = _clock
	play("coin", Juice.COIN_STEPS[mini(_coin_step, Juice.COIN_STEPS.size() - 1)])


func play(id: String, pitch := 1.0, louder := 0.0) -> void:
	if muted:
		return
	counts[id] = counts.get(id, 0) + 1
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _sfx(id)
	voice.pitch_scale = pitch
	voice.volume_db = SFX_DB + louder
	voice.play()


## 효과음 하나. 아직 만들지 않았으면 지금 만든다
func _sfx(id: String) -> AudioStreamWAV:
	if not _streams.has(id):
		_streams[id] = _synth(Data.SFX[id])
		_unmade.erase(id)
	return _streams[id]


## 자동차 소리: drive(부릉 하고 출발), start(시동), brake, horn, door. 종류마다 다르다.
func car(kind: String, what: String) -> void:
	if muted:
		return
	counts[what] = counts.get(what, 0) + 1
	var id := what if what == "door" else "%s_%s" % [kind, what]
	_car_times = _car_times.filter(func(t: float) -> bool: return _clock - t < CROWD_TIME)
	if _car_times.size() >= CROWD:
		return
	_car_times.append(_clock)
	counts[id] = counts.get(id, 0) + 1
	if not _car_streams.has(id):
		_car_streams[id] = load("res://assets/cars/%s.ogg" % id)
	var voice := _car_voices[_car_next]
	_car_next = (_car_next + 1) % _car_voices.size()
	voice.stream = _car_streams[id]
	voice.volume_db = CAR_DB
	voice.play()


## 달리는 동안 매 프레임 부른다. strength(0~1)가 클수록 높고 크게 돈다.
func engine(kind: String, strength: float) -> void:
	if muted:
		return
	_engine_left = 0.1
	_engine.pitch_scale = Data.ENGINE_TUNE.get(kind, 1.0) * lerpf(0.75, 1.5, strength)
	var goal := ENGINE_DB + lerpf(-9.0, 0.0, strength) + _duck * 0.6
	_engine.volume_db = lerpf(maxf(_engine.volume_db, -34.0), goal, 0.15)
	if not _engine.playing:
		_engine.play()


## 긴 소리(영상 음악)를 멈춘다
func stop(id: String) -> void:
	for voice in _voices:
		if voice.playing and voice.stream == _streams.get(id):
			voice.stop()


static func _synth(notes: Array) -> AudioStreamWAV:
	var total := 0.0
	for n: Array in notes:
		total = maxf(total, n[2] + n[3])
	var mix := PackedFloat32Array()
	mix.resize(int(total * RATE) + 1)
	for n: Array in notes:
		var first := int(n[2] * RATE)
		var count := int(n[3] * RATE)
		var timbre: int = n[5] if n.size() > 5 else 0
		var phase := 0.0
		var wind := 0.0
		for i in count:
			var t := float(i) / count
			phase += TAU * lerpf(n[0], n[1], t) / RATE
			var envelope := minf(1.0, i / 120.0) * (1.0 - t) * (1.0 - t * 0.4)
			var wave := 0.0
			match timbre:
				0:
					wave = sin(phase) + 0.25 * sin(phase * 2.0) + 0.1 * sin(phase * 3.0)
				1:
					for k in range(1, 8):
						wave += sin(phase * k) / sqrt(k)
				_:
					wind = lerpf(wind, randf_range(-1.0, 1.0), 0.45)
					wave = wind * 1.6
			mix[first + i] += wave * envelope * n[4]
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
