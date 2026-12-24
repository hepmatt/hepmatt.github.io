class_name Crowd
extends Node3D
## The people in the place, seen and heard. They go quiet when the playing is
## good and start to talk when it isn't, and take a moment after the last note
## before they clap.
##
## Each is one upright picture, all of them drawn in one go, see
## shaders/crowd.gdshader. Where they sit and stand comes with the place.

const PEOPLE := {
	"sit": {"size": Vector2(1.08, 1.62), "poses": 5},
	"stand": {"size": Vector2(1.10, 2.20), "poses": 6},
}
const FEET := 0.10  # metres of the picture below them
const NUMBERS := 8  # to a person: seated or standing, x, y, z, who, mirrored, brightness, rank

var audience: Audience  # the performance they listen to, or nobody plays
var claps := 0.0  # how many clap now, 1 all of them
var hush := 0.0

var _groups: Array[MultiMeshInstance3D] = []
var _looks: Array[ShaderMaterial] = []
var _clock := 0.0
var _left := 0.0  # how long they will go on clapping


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
			var at := Vector3(people[i + 1], people[i + 2] - FEET, people[i + 3])
			var tall := lerpf(0.95, 1.06, people[i + 7])
			many.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(size.x, size.y, size.x) * tall), at))
			many.set_instance_custom_data(n, Color(people[i + 4] + 8.0 * people[i + 5], fposmod(people[i + 7] * 7.31 + people[i + 1] * 1.7, 1.0), people[i + 6], 0))
			box = AABB(at, Vector3.ZERO) if n == 0 else box.expand(at)
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/crowd.gdshader")
		look.render_priority = -10  # behind the flames
		look.set_shader_parameter("people", load("res://art/places/crowd_%s.png" % name_))
		look.set_shader_parameter("poses", float(PEOPLE[name_].poses))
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


func listen(to: Audience) -> void:
	audience = to
	claps = 0.0
	_left = 0.0


## amount: how good it was, 1 the best.
func applaud(amount: float) -> void:
	if audience:
		audience.claps = maxf(0.05, amount)
		_left = lerpf(2.5, 9.0, amount)


func live(flame: Vector3, delta: float) -> void:
	_clock += delta
	_left = maxf(0.0, _left - delta)
	var goal := audience.claps if audience and _left > 0.0 else 0.0
	claps = lerpf(claps, goal, 1.0 - exp(-delta * (3.0 if goal > claps else 0.8)))
	hush = lerpf(hush, audience.hush if audience else 0.15, 1.0 - exp(-delta * 1.2))
	for look in _looks:
		look.set_shader_parameter("clock", _clock)
		look.set_shader_parameter("talk", 0.72 * (1.0 - hush))
		look.set_shader_parameter("still", hush)
		look.set_shader_parameter("claps", clampf(claps * 1.3 - 0.05, 0.0, 1.0))
		look.set_shader_parameter("flame", flame)
