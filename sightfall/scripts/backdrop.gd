class_name Backdrop
extends Control
## The picture behind the falling notes. Good playing builds a fire above the
## keys. A rough patch breaks it into mismatched shapes that move off the beat,
## kept to the sides so that they never sit behind the notes being read.

const SHAPES := 16
const FLAMES := 13  # as in the shader
const SIDE := 230.0
const COLORS := [Color("c79a2e"), Color("3f7f80"), Color("7a4b6b"), Color("26332c"), Color("b9606a")]
const EMBERS := [Color("d9793f"), Color("e2a24a"), Color("c9a27e")]  # Perfect, Good, OK
const EMBER_LIFE := 1.1

var mood: Mood
## The part of the screen the piece really uses: left and right edge.
var lane := Vector2(300, 900)
var roll := Rect2(72, 58, 1208, 503)

var _paper := ColorRect.new()
var _fire := ShaderMaterial.new()
var _clock := 0.0
var _focus := 640.0
var _aim := 640.0
var _beat := 0.0
var _embers: Array = []
var _shapes: Array = []


func _init(notes: Array) -> void:
	mood = Mood.new(notes)
	show_behind_parent = true
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_fire.shader = preload("res://scripts/backdrop.gdshader")
	_paper.material = _fire
	_paper.show_behind_parent = true
	_paper.mouse_filter = MOUSE_FILTER_IGNORE
	_paper.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_paper)
	var dice := RandomNumberGenerator.new()
	dice.seed = 1947
	for i in SHAPES:
		_shapes.append({"left": i % 2 == 0, "x": dice.randf(), "y": (i / 2 + dice.randf_range(0.3, 0.8)) / (SHAPES / 2.0 + 0.6),
			"size": dice.randf_range(34, 84), "kind": i % 5, "color": COLORS[(i * 3 + i / 5) % COLORS.size()], "turn": dice.randf() * TAU})


## beat counts bars. Shapes move on an uneven three in every bar.
func follow(beat: float) -> void:
	var part := beat - floorf(beat)
	_beat = floorf(beat) * 3 + (2 if part >= 0.75 else (1 if part >= 0.375 else 0))


func hit(note: Dictionary, quality: int, key: Vector2) -> void:
	mood.hit(note, Judge.CREDIT[quality])
	_aim = lerpf(_aim, key.x + key.y / 2, 0.25)
	if App.settings.background and _embers.size() < 40:
		_embers.append({"x": key.x + key.y / 2, "age": 0.0, "color": EMBERS[quality], "lean": randf_range(-1, 1)})


func _process(delta: float) -> void:
	mood.update(delta)
	var on: bool = App.settings.background
	_clock += delta * (0.6 + mood.heat)
	_focus = lerpf(_focus, _aim, 1.0 - exp(-delta * 1.2))
	for e in _embers:
		e.age += delta
	_embers = _embers.filter(func(e): return e.age < EMBER_LIFE)
	_fire.set_shader_parameter("area", size)
	_fire.set_shader_parameter("roll", Vector4(roll.position.x, roll.position.y, roll.end.x, roll.end.y))
	_fire.set_shader_parameter("heat", mood.heat if on else 0.0)
	_fire.set_shader_parameter("strain", mood.strain if on else 0.0)
	_fire.set_shader_parameter("gap", _gap())
	_fire.set_shader_parameter("flames", _flames())
	queue_redraw()


func _gap() -> float:
	return roll.size.x / (FLAMES - 2)


## The flames side by side, one past each edge, tallest where the hands are.
func _flames() -> PackedVector4Array:
	var gap := _gap()
	var out := PackedVector4Array()
	for i in FLAMES:
		var own := _chance(i)
		var middle := roll.position.x + (i - 0.5) * gap
		var reach := lerpf(0.38, 1.0, exp(-pow((middle - _focus) / (gap * 2.9), 2)))
		var tall := roll.size.y * 0.86 * reach * (0.7 + 0.3 * own) * (1 + 0.06 * sin(_clock * 1.7 + own * TAU))
		# A rough patch leaves the flames uneven and slanted.
		tall *= lerpf(1.0, 0.35 + 1.1 * _chance(i + _beat * 7), mood.strain)
		var slant := gap * 0.6 * (_chance(i + _beat * 3) - 0.5) * mood.strain
		out.append(Vector4(middle, tall, own * TAU - _clock * 1.1, slant))
	return out


## The same number between 0 and 1 every time for the same input.
func _chance(n: float) -> float:
	return fposmod(sin(fmod(n, 512) * 91.17 + 4.3) * 4375.85, 1.0)


func _draw() -> void:
	if not App.settings.background:
		return
	for e in _embers:
		var t: float = e.age / EMBER_LIFE
		var at := Vector2(e.x + e.lean * 26 * t, roll.end.y - 150 * (1 - (1 - t) * (1 - t)))
		_leaf(at, 15 * (1 - t * 0.5), e.lean * 0.5 * t, Color(e.color, 0.85 * (1 - t)))
	for i in SHAPES:
		var grown := clampf(mood.strain * 1.6 - float(i) / SHAPES * 0.6, 0, 1)
		if grown > 0:
			_shape(_shapes[i], grown)


## A slim flame, pointed at both ends.
func _leaf(at: Vector2, half: float, turn: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16
		points.append(at + Vector2(sin(a) * absf(sin(a)) * half * 0.42, -cos(a) * half).rotated(turn))
	draw_colored_polygon(points, color)


func _shape(s: Dictionary, grown: float) -> void:
	var step := int(_beat) + int(s.kind)
	var free: float = lane.x - roll.position.x if s.left else roll.end.x - lane.y
	var band := clampf(free, 70, SIDE)
	var x: float = s.x * maxf(band - s.size, 20) + s.size * 0.5
	var at := Vector2(roll.position.x + x if s.left else roll.end.x - x, roll.position.y + s.y * roll.size.y)
	at += Vector2(posmod(step * 37, 23) - 11, posmod(step * 53, 31) - 15)
	var turn: float = s.turn + posmod(step * 5, 7) * 0.45
	var r: float = s.size * 0.5 * grown * (1.15 if step % 3 == 0 else 0.9)
	# Where the piece itself reaches the side, step back so notes stay clear.
	var color := Color(s.color, 0.8 if free > 60 else 0.3)
	draw_set_transform(at, turn)
	match int(s.kind):
		0:
			draw_colored_polygon(PackedVector2Array([Vector2(-r, r * 0.8), Vector2(r * 1.2, r * 0.3), Vector2(-r * 0.2, -r * 1.3)]), color)
		1:
			var half := PackedVector2Array()
			for i in 13:
				half.append(Vector2.from_angle(PI * i / 12) * r * 1.1)
			draw_colored_polygon(half, color)
		2:
			for i in 3:
				draw_rect(Rect2(-r + i * r * 0.75, -r + i * r * 0.3, r * 0.38, r * (1.9 - i * 0.45)), color)
		3:
			draw_arc(Vector2.ZERO, r, 0.4, TAU * 0.78, 20, color, maxf(r * 0.3, 1), true)
		4:
			var line := PackedVector2Array()
			for i in 6:
				line.append(Vector2((i - 2.5) * r * 0.55, r * 0.5 * (1 if i % 2 else -1)))
			draw_polyline(line, color, maxf(r * 0.24, 1), true)
	draw_set_transform(Vector2.ZERO)
