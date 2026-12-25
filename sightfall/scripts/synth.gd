extends Node
## Plays piano notes from recorded samples, one every three keys.
## Each voice belongs to an owner ("you" or "game") so the two never cut
## each other off.

const FIRST := 21
const LAST := 108
const RELEASE_DB := 220.0  # how fast the damper silences a string, per second

var _samples := {}
var _player := AudioStreamPlayer.new()
var _voices: Array = []
var _pedal := false
var _room := AudioEffectReverb.new()
var _warmth := AudioEffectLowShelfFilter.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for m in range(FIRST, LAST + 1, 3):
		_samples[m] = load("res://sounds/%d.wav" % m)
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 96
	_player.stream = poly
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "Piano")
	AudioServer.add_bus_effect(bus, _warmth)
	AudioServer.add_bus_effect(bus, _room)
	_warmth.cutoff_hz = 260.0
	_room.damping = 0.6
	_room.hipass = 0.15
	sound_like(0)
	_player.bus = "Piano"
	add_child(_player)
	_player.play()


## A better instrument has a hair more warmth and room, from 0 for the first to
## 5 for the last. The tone and the tuning are the same on all of them.
func sound_like(step: int) -> void:
	var bus := AudioServer.get_bus_index("Piano")
	AudioServer.set_bus_effect_enabled(bus, 0, step > 0)
	AudioServer.set_bus_effect_enabled(bus, 1, step > 0)
	_warmth.gain = 1.0 + 0.04 * step
	_room.room_size = 0.25 + 0.10 * step
	_room.wet = 0.018 * step


func note_on(midi: int, velocity: float, owner_name: String, volume: float, cents := 0.0) -> void:
	if volume <= 0.001:
		return
	note_off(midi, owner_name, true)
	var base := clampi(FIRST + 3 * roundi((midi - FIRST) / 3.0), FIRST, LAST)
	var db := lerpf(-26.0, -7.0, sqrt(clampf(velocity, 0, 1))) + linear_to_db(volume)
	var id: int = _player.get_stream_playback().play_stream(_samples[base], 0, db, pow(2.0, (midi - base + cents / 100.0) / 12.0))
	if id != AudioStreamPlaybackPolyphonic.INVALID_ID:
		_voices.append({"id": id, "m": midi, "who": owner_name, "db": db, "down": true, "free": false})


## A soft, short note a little off its pitch: what a miss sounds like. Several
## misses in a row fade out, so that a rough patch never turns into noise.
func sour_note(midi: int, misses_in_a_row: int, volume: float) -> void:
	note_on(midi, 0.32, "sour", volume * pow(0.62, misses_in_a_row - 1), -38.0 if randf() < 0.5 else 34.0)
	for v in _voices:
		if v.who == "sour" and v.m == midi and v.down:
			v["until"] = Time.get_ticks_msec() + 200


func note_off(midi: int, owner_name: String, now := false) -> void:
	for v in _voices:
		if v.m == midi and v.who == owner_name and v.down:
			v.down = false
		if now and v.m == midi and v.who == owner_name:
			v.free = true


func set_pedal(on: bool) -> void:
	_pedal = on


## Without a name it is for everything but the music in the menus, which goes on
## from one screen to the next.
func silence(owner_name := "") -> void:
	for v in _voices:
		if v.who == owner_name or (owner_name == "" and v.who != "menu"):
			v.down = false
			v.free = true


func _process(delta: float) -> void:
	if _voices.is_empty():
		return
	var pb: AudioStreamPlaybackPolyphonic = _player.get_stream_playback()
	var keep := []
	for v in _voices:
		if not pb.is_stream_playing(v.id):
			continue
		if v.has("until") and Time.get_ticks_msec() > v.until:
			v.down = false
		if not v.down and (v.free or not (_pedal and v.who == "you")):
			v.db -= RELEASE_DB * delta
			if v.db < -60:
				pb.stop_stream(v.id)
				continue
			pb.set_stream_volume(v.id, v.db)
		keep.append(v)
	_voices = keep
