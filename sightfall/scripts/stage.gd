extends Node3D
## The hall everything happens in. It stays loaded between screens, so moving
## from the menu to a song is a camera move and not a cut.

const PLAY := "play"
const MENU := "menu"

var lane := Lane.new()
var fire := Fire.new()
var pianist := Pianist.new()
var now := 0.0  # where the song is, for the pianist
var mood: Mood
var level := "Low"

var _camera := Camera3D.new()
var _world := Environment.new()
var _key_light := SpotLight3D.new()
var _back_light := SpotLight3D.new()
var _fill := DirectionalLight3D.new()
var _desk := OmniLight3D.new()
var _lamps: Array = []
var _curtain := MeshInstance3D.new()
var _velvet: ShaderMaterial
var _ground := MeshInstance3D.new()
var _band := Node3D.new()
var _shot := MENU
var _clock := 0.0
var _frames := 0
var _spent := 0.0
var _heat := 0.12
var _strain := 0.0
var _view := Transform3D()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_world()
	add_child(lane)
	add_child(fire)
	add_child(_band)
	_build_piano()
	add_child(_camera)
	_camera.far = 90.0
	lane.build(48, 71)
	set_level(App.graphics())
	_view = _wanted()


# --- Quality ----------------------------------------------------------------

## Low is made for the built-in graphics of a small laptop. High needs the
## Forward+ renderer, which App starts the program with.
func set_level(name_: String) -> void:
	level = name_
	var view := get_viewport()
	var rich := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var high := level == "High"
	var low := level == "Low"
	view.scaling_3d_scale = 0.75 if low else 1.0
	view.msaa_3d = Viewport.MSAA_4X if high else (Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X)
	_world.glow_enabled = not low
	_world.ssr_enabled = high and rich
	_world.ssao_enabled = high and rich
	_world.volumetric_fog_enabled = high and rich
	_key_light.shadow_enabled = not low
	# Without the haze of the richer renderer the hall needs more light.
	_world.tonemap_exposure = 1.0 if rich else 1.55
	fire.thin({"Low": 0.75, "Medium": 0.62, "High": 0.6}[level])
	_back_light.visible = not low
	for i in _lamps.size():
		_lamps[i].visible = not low or i < 2
	fire.build(lane.width / 2, {"Low": 11, "Medium": 18, "High": 26}[level])


# --- Building ---------------------------------------------------------------

func _build_world() -> void:
	var sky := Sky.new()
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/hall.gdshader")
	sky.sky_material = look
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_world.background_mode = Environment.BG_COLOR
	_world.background_color = Color(0.004, 0.006, 0.006)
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
	_world.fog_density = 0.008
	_world.ssr_max_steps = 48
	_world.volumetric_fog_density = 0.004
	_world.volumetric_fog_albedo = Color(0.8, 0.85, 0.85)
	_world.volumetric_fog_length = 50.0
	var env := WorldEnvironment.new()
	env.environment = _world
	add_child(env)

	_fill.rotation = Vector3(-0.9, 0.5, 0)
	_fill.light_color = Color(0.72, 0.84, 0.9)
	_fill.light_energy = 0.7
	add_child(_fill)
	for l in [_key_light, _back_light]:
		add_child(l)
	_key_light.light_color = Color(1.0, 0.82, 0.62)
	_key_light.light_energy = 11.0
	_key_light.spot_range = 40.0
	_key_light.spot_angle = 24.0
	_key_light.spot_attenuation = 0.6
	_key_light.shadow_bias = 0.25
	_key_light.shadow_normal_bias = 4.0
	_key_light.shadow_blur = 1.5
	_back_light.light_color = Color(0.5, 0.75, 0.95)
	_back_light.light_energy = 14.0
	_back_light.light_specular = 0.15
	_back_light.spot_range = 40.0
	_back_light.spot_angle = 30.0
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

	var velvet := ShaderMaterial.new()
	velvet.shader = preload("res://shaders/velvet.gdshader")
	_velvet = velvet
	_curtain.mesh = Shapes.curtain(110.0, 30.0, 44, 1.9)
	_curtain.material_override = velvet
	_curtain.position = Vector3(0, -1.6, -36)
	_curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curtain)
	var boards := StandardMaterial3D.new()
	boards.albedo_color = Color(0.035, 0.022, 0.014)
	boards.roughness = 0.24
	boards.clearcoat_enabled = true
	boards.clearcoat = 0.4
	var plane := PlaneMesh.new()
	plane.size = Vector2(110, 90)
	_ground.mesh = plane
	_ground.material_override = boards
	_ground.position = Vector3(0, -1.6, -8)
	add_child(_ground)


func _build_piano() -> void:
	var grand: Node3D = load("res://art/piano.glb").instantiate()
	_band.add_child(grand)
	_band.add_child(pianist)


# --- Screens ----------------------------------------------------------------

func show_menu() -> void:
	_shot = MENU
	mood = null
	pianist.follow([])
	lane.hide_notes()


func show_song(from: int, to: int, names: Array, colorful: bool, played: Mood, notes: Array) -> void:
	_shot = PLAY
	mood = played
	pianist.follow(notes)
	lane.build(from, to, names, colorful)
	set_level(level)


func _wanted() -> Transform3D:
	var k := pow(lane.width / 9.2, 0.72)
	if _shot == MENU:
		return Transform3D(Basis(), _band.position + Vector3(-1.2, 4.6, 10.2)).looking_at(_band.position + Vector3(-6.2, 1.5, -0.6))
	var eye := Vector3(2.3 * k, 7.0 * k, 7.5 * k + lane.key_length())
	return Transform3D(Basis(Vector3.RIGHT, -0.337), eye)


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
		return
	if App.settings.graphics == "" and level != "Low":
		set_level("Low")
	elif level == "Low" and get_viewport().scaling_3d_scale > 0.5:
		get_viewport().scaling_3d_scale -= 0.12


func _process(delta: float) -> void:
	_watch_speed(delta)
	_clock += delta
	var on: bool = App.settings.background
	if mood:
		mood.update(delta)
	var heat := mood.heat if mood and on else 0.35 if _shot == MENU else 0.1
	_heat = lerpf(_heat, heat, 1.0 - exp(-delta * 2.0))
	_strain = lerpf(_strain, mood.strain if mood and on else 0.0, 1.0 - exp(-delta * 3.0))
	lane.show_heat(_heat, _strain)
	fire.burn(_heat, _strain, delta)
	_velvet.set_shader_parameter("fire", _heat * (1.0 + 0.08 * sin(_clock * 7.0) * sin(_clock * 4.1)))
	_velvet.set_shader_parameter("cold", _strain)
	var warm := Color(1.0, 0.42, 0.13).lerp(Color(0.25, 0.45, 0.9), _strain)
	for i in _lamps.size():
		var flick := 1.0 + 0.16 * sin(_clock * 9.0 + i * 2.1) * sin(_clock * 5.3 + i) + 0.08 * sin(_clock * 17.0 + i * 4.0)
		_lamps[i].light_color = warm
		_lamps[i].light_energy = (0.8 + 4.5 * _heat) * flick
		_lamps[i].position = Vector3((lane.width / 2 + 0.9) * (1 if i % 2 else -1), 1.6 + _heat, -3.5 if i < 2 else -15.0)
	var k := pow(lane.width / 9.2, 0.72)
	_band.position = Vector3(lane.width / 2 + 3.6 * k, -1.6, -5.0 * k)
	_band.scale = Vector3.ONE * 3.1 * k
	_band.rotation.y = -1.05
	_key_light.look_at_from_position(_band.position + Vector3(6, 16, 12), _band.position + Vector3(0, 2, 0))
	_back_light.look_at_from_position(_band.position + Vector3(2, 14, -14), _band.position + Vector3(0, 2, 0))
	_desk.position = Vector3(0, 4.5, lane.key_length() + 1.5)
	pianist.move(now if _shot == PLAY else _clock, _heat, delta)
	var goal := _wanted()
	_view = _view.interpolate_with(goal, 1.0 - exp(-delta * 2.6))
	_camera.transform = _view
	_camera.fov = 50.0
