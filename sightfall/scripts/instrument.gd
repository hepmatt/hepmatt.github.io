class_name Instrument
extends Node3D
## What the performer plays on: the body with the light of the hall on it, the
## name over the keys and, on the last step of the ladder, candles.

const ART := "res://art/play/"
const TURN := -1.05  # how the instruments stand in the hall
const GILT := Color(1.0, 0.82, 0.48)

var materials: Array = []  # those that carry light from Blender
var _plate := Label3D.new()
var _flames: ShaderMaterial


func _init(name_: String, finish: String) -> void:
	var it := Goods.find(name_)
	for part in it.parts:
		_add(part + "_case", picture(part + "_play"), picture(part + "_menu"))
		if ResourceLoader.exists(ART + part + "_small.res"):
			_add(part + "_small", null, null)
	if it.lacquer:
		lacquer(materials[0], it.parts[0], finish)
	_write(name_, it.plate)


static func picture(name_: String) -> Texture2D:
	return load(ART + name_ + ".png")


func _add(mesh: String, play: Texture2D, menu: Texture2D) -> void:
	var part := MeshInstance3D.new()
	part.mesh = load(ART + mesh + ".res")
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/baked.gdshader") if play else preload("res://shaders/baked_points.gdshader")
	if play:
		material.set_shader_parameter("play", play)
		material.set_shader_parameter("menu", menu)
	part.material_override = material
	materials.append(material)
	add_child(part)
	if part.mesh.has_meta("wicks"):
		_light(part.mesh.get_meta("wicks"))


## at is as in Blender: along the keys, towards the strings, up. tilt is how far
## the name leans back from upright.
func _write(name_: String, plate: Dictionary) -> void:
	var stand := Node3D.new()
	stand.rotation.y = TURN
	add_child(stand)
	_plate.text = name_
	_plate.font = App.display
	_plate.font_size = 96
	_plate.pixel_size = plate.size / 96.0
	_plate.outline_size = 10
	_plate.outline_modulate = Color(0.05, 0.03, 0.01, 0.75)
	_plate.double_sided = false
	_plate.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_plate.position = Vector3(plate.at.x, plate.at.z, -plate.at.y)
	_plate.rotation_degrees.x = -plate.tilt
	stand.add_child(_plate)


func _light(wicks: PackedVector3Array) -> void:
	_flames = ShaderMaterial.new()
	_flames.shader = preload("res://shaders/candle.gdshader")
	var quad := QuadMesh.new()
	quad.material = _flames
	var all := MultiMeshInstance3D.new()
	all.multimesh = MultiMesh.new()
	all.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	all.multimesh.mesh = quad
	all.multimesh.instance_count = wicks.size()
	for i in wicks.size():
		all.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.10), wicks[i]))
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(all)


func burn(heat: float) -> void:
	_plate.modulate = GILT.darkened(0.45 - 0.35 * heat)
	if _flames:
		_flames.set_shader_parameter("heat", heat)


## Black is the wood's own light from Blender. The others need two more
## pictures, which are only loaded for them.
static func lacquer(material: ShaderMaterial, piece: String, finish: String) -> void:
	var fibres: Array = Goods.find(finish).fibres
	material.shader = preload("res://shaders/baked.gdshader") if fibres.is_empty() else preload("res://shaders/baked_lacquer.gdshader")
	for p in [["coat", "_paint"], ["grain", "_grain"]]:
		material.set_shader_parameter(p[0], null if fibres.is_empty() else picture(piece + p[1]))
	if fibres:
		material.set_shader_parameter("dark", fibres[0])
		material.set_shader_parameter("pale", fibres[1])
