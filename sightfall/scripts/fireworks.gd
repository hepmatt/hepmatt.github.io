class_name Fireworks
extends Node3D
## What the bowl sends into the sky after a great performance. The tickets pay
## for it: a first night gets a few small shells one after the other. The fuller
## the hillside and the better the performance, the more goes up, and it ends
## with everything at once.
##
## Every shell is the same handful of stars, moved by shaders/firework.gdshader.

const SHELLS := 22  # in the air at the same time
const SHOW := [4.0, 8.5]  # seconds until the big finish: the smallest show, and the biggest
const AFTER := 24.0  # seconds that single ones follow the biggest
const ENOUGH := 4.5  # seconds after the finish until there is nothing more to wait for
const SOLD_OUT := 0.95
const COLORS := [Color("ff4a3d"), Color("ffb42e"), Color("5ad1ff"), Color("b07bff"), Color("57e08a"), Color("ff6fb5"), Color("fff0cf")]
const GOLD := Color("ffb347")
## The sounds of each kind of shell. Real ones, recorded with their echo.
const BANGS := {
	"": ["boom_1", "boom_2", "boom_3", "boom_4"],
	"big": ["big_1", "big_2"],
	"willow": ["willow_1", "willow_2"],
	"crackle": ["crackle_1", "crackle_2"],
}
const LIFTS := ["lift_1", "lift_2", "lift_1", "lift_2", "whistle_1", "whistle_2"]

var flash := Vector3.ZERO  # the light it throws on everything else
var heard := Callable()  # called with the name of a sound, its pitch and volume

var _shells: Array = []  # {"node", "look", "age", "rise", "life", "color", "power"}
var _plan: Array = []  # [seconds, kind], the soonest first
var _clock := 0.0
var _budget := 1.0
var _where := AABB()  # where they open
var _ground := Vector3.ZERO


## level: how detailed the picture is.
func build(level: String) -> void:
	var stars: int = {"Low": 90, "Medium": 150, "High": 220}[level]
	if _shells and _shells[0].node.multimesh.instance_count == stars:
		return
	for s in _shells:
		s.node.queue_free()
	_shells = []
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = QuadMesh.new()
	many.instance_count = stars
	for i in stars:
		# Evenly over a ball. The shader takes the origin for the direction.
		var y := 1.0 - 2.0 * (i + 0.5) / stars
		var a := i * 2.39996
		many.set_instance_transform(i, Transform3D(Basis(), Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))))
		many.set_instance_custom_data(i, Color(_chance(i, 1.7), _chance(i, 5.3), (i * 0.61803) - floorf(i * 0.61803), _chance(i, 9.1)))
	for i in SHELLS:
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/firework.gdshader")
		look.render_priority = -20  # behind people and flames
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		node.material_override = look
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3.ONE * -900, Vector3.ONE * 1800)
		node.visible = false
		add_child(node)
		_shells.append({"node": node, "look": look, "age": 0.0, "rise": 1.0, "life": 0.0, "color": GOLD, "power": 0.0})


func _chance(i: int, k: float) -> float:
	return fposmod(sin(i * 12.9898 * k + k) * 43758.5453, 1.0)


## how: 0 for a performance that was just great, 1 for a perfect one. budget: 0
## for as few people as come to a first night, 1 for a full house. where: the
## part of the sky they open in. ground: where they are sent up. Returns how many
## seconds the show takes.
func start(how: float, budget: float, where: AABB, ground: Vector3) -> float:
	stop()
	_budget = budget
	_where = where
	_ground = ground
	var show := lerpf(SHOW[0], SHOW[1], budget)
	var many := roundi(lerpf(lerpf(3.0, 5.0, how), lerpf(9.0, 30.0, how), budget))
	for i in many:
		_plan.append([show * pow((i + randf() * 0.6) / many, 0.85), ""])
	for i in roundi(lerpf(3.0, 13.0, how) * budget):
		_plan.append([show + 0.5 + randf() * 0.9, "last"])
	if how > 0.7 and budget >= SOLD_OUT:
		_plan.append([show + 0.2, "heart"])
	_plan.append([show + 1.9, "cheer"])
	var t := show + 4.0
	while t < show + AFTER * budget:
		_plan.append([t, ""])
		t += randf_range(1.2, 3.4 - 1.6 * how)
	_plan.sort_custom(func(a, b): return a[0] < b[0])
	return show + ENOUGH


func stop() -> void:
	_plan = []
	_clock = 0.0
	flash = Vector3.ZERO
	for s in _shells:
		s.life = 0.0
		s.node.visible = false


func live(delta: float) -> void:
	_clock += delta
	while _plan and _plan[0][0] <= _clock:
		_send_up(_plan.pop_front()[1])
	flash = Vector3.ZERO
	for s in _shells:
		if s.life == 0.0:
			continue
		var before: float = s.age
		s.age += delta
		if s.age > s.life:
			s.life = 0.0
			s.node.visible = false
			continue
		s.look.set_shader_parameter("age", s.age)
		if s.age >= 0.0:
			var c: Color = s.color.srgb_to_linear()
			flash += Vector3(c.r, c.g, c.b) * exp(-s.age * 3.2) * s.power
		# Far away, so it is heard after it is seen.
		if before < s.delay and s.age >= s.delay and heard.is_valid():
			heard.call(BANGS[s.bang].pick_random(), randf_range(0.88, 1.12) * (1.18 - 0.2 * s.power), -9.0 + 5.0 * s.power + randf_range(-3.0, 0.0))


func _send_up(kind: String) -> void:
	if kind == "cheer":
		if heard.is_valid():
			heard.call("cheer_far", 1.04, -5.0)
		return
	var free := _shells.filter(func(s): return s.life == 0.0)
	if free.is_empty():
		return
	var s: Dictionary = free[0]
	var heart := kind == "heart"
	var at := _where.position + _where.size * Vector3(randf(), pow(randf(), 0.8) * lerpf(0.6, 1.0, _budget), randf())
	if heart:
		at = _where.position + _where.size * Vector3(0.5, 0.62, 0.5)
	var willow := not heart and randf() < (0.45 if kind == "last" else 0.22)
	s.crackle = not heart and not willow and randf() < 0.25
	s.bang = "crackle" if s.crackle else "willow" if willow else "big" if heart or (kind == "last" and randf() < 0.5) else ""
	s.power = 1.0 if heart or kind == "last" else randf_range(0.55, 0.9)
	s.color = Color("ff3b52") if heart else GOLD if willow else COLORS.pick_random()
	s.rise = randf_range(0.8, 1.2)
	s.age = -s.rise
	s.delay = randf_range(0.16, 0.34)
	s.life = 3.6 if willow else 3.0 if heart else 2.4
	var core: Color = s.color if heart or willow else COLORS.pick_random()
	var look: ShaderMaterial = s.look
	var values := {
		"at": at, "ground": Vector3(lerpf(at.x, _ground.x, 0.4), _ground.y, lerpf(at.z, _ground.z, 0.4)),
		"size": _where.size.y * (0.72 if heart else (0.36 + 0.46 * s.power * randf_range(0.75, 1.1)) * lerpf(0.6, 1.0, _budget)),
		"rise": s.rise, "age": s.age, "life": s.life, "crackle": 1.0 if s.crackle else 0.0,
		"fall": 0.17 if willow else 0.03 if heart else 0.09, "tail": 0.55 if willow else 0.10 if heart else 0.17,
		"shape": 2 if heart else 1 if not willow and randf() < 0.2 else 0,
		"lean": Vector2(randf_range(-0.9, 0.9), randf_range(0.5, 1.6) * [-1.0, 1.0].pick_random()),
	}
	for name_ in values:
		look.set_shader_parameter(name_, values[name_])
	for pair in [["color", s.color], ["core", core]]:
		var c: Color = pair[1].srgb_to_linear()
		look.set_shader_parameter(pair[0], Vector3(c.r, c.g, c.b))
	s.node.visible = true
	if heard.is_valid() and kind == "" and randf() < 0.6:
		heard.call(LIFTS.pick_random(), randf_range(0.88, 1.15), -13.0)
