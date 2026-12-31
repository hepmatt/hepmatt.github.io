class_name Lane
extends Node3D
## The part of the stage that is played: notes slide down the lacquer as glass
## pills and land on the keys. The game says when and where, this shows it.
## The strike line is z = 0. Notes come from the far, negative end.

const REACH := 34.0  # how far away a note appears
const PILLS := 220
const SPARKS := 420
const SHAFTS := 12
const WHITE_KEY := Color(0.80, 0.77, 0.70)
## Middle C is where a player finds their place. No hand, no mistake and no light
## has this color, so the key never looks as if it were asked for.
const MIDDLE_C_KEY := Color(0.20, 0.62, 0.45)
const TILT := -0.98  # letters lean back this far from upright

var width := 9.0
var low := 60
var high := 71
var numbered := false  # long notes say which finger plays them, in scales

var _unit := 1.0  # width of a white key
var _names: Array = []  # what each of the twelve keys is called in this song
var _colorful := false  # every letter has its own color, instead of every hand
var _spots := {}  # midi -> Vector2(middle, width)
var _keys := {}  # midi -> {"node", "mat", "base", "down"}
var _board := Node3D.new()
var _floor := MeshInstance3D.new()
var _floor_look := ShaderMaterial.new()
var _strike := MeshInstance3D.new()
var _strike_look := StandardMaterial3D.new()
var _pills := MultiMeshInstance3D.new()
var _puddles := MultiMeshInstance3D.new()
var _sparks := MultiMeshInstance3D.new()
var _spark_look := ShaderMaterial.new()
var _spark_at := 0
var _shafts: Array = []
var _shaft_at := 0
var _letters: Array = []
var _frets: Array = []
var _bar_names: Array = []
var _clock := 0.0
var _key_length := 2.6
var _caps := {}


func _ready() -> void:
	add_child(_board)
	_floor.material_override = _floor_look
	finish(false)
	_floor.mesh = PlaneMesh.new()
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor)
	_strike_look.albedo_color = Color(0.03, 0.03, 0.03)
	_strike_look.emission_enabled = true
	_strike.material_override = _strike_look
	add_child(_strike)
	_swarm(_puddles, _flat(), "res://shaders/puddle.gdshader", PILLS)
	_swarm(_pills, Shapes.pill(), "res://shaders/pill.gdshader", PILLS)
	_swarm(_sparks, _card(), "res://shaders/spark.gdshader", SPARKS)
	_spark_look = _sparks.material_override
	for i in SPARKS:
		_sparks.multimesh.set_instance_custom_data(i, Color(0, 0, 0, -99))
	for i in SHAFTS:
		var s := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.center_offset = Vector3(0, 0.5, 0)
		s.mesh = q
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/shaft.gdshader")
		s.material_override = look
		s.visible = false
		add_child(s)
		_shafts.append({"node": s, "age": 9.0})
	hide_notes()


func _swarm(node: MultiMeshInstance3D, mesh: Mesh, shader: String, count: int) -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = count
	node.multimesh = m
	var look := ShaderMaterial.new()
	look.shader = load(shader)
	node.material_override = look
	node.custom_aabb = AABB(Vector3(-30, -5, -60), Vector3(60, 40, 80))
	add_child(node)


func _flat() -> Mesh:
	var p := PlaneMesh.new()
	p.size = Vector2.ONE
	return p


func _card() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(2, 2)
	return q


## Polished for the concert view, matte for practice.
func finish(plain: bool) -> void:
	_floor_look.shader = preload("res://shaders/lane_plain.gdshader") if plain else preload("res://shaders/lane.gdshader")
	_puddles.visible = not plain


# --- Building ---------------------------------------------------------------

## Lays out the keys from low to high. A short range gets fat keys.
func build(from: int, to: int, names: Array = [], colorful := false) -> void:
	low = from
	high = to
	_names = names if names else range(12).map(func(pc): return Theory.note_name(pc))
	_colorful = colorful
	var whites := 0
	for m in range(low, high + 1):
		whites += 0 if Theory.is_black(m) else 1
	width = clampf(whites * 0.72, 9.2, 17.0)
	_unit = width / whites
	_spots.clear()
	for c in _board.get_children():
		c.queue_free()
	_keys.clear()
	_caps = {}
	var x := -width / 2
	for m in range(low, high + 1):
		if Theory.is_black(m):
			_spots[m] = Vector2(x, _unit * 0.60)
		else:
			_spots[m] = Vector2(x + _unit / 2, _unit)
			x += _unit
	_key_length = clampf(_unit * 3.2, 2.2, 3.3)
	(_floor.mesh as PlaneMesh).size = Vector2(width, REACH + 0.2)
	_floor.position = Vector3(0, 0, -REACH / 2)
	_floor_look.set_shader_parameter("whites", float(whites))
	_floor_look.set_shader_parameter("first_white", float([0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6][low % 12]))
	_floor_look.set_shader_parameter("area", Vector2(width, REACH))
	var tints := PackedVector3Array()
	for letter in "CDEFGAB":
		var c := (App.LETTER_COLORS[letter] as Color).srgb_to_linear()
		tints.append(Vector3(c.r, c.g, c.b))
	_floor_look.set_shader_parameter("tints", tints)
	_floor_look.set_shader_parameter("tinted", (0.5 if App.graphics() == "High" else 1.0) if colorful else 0.0)
	_strike.mesh = Shapes.box(Vector3(width + 0.1, 0.12, 0.16), 0.05)
	_strike.position = Vector3(0, 0.02, 0.1)
	_build_keys()
	_build_case()


func _build_keys() -> void:
	var steps := 1 if App.graphics() == "Low" else 3
	var white := Shapes.box(Vector3(_unit - 0.035, 0.42, _key_length), 0.045, steps)
	var black := Shapes.box(Vector3(_unit * 0.56, 0.46, _key_length * 0.62), 0.05, steps)
	for m in range(low, high + 1):
		var dark := Theory.is_black(m)
		var pivot := Node3D.new()
		pivot.position = Vector3(_spots[m].x, 0.10 if dark else -0.16, 0.22)
		var body := MeshInstance3D.new()
		body.mesh = black if dark else white
		body.position.z = _key_length * (0.31 if dark else 0.5)
		var look := StandardMaterial3D.new()
		look.albedo_color = Color(0.012, 0.012, 0.014) if dark else MIDDLE_C_KEY if m == Arranger.MIDDLE_C else WHITE_KEY
		look.roughness = 0.22 if dark else 0.28
		look.clearcoat_enabled = true
		look.clearcoat = 0.6
		look.clearcoat_roughness = 0.12
		look.emission_enabled = true
		look.emission = Color.BLACK
		body.material_override = look
		pivot.add_child(body)
		_board.add_child(pivot)
		_keys[m] = {"node": pivot, "mat": look, "press": 0.0, "finger": {}}
		if _colorful:
			_add_inlay(pivot, letter_color(m), dark, steps)
		if App.settings.hide_letters or (dark and _unit < 0.8):
			continue
		var name_ := _label(pivot, _names[m % 12])
		name_.rotation.x = -PI / 2
		name_.modulate = Color(0.75, 0.75, 0.72) if dark else (Color(0.05, 0.06, 0.055) if m % 12 == 0 else Color(0.22, 0.24, 0.23))
		name_.outline_size = 0
		var tall := minf(_unit * (0.34 if dark else 0.62), 0.55)
		name_.pixel_size = tall / 64.0
		name_.position = Vector3(0, 0.235 if dark else 0.215, _key_length * ((0.55 if _colorful else 0.62) if dark else 1.0) - tall * (0.75 if dark else 0.62))


## A strip of colored glass across a key, in the color of its notes.
func _add_inlay(key: Node3D, color: Color, dark: bool, steps: int) -> void:
	var strip := MeshInstance3D.new()
	strip.mesh = Shapes.box(Vector3(_unit * (0.44 if dark else 0.90), 0.05, _key_length * (0.055 if dark else 0.09)), 0.02, steps)
	strip.position = Vector3(0, 0.225 if dark else 0.205, _key_length * (0.565 if dark else 0.70))
	var look := StandardMaterial3D.new()
	look.albedo_color = color
	look.roughness = 0.15
	look.emission_enabled = true
	look.emission = color
	look.emission_energy_multiplier = 0.55
	strip.material_override = look
	key.add_child(strip)


## The lacquered case around the keys, and brass rails along the lane.
func _build_case() -> void:
	var lacquer := StandardMaterial3D.new()
	lacquer.albedo_color = Color(0.008, 0.008, 0.009)
	lacquer.roughness = 0.12
	lacquer.clearcoat_enabled = true
	lacquer.clearcoat_roughness = 0.04
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.80, 0.55, 0.23)
	brass.metallic = 1.0
	brass.roughness = 0.24
	for side: float in [-1.0, 1.0]:
		_block(Vector3(0.55, 0.75, _key_length + 0.55), Vector3(side * (width / 2 + 0.31), -0.05, _key_length / 2 + 0.25), lacquer, 0.09)
		_block(Vector3(0.09, 0.16, REACH + 0.3), Vector3(side * (width / 2 + 0.06), 0.04, -REACH / 2), brass, 0.035)
	_block(Vector3(width + 1.17, 0.5, 0.42), Vector3(0, -0.33, _key_length + 0.42), lacquer, 0.09)


func _block(size: Vector3, at: Vector3, look: Material, edge: float) -> void:
	var b := MeshInstance3D.new()
	b.mesh = Shapes.box(size, edge)
	b.material_override = look
	b.position = at
	_board.add_child(b)


func _label(parent: Node, text := "") -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = App.body_bold
	l.font_size = 88
	l.outline_size = 22
	l.outline_modulate = Color(0, 0, 0, 0.55)
	l.double_sided = false
	l.shaded = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)
	return l


## Middle and width of a key, across the lane.
func spot(midi: int) -> Vector2:
	return _spots.get(midi, Vector2(0, _unit))


func color_of(n: Dictionary) -> Color:
	return letter_color(n.m) if _colorful else App.PILL_COLORS[n.h]


## A key and its notes always agree, even where a song spells them two ways.
func letter_color(midi: int) -> Color:
	return App.LETTER_COLORS[_names[midi % 12][0]]


func key_length() -> float:
	return _key_length


# --- Showing ----------------------------------------------------------------

func hide_notes() -> void:
	_pills.multimesh.visible_instance_count = 0
	_puddles.multimesh.visible_instance_count = 0
	for l in _letters + _frets + _bar_names:
		l.visible = false


## notes are the judge's. view is how many seconds of music the lane shows.
func show_notes(notes: Array, first: int, now: float, view: float, down: Dictionary) -> void:
	var speed := REACH / view
	var used := 0
	var letter := 0
	for i in range(first, notes.size()):
		var n: Dictionary = notes[i]
		if n.t > now + view or used >= PILLS:
			break
		var at := spot(n.m)
		var dark := Theory.is_black(n.m)
		var r := minf(at.y * (0.47 if dark else 0.42), 0.56)
		var front: float = -(n.t - now) * speed
		var back := minf(-(n.t + n.d - now) * speed + r * 0.3, front - r * 2.0)
		var y := r * 0.72 + 0.02 + (0.06 if dark else 0.0)
		var bright := 0.0
		if n.state == Judge.HIT:
			# A played note runs into the strike line for as long as it lasts.
			if back > -0.05:
				continue
			front = minf(front, 0.0)
			back = minf(back, front - r * 2.0)
			bright = 1.0 if down.has(n.m) else 0.25
		elif front > 0.1:
			y -= (front - 0.1) * 1.6
			if y < -2.5:
				continue
		var color := color_of(n)
		if dark and not _colorful:
			color = color.darkened(0.45)
		color = color.srgb_to_linear()
		var missed := 1.0 if n.state == Judge.MISSED else 0.0
		var straight := (front - back) / 2 / r - 1.0
		var middle := Vector3(at.x, y, (front + back) / 2)
		_pills.multimesh.set_instance_transform(used, Transform3D(Basis.from_scale(Vector3.ONE * r), middle))
		_pills.multimesh.set_instance_color(used, color)
		_pills.multimesh.set_instance_custom_data(used, Color(maxf(straight, 0.0), bright, missed, 1.0 if dark and _colorful else 0.0))
		var wide := r * 4.4
		var long := front - back + r * 2.4
		_puddles.multimesh.set_instance_transform(used, Transform3D(Basis.from_scale(Vector3(wide, 1, long)), Vector3(at.x, 0.012, middle.z)))
		_puddles.multimesh.set_instance_color(used, color)
		_puddles.multimesh.set_instance_custom_data(used, Color(long / wide, (0.55 + bright) * (1.0 - missed) * smoothstep(-REACH, -REACH * 0.6, front), 0, 0))
		used += 1
		if App.settings.hide_letters or front - r < back - 0.01 or front < -REACH * 0.93:
			continue
		var name_: String = _names[n.m % 12]  # as its key says
		var tall := r * (1.25 if name_.length() < 2 else 1.0)
		_write(letter, name_, Vector3(at.x, y + r * 0.72 + tall * 0.18, front - r * 0.95), tall, 1.0 - missed * 0.6)
		letter += 1
		if n.s != name_ and not _colorful:
			# How the sheet spells it, beside the note.
			_write(letter, "(%s)" % n.s, Vector3(at.x + r + tall * 0.75, y + r * 0.72 + tall * 0.18, front - r * 0.95), tall * 0.72, 0.9 - missed * 0.6)
			letter += 1
		if numbered and n.has("f") and front - back > r * 3.6:
			_write(letter, str(n.f), Vector3(at.x, y + r * 0.72 + tall * 0.12, back + r * 0.9), tall * 0.7, 0.8)
			letter += 1
	_pills.multimesh.visible_instance_count = used
	_puddles.multimesh.visible_instance_count = used
	for i in range(letter, _letters.size()):
		_letters[i].visible = false


func _write(i: int, text: String, at: Vector3, tall: float, strength: float) -> void:
	if i >= _letters.size():
		var made := _label(self)
		made.rotation.x = TILT
		_letters.append(made)
	var l: Label3D = _letters[i]
	l.visible = true
	l.text = text
	l.position = at
	l.pixel_size = tall / 64.0
	l.modulate = Color(2.2, 2.2, 2.2, strength)


## Thin brass frets mark the bars, with the bar number beside them.
func show_bars(bars: Array, from: int, now: float, view: float) -> void:
	var used := 0
	for i in range(maxi(from, 0), bars.size()):
		var z: float = -(bars[i].t - now) * REACH / view
		if z < -REACH * 0.92 or used >= 16:
			break
		if z > 0:
			continue
		if used >= _frets.size():
			_add_fret()
		_frets[used].visible = true
		_frets[used].position = Vector3(0, 0.015, z)
		_frets[used].scale.x = width
		_bar_names[used].visible = true
		_bar_names[used].text = str(bars[i].n) if bars[i].n else ""
		_bar_names[used].position = Vector3(-width / 2 + 0.12, 0.02, z - 0.12)
		used += 1
	for i in range(used, _frets.size()):
		_frets[i].visible = false
		_bar_names[i].visible = false


func _add_fret() -> void:
	var f := MeshInstance3D.new()
	f.mesh = Shapes.box(Vector3(1, 0.03, 0.045), 0.01)
	var look := StandardMaterial3D.new()
	look.albedo_color = Color(0.75, 0.55, 0.28)
	look.metallic = 1.0
	look.roughness = 0.35
	look.emission_enabled = true
	look.emission = Color(0.30, 0.19, 0.08)
	f.material_override = look
	add_child(f)
	_frets.append(f)
	var l := _label(self)
	l.rotation.x = -PI / 2
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	l.outline_size = 0
	l.pixel_size = 0.0075
	l.modulate = Color(0.95, 0.72, 0.40, 0.75)
	_bar_names.append(l)


## due and glow map keys to colours: what to play now, and what was just played.
func show_keys(down: Dictionary, due: Dictionary, glow: Dictionary, delta: float) -> void:
	for m in _keys:
		var k: Dictionary = _keys[m]
		k.press = move_toward(k.press, 1.0 if down.has(m) else 0.0, delta * 14.0)
		k.node.rotation.x = k.press * 0.055
		var light := Color.BLACK
		if due.has(m):
			light = due[m] * 0.8
		if glow.has(m):
			light = light.lerp(glow[m].c * 2.2, clampf(glow[m].a, 0, 1))
		k.mat.emission = light
		k.mat.emission_enabled = light != Color.BLACK
		if m == Arranger.MIDDLE_C:
			# Lit up, it takes the color of the light like every other key.
			k.mat.albedo_color = MIDDLE_C_KEY if light == Color.BLACK else WHITE_KEY


## Puts the number of the finger on each key that comes next, see Fingering.ahead.
## What is to be played first stands out.
func show_fingers(fingers: Dictionary, delta: float) -> void:
	for m in _keys:
		var tip: Dictionary = _keys[m].finger
		if not fingers.has(m):
			if tip:
				tip.node.visible = false
			continue
		if tip.is_empty():
			tip = _add_tip(m)
			_keys[m].finger = tip
		var f: Dictionary = fingers[m]
		if not tip.node.visible or tip.f != f.f:
			tip.node.visible = true
			tip.node.scale = Vector3.ONE * 0.5
			tip.f = f.f
			tip.number.text = str(f.f)
		tip.node.scale = tip.node.scale.move_toward(Vector3.ONE * (1.0 if f.next else 0.86), delta * 6.0)
		var color: Color = App.GOLD if _colorful else App.PILL_COLORS[f.h]
		tip.disc.material_override.albedo_color = color if f.next else Color(0.13, 0.14, 0.15)
		tip.number.modulate = App.INK if f.next else Color(0.93, 0.92, 0.88) if _colorful else color.lerp(Color.WHITE, 0.45)


## caps: midi -> the letter of the computer keyboard that plays it.
func show_caps(caps: Dictionary) -> void:
	if caps == _caps:
		return
	_caps = caps
	for m in _keys:
		var old: Node = _keys[m].node.get_node_or_null("Cap")
		if old:
			old.free()
		if not caps.has(m):
			continue
		var dark := Theory.is_black(m)
		var wide := minf(_unit * 0.44, 0.52)
		var cap := MeshInstance3D.new()
		cap.name = "Cap"
		cap.mesh = Shapes.box(Vector3(wide, 0.08, wide), 0.04)
		cap.position = Vector3(0, 0.25 if dark else 0.24, _key_length * (0.19 if dark else 0.67))
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.albedo_color = Color(0.13, 0.14, 0.15)
		cap.material_override = look
		var letter := _label(cap, caps[m])
		letter.rotation.x = -PI / 2
		letter.position.y = 0.05
		letter.outline_size = 0
		letter.pixel_size = wide * 0.7 / 64.0
		_keys[m].node.add_child(cap)


## Which key lies there, from a ray into the scene. The black ones lie on top.
## For fingers the lane above a key belongs to it as well, and its neighbors
## follow, the nearest first.
func keys_hit(from: Vector3, along: Vector3, fingers := false) -> Array:
	var found := -1
	var x := 0.0
	for dark in [true, false]:
		var at: Vector3 = from + along * ((0.33 if dark else 0.05) - from.y) / along.y
		if along.y >= 0.0 or found >= 0:
			break
		var z := at.z - 0.22
		if z < (-9.0 if fingers else -0.6) or z > _key_length * (0.62 if dark else 9.0 if fingers else 1.15):
			continue
		x = at.x
		for m in _keys:
			if Theory.is_black(m) == dark and absf(x - _spots[m].x) < _unit * (0.30 if dark else 0.5):
				found = m
	if found < 0:
		return []
	if not fingers:
		return [found]
	var near: Array = _keys.keys().filter(func(m): return m != found and absf(x - _spots[m].x) < _unit * 0.85)
	near.sort_custom(func(a, b): return absf(x - _spots[a].x) < absf(x - _spots[b].x))
	return [found] + near


func _add_tip(m: int) -> Dictionary:
	var dark := Theory.is_black(m)
	var r := minf(_unit * (0.23 if dark else 0.25), 0.34) if _colorful else minf(_unit * (0.32 if dark else 0.36), 0.34)
	var node := Node3D.new()
	node.position = Vector3(0, 0.26 if dark else 0.24, (_key_length * (0.19 if _unit >= 0.8 else 0.42) if dark else _key_length * 0.62 + r * 0.75))
	node.visible = false
	var disc := MeshInstance3D.new()
	var round_ := CylinderMesh.new()
	round_.top_radius = r
	round_.bottom_radius = r
	round_.height = 0.03
	round_.radial_segments = 28
	round_.rings = 0
	disc.mesh = round_
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disc.material_override = look
	node.add_child(disc)
	var number := _label(node)
	number.rotation.x = -PI / 2
	number.position.y = 0.02
	number.outline_size = 0
	number.pixel_size = r * 1.55 / 64.0
	_keys[m].node.add_child(node)
	return {"node": node, "disc": disc, "number": number, "f": 0}


## The strike line burns with the fire.
func show_heat(heat: float, strain: float) -> void:
	var warm := Color(0.05, 0.22, 0.14).lerp(Color(1.0, 0.33, 0.06), heat)
	_strike_look.emission = warm.lerp(Color(0.12, 0.2, 0.34), strain)
	_strike_look.emission_energy_multiplier = 1.2 + heat * 2.6
	_floor_look.set_shader_parameter("ember", heat)
	_floor_look.set_shader_parameter("cold", strain)


# --- Hits -------------------------------------------------------------------

func burst(midi: int, color: Color, quality: int) -> void:
	var at := spot(midi)
	var light := color.srgb_to_linear()
	var count: int = [26, 15, 8][quality]
	for i in count:
		var lean := randf_range(-1, 1)
		_sparks.multimesh.set_instance_transform(_spark_at, Transform3D(Basis(), Vector3(at.x + lean * at.y * 0.35, 0.25, 0.05)))
		var tone := light.lerp(Color(1.0, 0.45, 0.12), randf_range(0.0, 0.5) if _colorful else randf_range(0.35, 0.9))
		_sparks.multimesh.set_instance_color(_spark_at, Color(tone.r, tone.g, tone.b, randf()))
		_sparks.multimesh.set_instance_custom_data(_spark_at, Color(lean * 2.6, randf_range(2.5, 8.0) * (1.0 - quality * 0.2), randf_range(-1.8, 2.2), _clock))
		_spark_at = (_spark_at + 1) % SPARKS
	var s: Dictionary = _shafts[_shaft_at]
	_shaft_at = (_shaft_at + 1) % SHAFTS
	s.age = 0.0
	s.color = light
	s.strong = [1.0, 0.6, 0.35][quality]
	s.node.position = Vector3(at.x, 0.05, 0.0)
	s.node.scale = Vector3(at.y * 1.05, 4.2, 1)
	s.node.visible = true


func _process(delta: float) -> void:
	_clock += delta
	_spark_look.set_shader_parameter("clock", _clock)
	for s in _shafts:
		if s.age > 0.5:
			s.node.visible = false
			continue
		s.age += delta
		s.node.material_override.set_shader_parameter("tint", s.color * s.strong * pow(maxf(0.0, 1.0 - s.age / 0.45), 2.0))
