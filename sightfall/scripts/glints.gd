class_name Glints
extends MultiMeshInstance3D
## Stars of light on the Virtuoso outfit, more and larger the hotter the fire.
## Each sits on a corner of the clothes and moves with the performer.

const MOST := 14
const SIZE := 0.085  # metres from tip to tip

var _spots: Array = []  # {part, at, normal, bones, weights}
var _stars: Array = []  # {spot, age, life, size}
var _body: Skeleton3D
var _binds: Array = []


func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/glint.gdshader")
	quad.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = quad
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	cast_shadow = SHADOW_CASTING_SETTING_OFF


## Takes every seventh corner of the parts that have stones.
func wear(body: Skeleton3D, parts: Array) -> void:
	_body = body
	_spots.clear()
	_stars.clear()
	_binds = range(body.get_bone_count()).map(func(i): return body.get_bone_global_rest(i).affine_inverse())
	for part in parts:
		var a: Array = part.mesh.surface_get_arrays(0)
		var each: int = a[Mesh.ARRAY_BONES].size() / a[Mesh.ARRAY_VERTEX].size()
		for i in range(0, a[Mesh.ARRAY_VERTEX].size(), 7):
			_spots.append({"at": a[Mesh.ARRAY_VERTEX][i], "normal": a[Mesh.ARRAY_NORMAL][i],
				"bones": a[Mesh.ARRAY_BONES].slice(i * each, i * each + each), "weights": a[Mesh.ARRAY_WEIGHTS].slice(i * each, i * each + each)})
	visible = not _spots.is_empty()


func shine(heat: float, delta: float) -> void:
	if not visible:
		multimesh.visible_instance_count = 0
		return
	for star in _stars:
		star.age += delta
	_stars = _stars.filter(func(s): return s.age < s.life)
	# Two or three a second when calm, some thirty at full fire.
	if _stars.size() < MOST and randf() < delta * (2.0 + 34.0 * heat * heat):
		_light_one(heat)
	multimesh.visible_instance_count = _stars.size()
	for i in _stars.size():
		var star: Dictionary = _stars[i]
		var k := sin(PI * star.age / star.life)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * star.size * (0.5 + 0.5 * k)), _place(star.spot).origin))
		multimesh.set_instance_color(i, Color(1, 1, 1, k * (0.5 + 0.9 * heat)))


## Only where the camera can see it.
func _light_one(heat: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for attempt in 6:
		var spot: Dictionary = _spots.pick_random()
		var here := _place(spot)
		var seen: Vector3 = global_transform.affine_inverse() * camera.global_position - here.origin
		if (here.basis * spot.normal).dot(seen.normalized()) > 0.35:
			_stars.append({"spot": spot, "age": 0.0, "life": randf_range(0.18, 0.42), "size": SIZE * randf_range(0.5, 1.0) * (0.7 + 0.8 * heat)})
			return


## Where a corner is now that the bones have moved.
func _place(spot: Dictionary) -> Transform3D:
	var at := Vector3()
	var most := 0
	for i in spot.bones.size():
		if spot.weights[i] > spot.weights[most]:
			most = i
		if spot.weights[i] > 0.0:
			at += spot.weights[i] * (_body.get_bone_global_pose(spot.bones[i]) * (_binds[spot.bones[i]] * spot.at))
	return Transform3D((_body.get_bone_global_pose(spot.bones[most]) * _binds[spot.bones[most]]).basis, at)
