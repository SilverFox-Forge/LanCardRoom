extends Node
## Autoload Music: a soft procedural background track, no audio files.
## Moods: 0 menu, then 1-4 one per table theme (Sky Garden, Night Garden, Autumn, Winter).
## Each mood is a 12 s seamless loop (chord pads under a gentle arpeggio) rendered once in a
## worker thread, menu mood first, so start-up is never blocked. Two players cross-fade between moods.
## Music has its own on/off and volume (prefs/music, prefs/music_volume), separate from Sfx.

const SaveData = preload("res://ui/save_data.gd")
const RATE := 22050
const LOOP_SECONDS := 12.0
const CHORD_SECONDS := 3.0
const FADE_SECONDS := 2.5
const DEFAULT_VOLUME := 0.3
const PEAK := 0.55  ## loudness of a full-volume track, so the slider range stays gentle
## Frames copied from the loop start onto its end. The mixer reads a few frames past
## the play position to interpolate; without this tail it read past the buffer at the
## loop point and crashed the audio thread on Android (0.1.5).
const TAIL := 64
## Per mood: name, four chords (MIDI notes), arpeggio step in seconds (divides 3.0),
## arpeggio pattern (indices into the chord plus 4 = the same note an octave up), pad and arpeggio level.
const MOODS := [
	{"name": "Menu", "chords": [[55, 59, 62, 67], [52, 59, 64, 67], [48, 55, 64, 67], [50, 57, 62, 66]],
		"step": 0.5, "pattern": [0, 1, 2, 3, 2, 1], "pad": 0.55, "arp": 0.5},
	{"name": "Sky Garden", "chords": [[48, 55, 64, 67], [43, 50, 59, 67], [45, 52, 60, 64], [41, 48, 57, 64]],
		"step": 0.375, "pattern": [0, 1, 2, 3, 6, 3, 2, 1], "pad": 0.5, "arp": 0.55},
	{"name": "Night Garden", "chords": [[45, 52, 60, 64], [41, 48, 57, 64], [48, 55, 64, 67], [43, 50, 59, 62]],
		"step": 0.75, "pattern": [3, 2, 7, 2], "pad": 0.7, "arp": 0.4},
	{"name": "Autumn", "chords": [[50, 57, 60, 65], [46, 53, 62, 65], [41, 48, 57, 64], [48, 55, 64, 67]],
		"step": 0.375, "pattern": [0, 2, 1, 3, 2, 3, 1, 2], "pad": 0.55, "arp": 0.5},
	{"name": "Winter", "chords": [[53, 60, 64, 69], [50, 57, 62, 69], [48, 55, 64, 71], [45, 52, 60, 67]],
		"step": 0.75, "pattern": [7, 3, 6, 4], "pad": 0.5, "arp": 0.5},
]

var _streams: Array = []
var _thread: Thread
var _wanted := -1
var _playing := -1
var _players: Array[AudioStreamPlayer] = []
var _front := 0  ## index of the player that carries the current mood
var _levels := [0.0, 0.0]
var _watch := 0.0
var _started := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_streams.resize(MOODS.size())
	for index in range(2):
		var player := AudioStreamPlayer.new()
		player.volume_db = -80.0
		add_child(player)
		_players.append(player)
	if is_on():
		_start_rendering()


func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()


func is_on() -> bool:
	return bool(SaveData.value("prefs", "music", true))


func set_on(enabled: bool) -> void:
	SaveData.store("prefs", "music", enabled)
	if enabled:
		_start_rendering()
		_playing = -1
	else:
		for player in _players:
			player.stop()
		_levels = [0.0, 0.0]


func volume() -> float:
	return clampf(float(SaveData.value("prefs", "music_volume", DEFAULT_VOLUME)), 0.0, 1.0)


func set_volume(value: float) -> void:
	SaveData.store("prefs", "music_volume", clampf(value, 0.0, 1.0))


## Which mood the current scene wants: menus use mood 0, tables use their theme's mood.
func mood_for_scene(path: String) -> int:
	if path.contains("/games/") or path.contains("/network/"):
		return 1 + load("res://ui/themes.gd").chosen() % (MOODS.size() - 1)
	return 0


func _process(delta: float) -> void:
	if not is_on():
		return
	_watch -= delta
	if _watch <= 0.0:
		_watch = 0.5
		var scene := get_tree().current_scene
		_wanted = mood_for_scene(scene.scene_file_path if scene != null else "")
	# Until the wanted mood is rendered, the menu mood plays instead.
	var use := _wanted
	if use < 0 or _streams[use] == null:
		use = 0 if _streams[0] != null else -1
	if use >= 0 and use != _playing:
		_front = 1 - _front
		_players[_front].stream = _streams[use]
		_players[_front].play()
		_playing = use
	var step := delta / FADE_SECONDS
	for index in range(2):
		var target := 1.0 if index == _front else 0.0
		_levels[index] = move_toward(_levels[index], target, step)
		var player := _players[index]
		var gain: float = _levels[index] * volume() * PEAK
		player.volume_db = linear_to_db(gain) if gain > 0.0005 else -80.0
		if index != _front and _levels[index] <= 0.0 and player.playing:
			player.stop()


func _start_rendering() -> void:
	if _started:
		return
	_started = true
	_thread = Thread.new()
	_thread.start(_render_all)


func _render_all() -> void:
	# Menu first, then the chosen table theme, then the rest.
	var order := [0, 1 + load("res://ui/themes.gd").chosen() % (MOODS.size() - 1)]
	for index in range(MOODS.size()):
		if not order.has(index):
			order.append(index)
	for index: int in order:
		_stored.call_deferred(index, render_mood(index))


## Wrap rendered samples in a stream on the main thread; only the maths runs in the worker.
func _stored(index: int, data: PackedByteArray) -> void:
	_streams[index] = make_stream(data)


## A looping stream for one mood (main thread).
static func build_mood(index: int) -> AudioStreamWAV:
	return make_stream(render_mood(index))


## Mono 16-bit samples of one seamless loop plus TAIL frames repeating its start.
## Pure data, safe to call off the main thread.
static func render_mood(index: int) -> PackedByteArray:
	var mood: Dictionary = MOODS[clampi(index, 0, MOODS.size() - 1)]
	var total := int(RATE * LOOP_SECONDS)
	var mix := PackedFloat32Array()
	mix.resize(total)
	var cache := {}
	var chords: Array = mood.chords
	for chord_index in range(chords.size()):
		var chord: Array = chords[chord_index]
		var start := int(chord_index * CHORD_SECONDS * RATE)
		for note: int in chord:
			_add(mix, _pad(note, cache), start, mood.pad * 0.16)
		var steps := int(round(CHORD_SECONDS / mood.step))
		var pattern: Array = mood.pattern
		for beat in range(steps):
			var pick: int = pattern[beat % pattern.size()]
			var note: int = chord[pick % 4] + (12 if pick >= 4 else 0)
			_add(mix, _pluck(note, cache), start + int(beat * mood.step * RATE), mood.arp * 0.2)
	var data := PackedByteArray()
	data.resize((total + TAIL) * 2)
	for i in range(total + TAIL):
		data.encode_s16(i * 2, int(clampf(mix[i % total], -1.0, 1.0) * 32767.0))
	return data


static func make_stream(data: PackedByteArray) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(RATE * LOOP_SECONDS)
	return stream


## Add a rendered note into the loop at start, wrapping around the end so the loop is seamless.
static func _add(mix: PackedFloat32Array, note: PackedFloat32Array, start: int, gain: float) -> void:
	var total := mix.size()
	var at := start % total
	for i in range(note.size()):
		mix[at] += note[i] * gain
		at += 1
		if at >= total:
			at = 0


static func _frequency(midi: int) -> float:
	return 440.0 * pow(2.0, (midi - 69) / 12.0)


## A soft pad: two slightly detuned sines, slow swell in and out.
static func _pad(midi: int, cache: Dictionary) -> PackedFloat32Array:
	var key := "p%d" % midi
	if cache.has(key):
		return cache[key]
	var length := CHORD_SECONDS + 0.9
	var count := int(RATE * length)
	var out := PackedFloat32Array()
	out.resize(count)
	var freq := _frequency(midi)
	var step_a := TAU * freq / RATE
	var step_b := TAU * freq * 1.003 / RATE
	var phase_a := 0.0
	var phase_b := 0.0
	for i in range(count):
		var t := float(i) / RATE
		var swell := smoothstep(0.0, 0.9, t) * smoothstep(length, CHORD_SECONDS, t)
		out[i] = (sin(phase_a) + sin(phase_b) * 0.8) * 0.5 * swell
		phase_a += step_a
		phase_b += step_b
	cache[key] = out
	return out


## A soft plucked note: a sine and a quiet second harmonic with a quick decay.
static func _pluck(midi: int, cache: Dictionary) -> PackedFloat32Array:
	var key := "k%d" % midi
	if cache.has(key):
		return cache[key]
	var count := int(RATE * 1.6)
	var out := PackedFloat32Array()
	out.resize(count)
	var step := TAU * _frequency(midi) / RATE
	var phase := 0.0
	for i in range(count):
		var t := float(i) / RATE
		var envelope := minf(1.0, t * 90.0) * exp(-t * 3.2)
		out[i] = (sin(phase) + 0.22 * sin(phase * 2.0)) * envelope
		phase += step
	cache[key] = out
	return out
