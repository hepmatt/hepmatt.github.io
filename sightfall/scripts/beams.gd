class_name Beams
extends Node3D
## Light that shows in the haze under the lamps of a place. It grows with the
## fire and swings a little.

const NUMBERS := 12  # to a beam: from, to, how wide there and there, color, strength
const SIDES := 20

var _looks: Array[ShaderMaterial] = []
var _colors: Array[Vector3] = []
var _clock := 0.0


func fill(beams: PackedFloat32Array) -> void:
	for old in get_children():
		old.queue_free()
	_looks = []
	_colors = []
	for i in range(0, beams.size(), NUMBERS):
		var from := Vector3(beams[i], beams[i + 1], beams[i + 2])
		var to := Vector3(beams[i + 3], beams[i + 4], beams[i + 5])
		var look := ShaderMaterial.new()
		look.shader = preload("res://shaders/beam.gdshader")
		look.render_priority = -5  # over the listeners, behind the flames
		var beam := MeshInstance3D.new()
		beam.mesh = _cone(from.distance_to(to), beams[i + 6], beams[i + 7])
		beam.material_override = look
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = from
		beam.basis = Basis(Quaternion(Vector3.UP, (to - from).normalized()))
		beam.set_meta("rest", beam.basis)
		add_child(beam)
		_looks.append(look)
		_colors.append(Vector3(beams[i + 8], beams[i + 9], beams[i + 10]) * beams[i + 11])


func _cone(length: float, near: float, far: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for end in 2:
		for i in SIDES + 1:
			var a := TAU * i / SIDES
			var out := Vector3(cos(a), 0, sin(a))
			tool.set_normal(Vector3(out.x, (near - far) / length, out.z).normalized())
			tool.set_uv(Vector2(float(i) / SIDES, end))
			tool.add_vertex(out * (far if end else near) + Vector3(0, length * end, 0))
	for i in SIDES:
		for k in [i, i + 1, i + SIDES + 1, i + 1, i + SIDES + 2, i + SIDES + 1]:
			tool.add_index(k)
	return tool.commit()


func live(heat: float, delta: float) -> void:
	_clock += delta
	for i in _looks.size():
		var beam := get_child(get_child_count() - _looks.size() + i)
		var swing := 0.05 + 0.08 * heat
		beam.basis = beam.get_meta("rest") * Basis(Vector3.RIGHT, swing * sin(_clock * 0.45 + i * 1.9)) * Basis(Vector3.BACK, swing * sin(_clock * 0.37 + i * 2.7))
		_looks[i].set_shader_parameter("color", _colors[i] * (0.05 + 0.13 * heat))
