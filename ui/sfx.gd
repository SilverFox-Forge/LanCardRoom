extends Node
## Autoload Sfx: small synthesized sound effects and phone vibration.
## The sounds are generated once at start-up, so the game ships no audio files.

const SaveData = preload("res://ui/save_data.gd")
const RATE := 22050
const VOICES := 6

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index in range(VOICES):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	_sounds.card = _noise_flick(0.09)
	_sounds.tap = _tones([1320.0], 0.05, 0.25)
	_sounds.pair = _tones([1046.5, 1568.0], 0.11, 0.4)
	_sounds.turn = _tones([880.0, 1174.7], 0.13, 0.35)
	_sounds.safe = _tones([784.0, 987.8, 1174.7, 1568.0], 0.09, 0.4)
	_sounds.star = _tones([1568.0, 2093.0], 0.1, 0.35)
	_sounds.win = _tones([523.3, 659.3, 784.0, 1046.5], 0.12, 0.45)
	_sounds.joker = _slide(392.0, 196.0, 0.55)
	_sounds.coin = _tones([1568.0, 2093.0, 2637.0], 0.045, 0.3)
	_sounds.unlock = _tones([659.3, 880.0, 1318.5], 0.08, 0.35)


static func sound_on() -> bool:
	return bool(SaveData.value("prefs", "sound", true))


static func set_sound(enabled: bool) -> void:
	SaveData.store("prefs", "sound", enabled)


static func vibration_on() -> bool:
	return bool(SaveData.value("prefs", "vibration", true))


static func set_vibration(enabled: bool) -> void:
	SaveData.store("prefs", "vibration", enabled)


## Play a named sound. pitch shifts it, for example to make each star a little higher.
func play(sound: String, pitch := 1.0) -> void:
	if not sound_on() or not _sounds.has(sound):
		return
	var player := _players[_next]
	_next = (_next + 1) % VOICES
	player.stream = _sounds[sound]
	player.pitch_scale = pitch
	player.play()


## A short vibration on phones; ignored elsewhere.
func buzz(milliseconds := 30) -> void:
	if vibration_on() and OS.has_feature("mobile"):
		Input.vibrate_handheld(milliseconds)


func _tones(notes: Array, note_length: float, volume: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	for note_index in range(notes.size()):
		var tail := 3.0 if note_index == notes.size() - 1 else 1.0
		var count := int(RATE * note_length * tail)
		for i in range(count):
			var t := float(i) / RATE
			var envelope := minf(1.0, t * 300.0) * exp(-t * 9.0 / tail)
			var wave := sin(TAU * notes[note_index] * t) + 0.3 * sin(TAU * notes[note_index] * 2.0 * t)
			samples.append(wave * envelope * volume)
	return _to_stream(samples)


func _noise_flick(length: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var smooth := 0.0
	for i in range(int(RATE * length)):
		var t := float(i) / RATE
		smooth = lerpf(smooth, randf_range(-1.0, 1.0), 0.35)
		samples.append(smooth * exp(-t * 45.0) * 0.6)
	return _to_stream(samples)


func _slide(from: float, to: float, length: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	var phase := 0.0
	var count := int(RATE * length)
	for i in range(count):
		var t := float(i) / RATE
		var frequency := lerpf(from, to, float(i) / count)
		phase += TAU * frequency / RATE
		var wobble := 1.0 + 0.04 * sin(TAU * 7.0 * t)
		var wave := sin(phase * wobble) * 0.7 + sin(phase * 2.0) * 0.2 + sin(phase * 3.0) * 0.1
		samples.append(wave * minf(1.0, t * 80.0) * exp(-t * 2.5) * 0.45)
	return _to_stream(samples)


func _to_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	return stream
