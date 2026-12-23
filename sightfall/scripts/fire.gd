class_name Fire
extends Node3D
## Two hedges of flame along the lane, and the shards that take over in a
## rough patch. Each card plays a loop baked from a fluid simulation, which
## costs a weak graphics chip far less than simulating the fire would.

const BOOKS := ["res://art/fire_a.png", "res://art/fire_b.png", "res://art/fire_c.png"]
const SHARDS := 18
const REACH := 26.0

var _beds: Array = []  # one MultiMesh for each book
var _looks: Array = []
var _cards: Array = []
var _shards: Array = []
var _coals: Array = []
var _coal_look := ShaderMaterial.new()
var _embers := MultiMeshInstance3D.new()
var _ember_look := ShaderMaterial.new()
var _clock := 0.0
var _beat := 0.0
var _half := 4.6
var _dice := RandomNumberGenerator.new()


func _ready() -> void:
	for b in BOOKS:
		var node := MultiMeshInstance3D.new()
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/flame.gdshader")
		look.set_shader_parameter("book", load(b))
		look.render_priority = 1
		node.material_override = look
		node.custom_aabb = AABB(Vector3(-20, -2, -50), Vector3(40, 20, 60))
		add_child(node)
		_beds.append(node)
		_looks.append(look)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	noise.frequency = 0.045
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 14.0
	var lumps := NoiseTexture2D.new()
	lumps.noise = noise
	lumps.width = 256
	lumps.height = 256
	lumps.seamless = true
	lumps.invert = true
	lumps.generate_mipmaps = true
	_coal_look.shader = preload("res://shaders/coals.gdshader")
	_coal_look.set_shader_parameter("lumps", lumps)
	for side in 2:
		var c := MeshInstance3D.new()
		c.material_override = _coal_look
		add_child(c)
		_coals.append(c)
	_ember_look.shader = preload("res://shaders/ember.gdshader")
	_embers.material_override = _ember_look
	_embers.custom_aabb = AABB(Vector3(-20, -2, -50), Vector3(40, 20, 60))
	add_child(_embers)
	_make_shards()


## half is half the width of the lane, cards the number of flames on a side.
func build(half: float, cards: int, embers: int) -> void:
	_half = half
	_dice.seed = 1947
	_cards.clear()
	for i in 2:
		_coals[i].mesh = Shapes.box(Vector3(0.75, 0.3, REACH), 0.12)
		_coals[i].position = Vector3((half + 0.62) * (i * 2 - 1), -0.18, -REACH / 2 - 0.2)
	var counts := [0, 0, 0]
	for i in cards:
		for side: float in [-1.0, 1.0]:
			var along := (i + _dice.randf_range(0.15, 0.85)) / cards
			var book := (i + (1 if side > 0 else 0)) % 3
			_cards.append({"book": book, "slot": counts[book], "x": side * (half + 0.62 + _dice.randf_range(-0.1, 0.35)), "z": -0.6 - along * (REACH - 1.0),
				"size": _dice.randf_range(0.75, 1.15), "frame": _dice.randf() * 64.0, "flip": float(_dice.randi() % 2), "pace": _dice.randf_range(0.85, 1.15), "seed": _dice.randf()})
			counts[book] += 1
	# Far cards first, so that near ones cover them.
	_cards.sort_custom(func(a, b): return a.z < b.z)
	var next := [0, 0, 0]
	for c in _cards:
		c.slot = next[c.book]
		next[c.book] += 1
	for b in 3:
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_custom_data = true
		var q := QuadMesh.new()
		q.center_offset = Vector3(0, 0.5, 0)
		m.mesh = q
		m.instance_count = counts[b]
		_beds[b].multimesh = m


	_throw_embers(embers)


func _throw_embers(count: int) -> void:
	_embers.visible = count > 0
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	m.mesh = q
	m.instance_count = count
	for i in count:
		var at := Vector3((_half + 0.62 + _dice.randf_range(-0.3, 0.4)) * (1 if i % 2 else -1), 0.3, -0.6 - _dice.randf() * (REACH - 1.0))
		m.set_instance_transform(i, Transform3D(Basis(), at))
		m.set_instance_custom_data(i, Color(_dice.randf(), _dice.randf_range(0.6, 1.5), _dice.randf(), _dice.randf_range(3.5, 9.0)))
	_embers.multimesh = m


## Many cards over each other would burn out to white.
func thin(bright: float) -> void:
	for look in _looks:
		look.set_shader_parameter("bright", bright)


## beat counts bars. Shards move on an uneven three in every bar.
func follow(beat: float) -> void:
	var part := beat - floorf(beat)
	_beat = floorf(beat) * 3 + (2 if part >= 0.75 else (1 if part >= 0.375 else 0))


func burn(heat: float, strain: float, delta: float) -> void:
	_clock += delta
	for look in _looks:
		look.set_shader_parameter("clock", _clock)
		look.set_shader_parameter("cold", strain)
	_coal_look.set_shader_parameter("heat", (0.3 + 1.0 * heat) * (1.0 - 0.6 * strain))
	_coal_look.set_shader_parameter("clock", _clock)
	_ember_look.set_shader_parameter("clock", _clock)
	_ember_look.set_shader_parameter("heat", heat)
	_ember_look.set_shader_parameter("cold", strain)
	for c in _cards:
		var sway := 1.0 + 0.12 * sin(_clock * 1.3 + c.seed * TAU) + 0.08 * sin(_clock * 2.9 + c.seed * 40.0)
		# Flames wake up one after another as the heat builds.
		var awake := smoothstep(c.seed * 0.45 - 0.2, c.seed * 0.45 + 0.35, heat)
		var tall: float = c.size * sway * (0.9 + awake * (1.2 + 3.0 * heat))
		if strain > 0.02:
			tall *= lerpf(1.0, 0.45 + 0.9 * _chance(c.seed * 90.0 + _beat * 7), strain)
		var basis := Basis.from_scale(Vector3(0.85 + tall * 0.42, tall, 1))
		_beds[c.book].multimesh.set_instance_transform(c.slot, Transform3D(basis, Vector3(c.x, -0.1, c.z)))
		_beds[c.book].multimesh.set_instance_custom_data(c.slot, Color(c.frame, 0.38 + 0.62 * awake, c.flip, c.pace))
	_move_shards(strain, delta)


## The same number between 0 and 1 every time for the same input.
func _chance(n: float) -> float:
	return fposmod(sin(fmod(n, 512) * 91.17 + 4.3) * 4375.85, 1.0)


# --- Shards -----------------------------------------------------------------

func _make_shards() -> void:
	_dice.seed = 88
	var tones := [Color(0.35, 0.75, 0.85), Color(0.75, 0.35, 0.65), Color(0.9, 0.75, 0.3), Color(0.4, 0.45, 0.95)]
	for i in SHARDS:
		var s := MeshInstance3D.new()
		var p := PrismMesh.new()
		p.size = Vector3(_dice.randf_range(0.4, 1.3), _dice.randf_range(0.7, 2.4), _dice.randf_range(0.08, 0.35))
		p.left_to_right = _dice.randf()
		s.mesh = p
		var look := StandardMaterial3D.new()
		var tone: Color = tones[i % 4]
		look.albedo_color = tone.darkened(0.75)
		look.roughness = 0.06
		look.metallic = 0.6
		look.emission_enabled = true
		look.emission = tone * 0.22
		look.rim_enabled = true
		look.rim = 1.0
		s.material_override = look
		s.visible = false
		add_child(s)
		_shards.append({"node": s, "side": 1.0 if i % 2 else -1.0, "out": _dice.randf_range(1.6, 5.5), "z": -3.0 - _dice.randf() * 17.0, "y": _dice.randf_range(0.8, 4.6),
			"axis": Vector3(_dice.randf_range(-1, 1), _dice.randf_range(-1, 1), _dice.randf_range(-1, 1)).normalized(), "seed": _dice.randf()})


func _move_shards(strain: float, delta: float) -> void:
	for i in SHARDS:
		var s: Dictionary = _shards[i]
		var grown := clampf(strain * 1.7 - float(i) / SHARDS * 0.6, 0.0, 1.0)
		s.node.visible = grown > 0.02
		if not s.node.visible:
			continue
		var step := int(_beat) + i
		var at := Vector3(s.side * (_half + s.out + 0.7 * _chance(step * 1.7)), s.y + 1.2 * _chance(step * 2.3), s.z)
		var turn := Basis(s.axis, s.seed * TAU + step * 1.1)
		var ease_ := 1.0 - exp(-delta * 9.0)
		s.node.position = s.node.position.lerp(at, ease_)
		s.node.basis = Basis(s.node.basis.get_rotation_quaternion().slerp(turn.get_rotation_quaternion(), ease_)).scaled(Vector3.ONE * grown)
