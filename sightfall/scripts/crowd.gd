class_name Crowd
extends Node3D
## The people in the place, seen and heard. They go quiet when the playing is
## good and start to talk when it isn't. After the last note they take a moment.
## Then they cheer, clap or boo, and where people know how to behave a poor
## performance gets nothing at all. In the bedroom nobody is seen, see Reactions.
##
## Each is one upright picture, all of them drawn in one go, see
## shaders/crowd.gdshader. Where they sit and stand comes with the place.

const PEOPLE := {
	"sit": {"size": Vector2(1.08, 1.62), "poses": 5},
	"stand": {"size": Vector2(1.10, 2.20), "poses": 6},
	"rows": {"size": Vector2(5.82, 1.09), "poses": 4},
}
const FEET := {"sit": -0.10, "stand": -0.10, "rows": 0.45}  # where the picture begins, in metres above the ground
const SPOTS := 3  # small lights in every far row
const WARM := 0.22  # how much of the fire's light reaches them, to keep them dark against it
const TALK := -9.0  # decibels
const CLAPS := -5.0
const VOICES := -4.0
const SMALL := -6.0
## What a hall full of people who say nothing sounds like: seconds, sound.
const SILENCE := [[0.9, "cough_1"], [3.4, "creak"], [5.4, "cough_2"]]
const STILL := 8.0  # how long the silence lasts, in seconds
const NUMBERS := 8  # to a person: seated, standing or a whole row, x, y, z, who, mirrored, brightness, rank

var audience: Audience  # the performance they listen to, or nobody plays
var claps := 0.0  # how many clap now, 1 all of them
var hush := 0.0

var _groups: Array[MultiMeshInstance3D] = []
var _looks: Array[ShaderMaterial] = []
var _spots: ShaderMaterial
var _calm := 0.0  # follows how good it is, slowly
var _phones := 0.0  # the share of them who hold up a phone when it can't go better
var _clock := 0.0
var _left := 0.0  # how long they will go on clapping
var _chat := false  # they are not here, but they can write
var _still := 0.0  # how long nobody will say a word
var _due := []  # what is still to be heard in the silence
var _talk := AudioStreamPlayer.new()
var _hands := AudioStreamPlayer.new()
var _voices := AudioStreamPlayer.new()  # cheers, boos and crickets
var _small := AudioStreamPlayer.new()  # one person, one seat, one message, one rocket


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_talk)
	add_child(_hands)
	add_child(_voices)
	add_child(_small)
	_small.stream = AudioStreamPolyphonic.new()
	_small.stream.polyphony = 48


## people: the numbers that come with the place. share: how full it is. light:
## the color from the stage and the one behind them.
func fill(people: PackedFloat32Array, share: float, light: Dictionary) -> void:
	for old in _groups:
		old.queue_free()
	_groups = []
	_looks = []
	for kind in PEOPLE.size():
		var here := range(0, people.size(), NUMBERS).filter(func(i): return int(people[i]) == kind and people[i + 7] <= share)
		if here.is_empty():
			continue
		var name_: String = PEOPLE.keys()[kind]
		var size: Vector2 = PEOPLE[name_].size
		var card := QuadMesh.new()
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = card
		many.instance_count = here.size()
		var box := AABB()
		for n in here.size():
			var i: int = here[n]
			var at := Vector3(people[i + 1], people[i + 2] + FEET[name_], people[i + 3])
			var tall := lerpf(0.95, 1.06, people[i + 7])
			many.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(size.x, size.y, size.x) * tall), at))
			many.set_instance_custom_data(n, Color(people[i + 4] + 8.0 * people[i + 5], fposmod(people[i + 7] * 7.31 + people[i + 1] * 1.7, 1.0), people[i + 6], 0))
			box = AABB(at, Vector3.ZERO) if n == 0 else box.expand(at)
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/crowd.gdshader")
		look.render_priority = -10  # behind the flames
		look.set_shader_parameter("people", load("res://art/places/crowd_%s.png" % name_))
		look.set_shader_parameter("poses", float(PEOPLE[name_].poses))
		look.set_shader_parameter("columns", 1.0 if name_ == "rows" else 8.0)
		look.set_shader_parameter("front", light.front)
		look.set_shader_parameter("behind", light.behind)
		var group := MultiMeshInstance3D.new()
		group.multimesh = many
		group.material_override = look
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.custom_aabb = box.grow(2.5)
		add_child(group)
		_groups.append(group)
		_looks.append(look)
	_phones = light.get("phones", 0.0)
	_hold_lights(people, share)


## On the far hillside a person is only a dot, but a dot can hold up a light.
func _hold_lights(people: PackedFloat32Array, share: float) -> void:
	_spots = null
	var at: Array[Vector3] = []
	for i in range(0, people.size(), NUMBERS):
		if int(people[i]) == 2 and people[i + 7] <= share:
			for k in SPOTS:
				# Beside the middle of the row, which runs around the stage.
				var here := Vector3(people[i + 1], people[i + 2] + 1.55, people[i + 3])
				var along := Vector3(-here.z, 0, here.x).normalized()
				at.append(here + along * (_chance(i + k * 0.31) - 0.5) * 5.4 + Vector3(0, 0.35 * _chance(i * 3.7 + k), 0))
	if at.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = at.size()
	var box := AABB(at[0], Vector3.ZERO)
	for n in at.size():
		many.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * 0.11), at[n]))
		many.set_instance_custom_data(n, Color(_chance(n * 1.93), _chance(n * 0.77), 0, 0))
		box = box.expand(at[n])
	_spots = ShaderMaterial.new()
	_spots.shader = preload("res://shaders/spots.gdshader")
	_spots.render_priority = -8
	var group := MultiMeshInstance3D.new()
	group.multimesh = many
	group.material_override = _spots
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.custom_aabb = box.grow(3.0)
	add_child(group)
	_groups.append(group)


func _chance(a: float) -> float:
	return fposmod(sin(a * 12.9898 + 4.1) * 43758.5453, 1.0)


## sounds: which recordings, or nothing where they write instead.
func sound_like(sounds: String) -> void:
	_chat = sounds == ""
	_talk.stream = null if _chat else _round("talk_" + sounds)
	_hands.stream = null if _chat else _round("claps_" + sounds)


func _sound(name_: String) -> AudioStreamWAV:
	return load("res://sounds/crowd/%s.wav" % name_)


func _round(name_: String) -> AudioStreamWAV:
	var sound := _sound(name_)
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = roundi(sound.get_length() * sound.mix_rate)
	return sound


func listen(to: Audience) -> void:
	audience = to
	claps = 0.0
	_left = 0.0
	_still = 0.0
	_due = []
	_voices.stop()
	_small.stop()


## The audience has made up its mind.
func respond() -> void:
	if _chat or audience == null:
		return
	var place := audience.venue
	match audience.verdict:
		Audience.GREAT:
			_left = lerpf(6.0, 10.0, audience.claps) * (1.4 if place.has("fireworks") else 1.0)
			if place.has("cheer"):
				_call_out("cheer_" + place.cheer)
		Audience.FAIR:
			_left = 3.5
		Audience.POOR when place.poor == "boo":
			_call_out("boo_" + place.cheer)
		Audience.POOR:
			_still = STILL
			if place.poor == "crickets":
				_voices.stream = _round("crickets")
				_voices.play()
			else:
				_due = SILENCE.duplicate()


func _call_out(name_: String) -> void:
	_voices.stream = _sound(name_)
	_voices.play()


## One short sound among others. The higher the pitch, the friendlier.
func say(name_: String, pitch := 1.0, db := 0.0) -> void:
	var volume: float = App.settings.crowd_volume
	if volume <= 0.0:
		return
	if App.in_browser:  # it plays whole sounds, but doesn't mix them
		var one := AudioStreamPlayer.new()
		one.stream = _sound(name_)
		one.volume_db = linear_to_db(volume) + db
		one.pitch_scale = pitch
		one.finished.connect(one.queue_free)
		add_child(one)
		one.play()
		return
	if not _small.playing:
		_small.play()
	(_small.get_stream_playback() as AudioStreamPlaybackPolyphonic).play_stream(_sound(name_), 0.0, linear_to_db(volume) + db, pitch)


## What is heard of them. In practice view there is only the end.
func hear(practice: bool, delta: float) -> void:
	_left = maxf(0.0, _left - delta)
	_still = maxf(0.0, _still - delta)
	var goal := audience.claps if audience and _left > 0.0 else 0.0
	claps = lerpf(claps, goal, 1.0 - exp(-delta * (3.0 if goal > claps else 0.8)))
	# Once it is over they turn to each other again.
	var over := audience and audience.verdict >= 0 and _left == 0.0
	hush = lerpf(hush, 1.0 if _still > 0.0 else 0.4 if over else audience.hush if audience else 0.15, 1.0 - exp(-delta * (6.0 if _still > 0.0 else 1.2)))
	if _chat:
		return
	while _due and STILL - _still >= _due[0][0]:
		say(_due.pop_front()[1], randf_range(0.94, 1.06), SMALL)
	var volume: float = App.settings.crowd_volume
	_voices.volume_db = linear_to_db(maxf(volume, 0.001)) + VOICES
	if _voices.playing and audience and audience.verdict == Audience.POOR and audience.venue.poor == "crickets":
		_voices.volume_db += linear_to_db(maxf(0.001, minf(1.0, (STILL - _still) * 1.5) * lerpf(0.35, 1.0, minf(1.0, _still))))
	_loud(_hands, volume * claps, CLAPS)
	_loud(_talk, 0.0 if audience == null or practice else volume * pow(1.0 - hush, 1.6) * (1.0 - 0.8 * claps), TALK)


func _loud(player: AudioStreamPlayer, volume: float, db: float) -> void:
	if volume > 0.004 and not player.playing:
		player.play(randf() * player.stream.get_length())
	elif volume <= 0.004 and player.playing:
		player.stop()
	player.volume_db = linear_to_db(maxf(volume, 0.001)) + db


## The lane is wider for more keys. Whoever would stand in it is left out.
func keep_off(lane: Vector2) -> void:
	for look in _looks:
		look.set_shader_parameter("lane", lane)


## flame: the light of the fire. heat: how high it burns. flash: the light of
## what goes off in the sky.
func live(flame: Vector3, heat: float, delta: float, flash := Vector3.ZERO) -> void:
	_clock += delta
	var moved := smoothstep(0.55, 0.95, hush) * smoothstep(0.35, 0.75, heat)
	_calm = lerpf(_calm, moved, 1.0 - exp(-delta * 0.5))
	if _spots:
		_spots.set_shader_parameter("clock", _clock)
		_spots.set_shader_parameter("lit", lerpf(0.3, 1.0, _calm))
	for look in _looks:
		look.set_shader_parameter("clock", _clock)
		look.set_shader_parameter("talk", 0.72 * (1.0 - hush))
		look.set_shader_parameter("still", hush)
		look.set_shader_parameter("claps", clampf(claps * 1.3 - 0.05, 0.0, 1.0))
		look.set_shader_parameter("phones", _phones * _calm)
		look.set_shader_parameter("flame", flame * WARM)
		look.set_shader_parameter("burst", flash)
