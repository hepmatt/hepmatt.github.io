extends Node
## Plays the piano. Every third key was recorded with five strengths of touch,
## and the keys between borrow from the nearest, so playing softly is another
## sound and not only a quieter one. When a key goes up, its string is damped,
## the lowest ones slower, and the other strings ring on for a moment.
## Each voice belongs to an owner ("you" or "game") so the two never cut
## each other off.

const FIRST := 21
const LAST := 108
const TOUCHES := [0.35, 0.48, 0.635, 0.825]  # from here on the next recording is heard
const SOFTEST := -31.0  # decibels
const HARDEST := -2.5
const DAMPER := [80.0, 170.0]  # how fast it silences the lowest string and the high ones, in decibels per second
const NO_DAMPER := 90  # from here up the strings of a real piano have none
const RINGING := 6.0  # how fast the other strings calm down while the key is held, in decibels per second
const FEW := [1, 3]  # the touches that the demo in the browser brings, see browser/build.sh
## Every recording begins with a moment of silence. A note that is known a little
## ahead starts within it, so that it sounds at its time and not with the next
## picture on the screen.
const SILENCE := 0.1
const AHEAD := 0.07
## How much of the place is heard: how big it is, how much of it, how many
## milliseconds until the first wall answers.
const ROOMS := {
	"bedroom": [0.20, 0.05, 8.0],
	"bar": [0.42, 0.09, 14.0],
	"club": [0.56, 0.11, 20.0],
	"hall": [0.86, 0.21, 34.0],
	"bowl": [0.72, 0.08, 60.0],
}

var _samples: Array[Dictionary] = []  # for every touch, from the softest: the sound of a key
var _rings := {}
var _player := AudioStreamPlayer.new()
var _voices: Array = []
var _pedal := false
var _room := AudioEffectReverb.new()
var _warmth := AudioEffectLowShelfFilter.new()
var _by_browser := OS.has_feature("web")
var _from := FIRST
var _to := LAST
var _playing := {}  # id -> its player, only in a browser
var _idle: Array[AudioStreamPlayer] = []
var _last_id := 0
var _place := "bedroom"
var _step := 0
var _clock := 0.0  # seconds, in step with the pictures also while a movie is written


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if _by_browser:
		_load_few()
		return
	for touch in TOUCHES.size() + 1:
		_samples.append({})
		for m in range(FIRST, LAST + 1, 3):
			_samples[touch][m] = load("res://sounds/piano/%d_%d.res" % [m, touch])
	for m in range(FIRST, LAST + 1, 3):
		_rings[m] = load("res://sounds/piano/%d_r.res" % m)
	var poly := AudioStreamPolyphonic.new()
	poly.polyphony = 96
	_player.stream = poly
	# Both hands as hard as they can, or a sky full of fireworks: never more than the speakers can take.
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limit)
	var bus := AudioServer.bus_count
	AudioServer.add_bus(bus)
	AudioServer.set_bus_name(bus, "Piano")
	AudioServer.add_bus_effect(bus, _warmth)
	AudioServer.add_bus_effect(bus, _room)
	_warmth.cutoff_hz = 260.0
	_room.damping = 0.6
	_room.hipass = 0.15
	_hear()
	_player.bus = "Piano"
	add_child(_player)
	_player.play()


## A better instrument has a hair more warmth and room, from 0 for the first to
## 5 for the last. The tone and the tuning are the same on all of them.
func sound_like(step: int) -> void:
	_step = step
	_hear()


## Where the piano stands: a name in ROOMS.
func stand_in(place: String) -> void:
	_place = place
	_hear()


func _hear() -> void:
	if _by_browser:
		return
	var room: Array = ROOMS[_place]
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("Piano"), 0, _step > 0)
	_warmth.gain = 1.0 + 0.04 * _step
	_room.room_size = minf(room[0] + 0.02 * _step, 0.95)
	_room.wet = room[1] + 0.006 * _step
	_room.predelay_msec = room[2]


## wait: in how many seconds it is due, up to AHEAD.
func note_on(midi: int, velocity: float, owner_name: String, volume: float, cents := 0.0, wait := 0.0) -> void:
	if volume <= 0.001:
		return
	wait = clampf(wait, 0.0, AHEAD)
	var due := _clock + wait
	# How far away the next sound is that can still be changed. A movie takes them picture by picture.
	var mix := 0.0 if _by_browser or OS.has_feature("movie") else AudioServer.get_time_to_next_mix()
	for v in _voices:
		if v.m == midi and v.who == owner_name and not v.free:
			v["cut"] = due
	velocity = clampf(velocity, 0.0, 1.0)
	var base := clampi(FIRST + 3 * roundi((midi - FIRST) / 3.0), _from, _to)
	var db := lerpf(SOFTEST, HARDEST, pow(velocity, 0.42)) + linear_to_db(volume)
	var pitch := pow(2.0, (midi - base + cents / 100.0) / 12.0)
	# No finger comes down twice in the same way.
	var id := _play(_samples[TOUCHES.bsearch(velocity + randf_range(-0.02, 0.02))][base], db + randf_range(-0.4, 0.4), pitch, SILENCE - maxf(0.0, wait - mix) * pitch)
	if id != AudioStreamPlaybackPolyphonic.INVALID_ID:
		_voices.append({"id": id, "m": midi, "who": owner_name, "db": db, "down": true, "free": false, "ring": _rings[base], "pitch": pitch, "since": due})


func _play(sound: AudioStream, db: float, pitch: float, from := 0.0) -> int:
	if not _by_browser:
		return _player.get_stream_playback().play_stream(sound, from, db, pitch)
	if _playing.size() >= 64:
		return AudioStreamPlaybackPolyphonic.INVALID_ID
	var one: AudioStreamPlayer = _idle.pop_back() if _idle else AudioStreamPlayer.new()
	if one.get_parent() == null:
		one.playback_type = AudioServer.PLAYBACK_TYPE_SAMPLE
		add_child(one)
	one.stream = sound
	one.volume_db = db
	one.pitch_scale = pitch
	one.play(from)
	_last_id += 1
	_playing[_last_id] = one
	return _last_id


## A browser starts whole sounds on time, also while a picture takes long. Sound
## mixed by the game itself would stutter there. It has no room and no warmth.
func _load_few() -> void:
	for m in range(FIRST, LAST + 1, 3):
		if ResourceLoader.exists("res://sounds/piano/%d_%d.res" % [m, FEW[0]]):
			_from = mini(_from, m) if _rings else m
			_to = m
			_rings[m] = load("res://sounds/piano/%d_r.res" % m)
	for touch in TOUCHES.size() + 1:
		_samples.append({})
		var near: int = FEW[0] if touch <= FEW[0] else FEW[1]
		for m in _rings:
			_samples[touch][m] = load("res://sounds/piano/%d_%d.res" % [m, near])


func _still_sounds(id: int) -> bool:
	return _playing[id].playing if _by_browser else _player.get_stream_playback().is_stream_playing(id)


func _fade(id: int, db: float) -> void:
	if _by_browser:
		_playing[id].volume_db = db
	else:
		_player.get_stream_playback().set_stream_volume(id, db)


func _stop(id: int) -> void:
	if _by_browser:
		_playing[id].stop()
	else:
		_player.get_stream_playback().stop_stream(id)


## A soft, short note a little off its pitch: what a miss sounds like. Several
## misses in a row fade out, so that a rough patch never turns into noise.
func sour_note(midi: int, misses_in_a_row: int, volume: float) -> void:
	note_on(midi, 0.32, "sour", volume * pow(0.62, misses_in_a_row - 1), -38.0 if randf() < 0.5 else 34.0)
	for v in _voices:
		if v.who == "sour" and v.m == midi and v.down:
			v["until"] = _clock + 0.2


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
	_clock += delta
	for id in _playing.keys():
		if not _playing[id].playing:
			_idle.append(_playing[id])
			_playing.erase(id)
	if _voices.is_empty():
		return
	var keep := []
	for v in _voices:
		if (_by_browser and not _playing.has(v.id)) or not _still_sounds(v.id):
			continue
		if v.has("until") and _clock > v.until:
			v.down = false
		if v.has("cut") and _clock >= v.cut:
			v.down = false
			v.free = true
		var rings_on: bool = (_pedal and v.who == "you") or (v.m >= NO_DAMPER and v.who != "sour")
		if not v.down and (v.free or not rings_on):
			if v.ring and not v.free:
				var db: float = v.db - RINGING * (_clock - v.since)
				if db > -50.0:
					_play(v.ring, db, v.pitch)
			v.ring = null
			v.db -= remap(clampi(v.m, 28, 64), 28, 64, DAMPER[0], DAMPER[1]) * delta
			if v.db < -60:
				_stop(v.id)
				continue
			_fade(v.id, v.db)
		keep.append(v)
	_voices = keep
