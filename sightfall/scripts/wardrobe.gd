class_name Wardrobe
extends RefCounted
## The performer's body, hair and clothes, put together from what is chosen.
## What there is to wear, see Goods.
##
## The body and every garment are a mesh and a picture of the light on it, both
## from Blender. Only what is worn is loaded. Colors and prints are put on by
## the shaders, so they cost nothing.

const DEFAULT := {
	"who": "Woman", "skin": "Tan", "hair_color": "Brown",
	"hair": {"Woman": "Ponytail", "Man": "Short"},
	"Hat": "", "Top": "Plain t-shirt", "Bottom": "Jeans", "Shoes": "Sneakers",
	"Instrument": "Plastio", "Finish": "Black",
	"color": {},
}
const PEOPLE := {"Woman": "woman", "Man": "man"}
const HAIR := {
	"Woman": {"Ponytail": "ponytail01", "Bob": "bob02", "Braid": "braid01", "Long": "long01", "Crop": "afro01"},
	"Man": {"Short": "short02", "Side part": "short03", "Slicked back": "short04", "Crop": "afro01"},
}
## Amounts of light that come back, not screen colors.
const SKINS := {"Fair": Vector3(1.12, 1.10, 1.08), "Tan": Vector3(0.86, 0.74, 0.62), "Olive": Vector3(0.66, 0.52, 0.38),
	"Brown": Vector3(0.40, 0.27, 0.19), "Deep": Vector3(0.19, 0.115, 0.08)}
const HAIR_COLORS := {"Black": Vector3(0.018, 0.016, 0.017), "Dark brown": Vector3(0.060, 0.032, 0.020), "Brown": Vector3(0.15, 0.075, 0.038),
	"Auburn": Vector3(0.24, 0.060, 0.024), "Blonde": Vector3(0.56, 0.36, 0.16), "Silver": Vector3(0.46, 0.47, 0.49), "Violet": Vector3(0.20, 0.05, 0.36)}
const ART := "res://art/look/"
## What is worn over what.
const OVER := {"Bottom": ["Top"], "Shoes": ["Bottom"]}
const DEPTH := 0.02  # metres
const UNDER := "Under"  # the t-shirt that shows in the neck of a sweatshirt


## A complete choice out of whatever was saved, by any version. Only what is
## owned can be worn.
static func tidy(saved: Dictionary, owned: Dictionary) -> Dictionary:
	var look: Dictionary = DEFAULT.duplicate(true)
	for pair in [["who", PEOPLE], ["skin", SKINS], ["hair_color", HAIR_COLORS]]:
		_keep(look, saved, pair[0], pair[1])
	for who in HAIR:
		_keep(look.hair, saved.get("hair"), who, HAIR[who])
	for slot in Goods.SLOTS:
		var name_ = saved.get(slot)
		if name_ is String and (name_ == "" and slot == "Hat" or Goods.has(slot, name_) and Goods.owns(owned, name_)):
			look[slot] = name_
	if saved.get("color") is Dictionary:
		for name_ in saved.color:
			if Goods.find(name_):
				_keep(look.color, saved.color, name_, Goods.COLORS)
	return look


static func _keep(into: Dictionary, saved, key: String, known: Dictionary) -> void:
	if saved is Dictionary and saved.get(key) is String and known.has(saved[key]):
		into[key] = saved[key]


## A body for Pianist.seat, dressed and with its hair done.
static func dress(look: Dictionary) -> Skeleton3D:
	var who: String = PEOPLE[look.who]
	var skeleton: Skeleton3D = load(ART + who + ".scn").instantiate()
	var skin := skeleton.create_skin_from_rest_transforms()
	var worn := {}
	for slot in Goods.WORN:
		if look[slot]:
			worn[slot] = load(ART + who + "_" + Goods.find(look[slot]).cut + ".res")
	var under: String = Goods.find(look.Top).get("under", "")
	if under:
		worn[UNDER] = load(ART + who + "_" + under + ".res")
		_add(skeleton, skin, UNDER, _under(worn[UNDER], [_asks(worn.Top, under)]), _cloth(who + "_" + under, {"cut": under}))
		skeleton.get_node(UNDER).material_override.set_shader_parameter("cloth", Goods.COLORS.White)
	for slot in worn:
		if slot == UNDER:
			continue
		var piece := Goods.find(look[slot])
		var over: Array = OVER.get(slot, []).map(func(o): return _asks(worn[o], piece.cut))
		_add(skeleton, skin, slot, _under(worn[slot], over), _cloth(who + "_" + piece.cut, piece))
	var hat = HatShape.new(worn.Hat) if worn.has("Hat") else null
	var hair: String = HAIR[look.who][look.hair[look.who]]
	var locks: Mesh = load(ART + who + "_hair_" + hair + ".res")
	var body := _under(_shade(load(ART + who + "_skin.res"), locks), worn.values().map(_asks.bind("")))
	_add(skeleton, skin, "Body", hat.shade(body) if hat else body,
		_material(preload("res://shaders/person.gdshader"), {"base": who + "_skin_color", "light": who + "_skin_light"}))
	var strands := _material(preload("res://shaders/strands.gdshader"), {"strands": "hair_" + hair})
	strands.next_pass = _material(preload("res://shaders/wisps.gdshader"), {"strands": "hair_" + hair})
	_add(skeleton, skin, "Hair", hat.press(locks) if hat else locks, strands)
	tint(skeleton, look)
	return skeleton


## The skin with the shadow that this hair throws on it.
static func _shade(skin: Mesh, locks: Mesh) -> Mesh:
	var dark: PackedByteArray = locks.get_meta("shade")
	var arrays := skin.surface_get_arrays(0)
	var marks: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in marks.size():
		marks[i].b = dark[i] / 255.0
	arrays[Mesh.ARRAY_COLOR] = marks
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _material(shader: Shader, pictures: Dictionary) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for p in pictures:
		material.set_shader_parameter(p, load(ART + pictures[p] + ".png"))
	return material


static func _add(skeleton: Skeleton3D, skin: Skin, name_: String, mesh: Mesh, material: ShaderMaterial) -> void:
	var part := MeshInstance3D.new()
	part.name = name_
	part.mesh = mesh
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.skin = skin
	skeleton.add_child(part)
	part.skeleton = NodePath("..")


static func _cloth(cut: String, piece: Dictionary) -> ShaderMaterial:
	if piece.has("gems"):
		return _material(preload("res://shaders/gems.gdshader"), {"light": cut + "_light", "gems": cut + "_gems", "sequins": "sequins"})
	var pictures := {"light": cut + "_light"}
	if piece.cut in Goods.TWO_TONE:
		pictures.base = cut + "_base"
	if piece.has("print"):
		pictures.print = "print_" + piece.print
	var material := _material(preload("res://shaders/cloth.gdshader"), pictures)
	for p in ["ink", "ink_2", "trim", "gloss"]:
		if piece.has(p):
			material.set_shader_parameter(p, piece[p])
	if piece.has("size"):
		material.set_shader_parameter("repeats", Vector2.ONE / piece.size)
	return material


static func tint(skeleton: Skeleton3D, look: Dictionary) -> void:
	skeleton.get_node("Body").material_override.set_shader_parameter("skin", SKINS[look.skin])
	var strands: ShaderMaterial = skeleton.get_node("Hair").material_override
	for m in [strands, strands.next_pass]:
		m.set_shader_parameter("color", HAIR_COLORS[look.hair_color])
	for slot in Goods.WORN:
		if look[slot]:
			skeleton.get_node(slot).material_override.set_shader_parameter("cloth", Goods.color(look, look[slot]))


# --- Under the clothes --------------------------------------------------------

## What a garment asks of something under it, the skin or another cut: how far
## and where to each corner has to give way over all the movements of playing,
## in 127ths of DEPTH, and one bit for each corner that is out of sight for good.
static func _asks(garment: Mesh, under: String) -> Array:
	return garment.get_meta("under", {}).get(under, [])


## The same surface, tucked under what is worn over it, and without the
## triangles that nobody can see. Else it would show through wherever the cloth
## comes close.
static func _under(mesh: Mesh, asked: Array) -> Mesh:
	asked = asked.filter(func(a): return not a.is_empty())
	if asked.is_empty():
		return mesh
	var arrays := mesh.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var seen := PackedByteArray()
	seen.resize(at.size())
	seen.fill(1)
	for i in at.size():
		var most := Vector3()
		for a in asked:
			var way := Vector3(a[0].decode_s8(i * 3), a[0].decode_s8(i * 3 + 1), a[0].decode_s8(i * 3 + 2))
			if way.length_squared() > most.length_squared():
				most = way
			if a[1][i >> 3] >> (i & 7) & 1:
				seen[i] = 0
		at[i] += most * (DEPTH / 127.0)
	var all: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	for i in range(0, all.size(), 3):
		if seen[all[i]] or seen[all[i + 1]] or seen[all[i + 2]]:
			kept.append_array([all[i], all[i + 1], all[i + 2]])
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_INDEX] = kept
	var rest := ArrayMesh.new()
	rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return rest
