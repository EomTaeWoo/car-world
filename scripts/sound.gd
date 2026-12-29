extends Node
## 소리(autoload `Sound`): 효과음 play("이름"), 배경음악 music("마을"), 음성 안내 speak("문장"), 소리 끄기.
## 효과음은 data/sound_data.gd의 음을 켤 때 합성하고, 음악과 음성은 tools/audio가 만든 파일을 쓴다.
## 소리 설정(모두·음악·음성)은 게임 기록과 따로 저장한다.

signal muted_changed

const Data := preload("res://data/sound_data.gd")
const LINES := preload("res://data/voice_lines.json")
const SaveStore := preload("res://scripts/save_store.gd")
const SETTINGS := "car-world.settings"
const RATE := 22050
const VOICES := 8
const MUSIC_DB := -9.0
const DUCK_DB := -10.0                   # 말하는 동안 음악을 이만큼 줄인다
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
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _lines := {}                         # 문장 → 파일 이름
var _speaker := AudioStreamPlayer.new()
var _decks: Array[AudioStreamPlayer] = []    # 음악 둘을 번갈아 써서 부드럽게 바꾼다
var _deck := 0
var _duck := 0.0


func _ready() -> void:
	for id: String in Data.SFX:
		_streams[id] = _synth(Data.SFX[id])
	for line: Dictionary in LINES.data:
		_lines[line.text] = line.id
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)
	add_child(_speaker)
	for i in 2:
		var deck := AudioStreamPlayer.new()
		deck.volume_db = SILENT_DB
		add_child(deck)
		_decks.append(deck)
	_load_settings()


func _process(delta: float) -> void:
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
		_speaker.stop()
	_apply()


func set_music_on(on: bool) -> void:
	music_on = on
	_apply()


func set_voice_on(on: bool) -> void:
	voice_on = on
	if not on:
		_speaker.stop()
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
	if muted or not voice_on:
		return
	_speaker.stop()
	_speaker.stream = load("res://assets/voice/%s.ogg" % id)
	_speaker.play()


## 방금 한 말을 다시 한다
func repeat() -> void:
	if spoken != "":
		speak(spoken)


## 화면이 바뀌면 하던 말을 멈추고 잊는다
func hush() -> void:
	_speaker.stop()
	spoken = ""


# ---------------------------------------------------------------- 효과음

func play(id: String) -> void:
	if muted:
		return
	counts[id] = counts.get(id, 0) + 1
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = _streams[id]
	voice.play()


## 긴 소리(영상 음악)를 멈춘다
func stop(id: String) -> void:
	for voice in _voices:
		if voice.playing and voice.stream == _streams[id]:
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
