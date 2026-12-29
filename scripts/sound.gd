extends Node
## 소리(autoload `Sound`): play("이름"), 소리 끄기. 효과음은 data/sound_data.gd의 음을 켤 때 합성한다(오리지널).

signal muted_changed

const Data := preload("res://data/sound_data.gd")
const RATE := 22050
const VOICES := 6

var muted := false
var counts := {}             # 이름 → 낸 횟수(테스트가 본다)

var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	for id: String in Data.SFX:
		_streams[id] = _synth(Data.SFX[id])
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		_voices.append(voice)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.physical_keycode == KEY_M:
		toggle_mute()


func toggle_mute() -> void:
	muted = not muted
	if muted:
		for voice in _voices:
			voice.stop()
	muted_changed.emit()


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
		var phase := 0.0
		for i in count:
			var t := float(i) / count
			phase += TAU * lerpf(n[0], n[1], t) / RATE
			var envelope := minf(1.0, i / 120.0) * (1.0 - t) * (1.0 - t * 0.4)
			mix[first + i] += (sin(phase) + 0.25 * sin(phase * 2.0) + 0.1 * sin(phase * 3.0)) * envelope * n[4]
	var bytes := PackedByteArray()
	bytes.resize(mix.size() * 2)
	for i in mix.size():
		bytes.encode_s16(i * 2, int(clampf(mix[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
