extends Node3D
## The place everything happens in, one of those in Career. It stays loaded
## between screens, so moving from the menu to a song is a camera move and not a
## cut.
##
## The places, the instruments and the performer come from Blender with their light
## already worked out, see shaders/baked.gdshaderinc. Lights here only reach the
## lane and the keys. In practice view none of that is drawn.

const PLAY := "play"
const MENU := "menu"
const LOOK := "look"
const PLACE := "place"
const FINALE := "finale"
const NARROW := 26.0  # field of view in practice view
const DARK := Color(0.004, 0.006, 0.006)
const SLATE := Color(0.045, 0.062, 0.068)
const HALL := 1.5  # brightness of the light from Blender
## lamps: the light on the performer and the instrument against that in the
## hall, in which they come from Blender. haze: how soon things fade away in the
## distance. sounds: which recordings of the listeners, none for a chat. phones:
## the share of them who hold one up when it can't go better. front, behind:
## the light on the listeners. eye, at: where the camera stands and looks to while the place is
## being chosen, from the performer's seat. webcam: where the stream comes from,
## in metres. end_eye, end_at, sky: the same for the end of a great performance,
## and the part of the sky the fireworks open in.
const LOOKS := {
	"bedroom": {"lamps": Vector3(0.69, 0.68, 0.73), "dark": Color(0.012, 0.018, 0.04), "haze": 0.0004, "sounds": "", "front": Vector3.ZERO, "behind": Vector3.ZERO, "beam": false, "eye": Vector3(2.33, 7.29, 15.19), "at": Vector3(-3.26, 2.33, -5.27), "webcam": Vector3(1.42, 0.80, 1.12)},
	"bar": {"lamps": Vector3(0.78, 0.62, 0.55), "dark": DARK, "haze": 0.001, "beam": false, "sounds": "few", "front": Vector3(0.26, 0.15, 0.075), "behind": Vector3(0.42, 0.22, 0.10), "eye": Vector3(1.71, 6.98, 14.72), "at": Vector3(-7.6, 1.92, -5.27)},
	"club": {"lamps": Vector3(0.65, 0.60, 0.59), "dark": DARK, "haze": 0.001, "beam": false, "sounds": "many", "phones": 0.22, "front": Vector3(0.05, 0.036, 0.05), "behind": Vector3(0.20, 0.12, 0.62), "eye": Vector3(1.4, 6.2, 14.57), "at": Vector3(-8.2, 1.3, -5.89)},
	"bowl": {"lamps": Vector3(1.14, 1.04, 1.02), "dark": Color(0.006, 0.009, 0.022), "haze": 0.0003, "beam": false, "sounds": "far", "front": Vector3(0.05, 0.032, 0.022), "behind": Vector3(0.13, 0.17, 0.42), "eye": Vector3(2.79, 7.75, 16.43), "at": Vector3(-6.9, 2.8, -6.82),
		"end_eye": Vector3(2.79, 4.6, 18.4), "end_at": Vector3(-6.9, 8.2, -6.82), "sky": AABB(Vector3(-175, 44, -175), Vector3(143, 48, 45))},
	"hall": {"lamps": Vector3.ONE, "dark": DARK, "haze": 0.008, "beam": true, "sounds": "hall", "front": Vector3(0.045, 0.028, 0.018), "behind": Vector3(0.34, 0.23, 0.12), "eye": Vector3(1.61, 6.39, 13.48), "at": Vector3(-7.6, 2.2, -4.0)},
}

var lane := Lane.new()
var fire := Fire.new()
var pianist := Pianist.new()
var crowd := Crowd.new()
var place := 0  # the number in Career.VENUES
var now := 0.0  # where the song is, for the pianist
var mood: Mood
var level := "Low"
var practice := false  # only what is needed to read and play
var clear_top := 0.08  # share of the screen that the header and the sheet cover
var slow := false  # even the coarsest picture is too much for this computer
var turn := 0.4  # from which side the performer is seen while choosing a look
var blaze := 0.35  # how high the fire burns while choosing
var back := false  # the camera stands back, to have the whole instrument in sight
var _back := 0.0

var _camera := Camera3D.new()
var _lens := CameraAttributesPractical.new()
var _soft := false  # the far end of the shop's picture is out of focus
var _world := Environment.new()
var _beam := SpotLight3D.new()
var _fill := DirectionalLight3D.new()
var _desk := OmniLight3D.new()
var _lamps: Array = []
var _set: Node3D
var _share := -1.0  # how full the place is
var _instrument: Instrument
var _playing := ""  # the name of the instrument
var _baked: Array = []  # the materials that carry light from Blender
var _near_menu := 1.0
var _band := Node3D.new()
var _shot := MENU
var _clock := 0.0
var _frames := 0
var _spent := 0.0
var _heat := 0.12
var _glints := Glints.new()
var _beams := Beams.new()
var _fireworks := Fireworks.new()
var _strain := 0.0
var _view := Transform3D()
var _song: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_world()
	add_child(lane)
	add_child(fire)
	add_child(_band)
	# In the tree from the start, also without a hall. Left outside, the stars
	# outlive the renderer and the program crashes as it closes.
	_band.add_child(pianist)
	_band.add_child(crowd)
	_band.add_child(_beams)
	add_child(_fireworks)
	_fireworks.heard = crowd.say
	place = Career.at(App.scores)
	crowd.sound_like(_look().sounds)
	Synth.stand_in(Career.VENUES[place].art)
	pianist.rotation.y = -1.05
	pianist.add_child(_glints)
	add_child(_camera)
	_lens.dof_blur_amount = 0.0
	_lens.dof_blur_far_distance = 60.0
	_lens.dof_blur_far_transition = 14.0
	_camera.attributes = _lens
	_camera.far = 1600.0  # the sky of the bowl grows with the lane
	lane.build(48, 71)
	set_practice(App.settings.view == "Practice")
	Synth.sound_like(Goods.find(App.settings.look.Instrument).voice)
	Music.changed.connect(func():
		if _in_menus():
			_perform(Music.notes))
	_view = _wanted()


## The keys at a place on the screen, the one that is meant first. On a phone also
## those just beside it.
func keys_at(on_screen: Vector2) -> Array:
	return lane.keys_hit(_camera.project_ray_origin(on_screen), _camera.project_ray_normal(on_screen), App.on_phone)


# --- Quality ----------------------------------------------------------------

## The hall is only loaded once it is wanted, to spare a small memory.
func set_practice(on: bool) -> void:
	practice = on
	slow = false
	if not on and _set == null:
		_build_set()
		dress()
		pianist.follow(_song)
	_band.visible = not on
	fire.visible = not on
	lane.finish(on)
	set_level(App.graphics())


## Low is made for the built-in graphics of a small laptop. High needs the
## Forward+ renderer, which App starts the program with.
func set_level(name_: String) -> void:
	level = name_
	var view := get_viewport()
	var rich := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var high := level == "High"
	var low := level == "Low"
	_world.background_color = SLATE if practice else _look().dark
	_world.fog_enabled = not practice
	_world.fog_density = _look().haze
	view.scaling_3d_scale = 0.75 if low and not practice else 1.0
	view.msaa_3d = Viewport.MSAA_4X if high else (Viewport.MSAA_DISABLED if low and not practice else Viewport.MSAA_2X)
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA if rich and not low else Viewport.SCREEN_SPACE_AA_DISABLED
	_soft = high and rich and not practice
	_world.glow_enabled = not low and not practice
	_world.ssr_enabled = high and rich and not practice
	_world.ssao_enabled = high and rich and not practice
	_world.volumetric_fog_enabled = high and rich and not practice
	_beam.visible = high and rich and not practice and _look().beam
	fire.thin({"Low": 0.75, "Medium": 0.62, "High": 0.6}[level])
	for i in _lamps.size():
		_lamps[i].visible = not practice and (not low or i < 2)
	fire.build(lane.width / 2, {"Low": 11, "Medium": 18, "High": 26}[level], {"Low": 0, "Medium": 90, "High": 260}[level])


# --- Building ---------------------------------------------------------------

func _build_world() -> void:
	var sky := Sky.new()
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/hall.gdshader")
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_world.background_mode = Environment.BG_COLOR
	_world.background_color = DARK
	_world.sky = sky
	_world.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_world.ambient_light_energy = 2.2
	_world.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_world.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world.tonemap_white = 4.0
	_world.glow_intensity = 0.55
	_world.glow_bloom = 0.03
	_world.glow_hdr_threshold = 1.0
	_world.fog_enabled = true
	_world.fog_light_color = Color(0.02, 0.03, 0.03)
	_world.ssr_max_steps = 48
	_world.volumetric_fog_density = 0.0028
	_world.volumetric_fog_albedo = Color(0.8, 0.85, 0.85)
	_world.volumetric_fog_length = 50.0
	var env := WorldEnvironment.new()
	env.environment = _world
	add_child(env)

	_fill.rotation = Vector3(-0.9, 0.5, 0)
	_fill.light_color = Color(0.72, 0.84, 0.9)
	_fill.light_energy = 0.7
	add_child(_fill)
	# Only seen in the haze, on its way to the piano.
	_beam.light_color = Color(1.0, 0.82, 0.62)
	_beam.light_energy = 11.0
	_beam.light_cull_mask = 0
	_beam.spot_range = 60.0
	_beam.spot_angle = 18.0
	_beam.spot_attenuation = 0.6
	add_child(_beam)
	# A reading light over the keys.
	_desk.light_color = Color(1.0, 0.93, 0.84)
	_desk.light_energy = 3.2
	_desk.omni_range = 12.0
	_desk.light_specular = 0.3
	add_child(_desk)
	for i in 4:
		var o := OmniLight3D.new()
		o.light_color = Color(1.0, 0.42, 0.13)
		o.omni_range = 13.0
		o.omni_attenuation = 1.2
		add_child(o)
		_lamps.append(o)

func _build_set() -> void:
	_set = load("res://art/places/%s.scn" % Career.VENUES[place].art).instantiate()
	_band.add_child(_set)
	_share = -1.0
	_let_in()
	_beams.fill(_set.get_meta("beams", PackedFloat32Array()))


## As many people as come today, see Career.draw(), but never an empty room.
func _let_in() -> void:
	var share := maxf(0.3, Career.draw(App.scores, place) / float(Career.VENUES[place].crowd[1]))
	if _set and not is_equal_approx(share, _share):
		_share = share
		crowd.fill(_set.get_meta("people", PackedFloat32Array()), share, _look())


func _look() -> Dictionary:
	return LOOKS[Career.VENUES[place].art]


## Another place. Only one is in memory at a time.
func move_to(i: int) -> void:
	if i == place:
		return
	place = i
	crowd.sound_like(_look().sounds)
	Synth.stand_in(Career.VENUES[place].art)
	if _set == null:
		return
	_band.remove_child(_set)
	_set.free()
	_build_set()
	dress()
	set_level(level)


## Shows the performer and the instrument as they are chosen, or as they are
## tried on in the shop. With only a new color nothing has to be loaded.
func dress(look: Dictionary = App.settings.look, only_colors := false) -> void:
	if _set == null:
		return
	if only_colors:
		Wardrobe.tint(pianist.body, look)
	else:
		pianist.seat(Wardrobe.dress(look))
		_glints.wear(pianist.body, Goods.WORN.filter(func(slot): return Goods.find(look[slot]).has("gems")).map(func(slot): return pianist.body.get_node(slot)))
		_put_instrument(look)
	_baked = [_set.get_node("Bench").mesh.surface_get_material(0)] + _instrument.materials
	for part in pianist.body.get_children():
		_baked.append(part.material_override)
	for look_ in _baked:
		look_.set_shader_parameter("lamps", HALL * _look().lamps)
	for part in _set.get_children():
		if part.name != "Bench":
			_baked.append(part.mesh.surface_get_material(0))
			_baked[-1].set_shader_parameter("lamps", HALL * Vector3.ONE)


## Another instrument, or the same in another finish.
func _put_instrument(look: Dictionary) -> void:
	var it := Goods.find(look.Instrument)
	if _instrument:
		_instrument.queue_free()
	_instrument = Instrument.new(look.Instrument, look.Finish)
	_band.add_child(_instrument)
	Instrument.lacquer(_set.get_node("Bench").mesh.surface_get_material(0), "bench", look.Finish if it.lacquer else "Black")
	for place in ["play", "menu"]:
		_set.get_node("FloorNear").mesh.surface_get_material(0).set_shader_parameter("shade_" + place, Instrument.picture(it.parts[0] + "_floor_" + place))
	pianist.keys = Vector2i(it.keys[0], it.keys[1])
	if _playing != look.Instrument:
		_playing = look.Instrument
		Synth.sound_like(it.voice)
		pianist.follow(_song)


# --- Screens ----------------------------------------------------------------

## Where the selected song is heard, and the performer plays it.
func _in_menus() -> bool:
	return _shot in [MENU, LOOK, PLACE]


func show_menu() -> void:
	_shot = MENU
	mood = null
	_play_along()
	lane.hide_notes()


## The camera stands back to show the place itself.
func show_place() -> void:
	_shot = PLACE
	mood = null
	_play_along()
	lane.hide_notes()
	if practice:
		set_practice(false)


## The camera goes around the performer. Practice view has none, so the hall is
## there for as long as this lasts.
func show_look() -> void:
	_shot = LOOK
	mood = null
	_play_along()
	lane.hide_notes()
	if practice:
		set_practice(false)


## listeners: only for a performance that counts.
func show_song(from: int, to: int, names: Array, colorful: bool, played: Mood, notes: Array, listeners: Audience = null) -> void:
	_shot = PLAY
	mood = played
	Music.stop()
	_perform(notes, listeners)
	lane.build(from, to, names, colorful)
	set_level(level)


## The bowl says thank you. The camera steps back for the sky, also in practice
## view, because this is what the whole way was for. how and budget: 0 to 1, see
## Fireworks. Returns how many seconds it takes.
func show_finale(how: float, budget: float) -> float:
	_shot = FINALE
	lane.hide_notes()
	if practice:
		set_practice(false)
	var sky: AABB = _look().sky
	_fireworks.build(level)
	return _fireworks.start(how, budget, AABB(_band.position + sky.position, sky.size), _band.position + sky.position + Vector3(sky.size.x / 2, -sky.position.y, 0))


## Where the webcam is on the screen, or INF where there is none.
func webcam() -> Vector2:
	if practice or _set == null or not _look().has("webcam"):
		return Vector2.INF
	return _camera.unproject_position(_band.to_global(_look().webcam))


## The right edge of the lane on the screen, this share of its length away from
## the keys, and how many pixels a unit takes there.
func beside_lane(share: float) -> Vector3:
	var at := lane.to_global(Vector3(lane.width / 2, 0.0, -share * Lane.REACH))
	var here := _camera.unproject_position(at)
	return Vector3(here.x, here.y, here.distance_to(_camera.unproject_position(at + _camera.global_basis.x)))


func _play_along() -> void:
	Music.play(App.song)
	_perform(Music.notes)


func _perform(notes: Array, listeners: Audience = null) -> void:
	crowd.listen(listeners)
	_fireworks.stop()
	_let_in()
	_song = notes
	if _set:
		pianist.follow(notes)


func _wanted() -> Transform3D:
	var k := pow(lane.width / 9.2, 0.72)
	if App.on_phone and _shot == PLAY:
		return _wanted_for_fingers()
	if practice:
		return _wanted_over_keys()
	if _shot == LOOK:
		return _wanted_around()
	if _shot == MENU:
		return Transform3D(Basis(), _band.position + Vector3(-1.2, 4.6, 10.2)).looking_at(_band.position + Vector3(-6.2, 1.5, -0.6))
	if _shot == FINALE:
		return Transform3D(Basis(), _band.position + _look().end_eye).looking_at(_band.position + _look().end_at)
	if _shot == PLACE:
		return Transform3D(Basis(), _band.position + _look().eye).looking_at(_band.position + _look().at)
	var eye := Vector3(2.3 * k, 7.0 * k, 7.5 * k + lane.key_length())
	return Transform3D(Basis(Vector3.RIGHT, -0.337), eye)


## Beside the panel with the choices, which covers the left of the screen.
func _wanted_around() -> Transform3D:
	var middle := _band.position + _band.scale.x * (pianist.transform * Vector3(0.12 * _back, 0.80, 0.30 - 0.25 * _back))
	var away := _band.scale.x * Vector3(0.0, 0.42, 2.25).rotated(Vector3.UP, turn) * (1.0 + 0.35 * _back)
	var view := Transform3D(Basis(), middle + away).looking_at(middle)
	return view.translated_local(Vector3(-0.42 * _band.scale.x * (1.0 + 0.35 * _back), 0, 0))


## On a phone the keys are for fingers: as wide as the screen, and more than a
## third of its height.
func _wanted_for_fingers() -> Transform3D:
	var screen := get_viewport().get_visible_rect().size
	var half := deg_to_rad(_camera.fov) / 2
	var front := lane.key_length() + 0.25
	var away := (lane.width / 2 + 0.6) / (0.96 * tan(half) * screen.x / screen.y) / cos(half)
	var steep := 0.436
	return Transform3D(Basis(Vector3.RIGHT, -steep), Vector3(0, away * sin(steep + half), front + away * cos(steep + half)))


## In practice view the lane fills the free part of the screen, from the sheet
## music down to the front of the keys, seen from high up and far off so that
## notes keep nearly the same size all the way.
func _wanted_over_keys() -> Transform3D:
	var screen := get_viewport().get_visible_rect().size
	var half := deg_to_rad(NARROW) / 2
	var share := clampf(lerpf(0.60, 0.90, (lane.width - 9.2) / 7.8), 0.6, 0.9)
	var top := 1.0 - 2.0 * clear_top
	var front := lane.key_length() + 0.25
	var away := lane.width / 2 / (share * screen.x / screen.y * sin(half))
	var steep := 0.7
	var step := 0.35
	var eye := Vector3()
	for i in 24:
		# As steep as it takes to bring the far end of the lane to the top.
		eye = Vector3(0, away * sin(steep + half), front + away * cos(steep + half))
		var far_at := tan(steep - atan2(eye.y, eye.z + Lane.REACH * 0.96)) / tan(half)
		steep += step if far_at < top else -step
		step *= 0.6
	if _shot == MENU:
		eye += Vector3(-lane.width * 1.15, away * 0.45, away * 0.6)
	return Transform3D(Basis(Vector3.RIGHT, -steep), eye)


## A chip that can't keep up gets a coarser picture before it gets a slow one.
## Notes are timed by the clock either way.
func _watch_speed(delta: float) -> void:
	if _shot != PLAY or get_tree().paused:
		_frames = 0
		_spent = 0.0
		return
	_frames += 1
	_spent += delta
	if _spent < 3.0:
		return
	var rate := _frames / _spent
	_frames = 0
	_spent = 0.0
	if rate > 42.0:
		slow = false
		return
	if App.settings.graphics == "" and level != "Low" and not practice:
		set_level("Low")
	elif (level == "Low" or practice) and get_viewport().scaling_3d_scale > 0.5:
		get_viewport().scaling_3d_scale -= 0.12
	elif rate < 30.0:
		slow = true


func _process(delta: float) -> void:
	_watch_speed(delta)
	_clock += delta
	var on: bool = App.settings.background
	if mood:
		mood.update(delta)
	var heat := mood.heat if mood and on else 0.1 if _shot == PLAY else blaze if _shot == LOOK else 0.35
	_heat = lerpf(_heat, heat, 1.0 - exp(-delta * 2.0))
	_strain = lerpf(_strain, mood.strain if mood and on else 0.0, 1.0 - exp(-delta * 3.0))
	_desk.position = Vector3(0, 4.5, lane.key_length() + 1.5)
	crowd.hear(practice, delta)
	_fireworks.live(delta)
	if practice:
		lane.show_heat(0.35, 0.0)
	else:
		_light_stage(delta)
	_back = lerpf(_back, 1.0 if back else 0.0, 1.0 - exp(-delta * 3.0))
	var goal := _wanted()
	_view = _view.interpolate_with(goal, 1.0 - exp(-delta * 2.6))
	_camera.transform = _view
	# In the shop the room behind the performer goes soft, as in a portrait.
	_lens.dof_blur_far_distance = lerpf(_lens.dof_blur_far_distance, _band.scale.x * 3.6 if _shot == LOOK else 60.0, 1.0 - exp(-delta * 2.6))
	_lens.dof_blur_far_enabled = _soft and _lens.dof_blur_amount > 0.004
	_lens.dof_blur_amount = lerpf(_lens.dof_blur_amount, 0.05 if _shot == LOOK else 0.0, 1.0 - exp(-delta * 2.6))
	_camera.fov = lerpf(_camera.fov, NARROW if practice else 50.0, 1.0 - exp(-delta * 2.6))


func _light_stage(delta: float) -> void:
	lane.show_heat(_heat, _strain)
	fire.burn(_heat, _strain, delta)
	var warm := Color(1.0, 0.42, 0.13).lerp(Color(0.25, 0.45, 0.9), _strain)
	for i in _lamps.size():
		var flick := 1.0 + 0.16 * sin(_clock * 9.0 + i * 2.1) * sin(_clock * 5.3 + i) + 0.08 * sin(_clock * 17.0 + i * 4.0)
		_lamps[i].light_color = warm
		_lamps[i].light_energy = (0.8 + 4.5 * _heat) * flick
		_lamps[i].position = Vector3((lane.width / 2 + 0.9) * (1 if i % 2 else -1), 1.6 + _heat, -3.5 if i < 2 else -15.0)
	_light_hall(warm, delta)
	var k := pow(lane.width / 9.2, 0.72)
	_band.position = Vector3(lane.width / 2 + 3.6 * k, -1.6, -5.0 * k)
	_band.scale = Vector3.ONE * 3.1 * k
	crowd.keep_off(Vector2(-lane.width / 2 - 1.05 * k, -Lane.REACH - 0.6 * k))
	if _beam.visible:
		_beam.look_at_from_position(_band.position + _band.scale.x * Vector3(2.6, 6.6, 4.6), _band.position + _band.scale.x * Vector3(0.55, 0.5, -0.35))
	pianist.move(Music.now if _in_menus() else now, _heat, delta)
	_glints.shine(_heat, delta)
	_instrument.burn(_heat)
	crowd.visible = _shot != LOOK
	if _set.has_node("Front"):  # in the way of the camera that goes around
		_set.get_node("Front").visible = _shot != LOOK


## The fire flickers over everything in the hall. Reflections belong to a place
## of the camera, so they change over while it moves.
func _light_hall(warm: Color, delta: float) -> void:
	var goal := 0.0 if _shot == PLAY else 1.0
	_near_menu = lerpf(_near_menu, goal, 1.0 - exp(-delta * 2.6))
	if absf(_near_menu - goal) < 0.01:
		_near_menu = goal
	var flick := 1.0 + 0.10 * sin(_clock * 9.0) * sin(_clock * 5.3) + 0.05 * sin(_clock * 17.0)
	var flame := warm.srgb_to_linear() * (0.05 + 0.75 * _heat) * flick * HALL
	for look in _baked:
		look.set_shader_parameter("view", _near_menu)
		look.set_shader_parameter("flame", Vector3(flame.r, flame.g, flame.b))
		look.set_shader_parameter("heat", _heat)
		look.set_shader_parameter("burst", _fireworks.flash * 0.22)
	crowd.live(Vector3(flame.r, flame.g, flame.b), _heat, delta, _fireworks.flash * 0.16)
	_beams.live(_heat, delta)
