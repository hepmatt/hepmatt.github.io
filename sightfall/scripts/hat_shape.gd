class_name HatShape
extends RefCounted
## What a hat does to the head under it: it presses the hair flat, hides what is
## inside, and throws a shadow below its rim. Works for every hat with every
## hair style, from the hat's own measurements (see hat_shape in the art tools):
## for each direction around the head, 0 being the front, how high the rim is,
## how far the brim reaches out, and the hat's radius from the rim to the top.

const AIR := 0.0055  # metres between the hair and the hat
const INSIDE := 0.012  # this far above the rim nobody sees anything
const LOOSE := 1.1  # how fast hair gets its volume back below the rim
const TAIL := 0.016  # a ponytail comes out this far below the rim

var _middle: Vector3
var _around: int
var _up: int
var _all: PackedFloat32Array


func _init(hat: Mesh) -> void:
	_all = hat.get_meta("shape")
	_middle = Vector3(_all[0], _all[1], _all[2])
	_around = int(_all[3])
	_up = int(_all[4])


## A value for each direction, between those that were measured.
func _ring(from: int, way: float) -> float:
	var at := (way / TAU + 0.5) * _around
	var i := int(at)
	return lerpf(_all[from + i % _around], _all[from + (i + 1) % _around], at - i)


func _rim(way: float) -> float:
	return _ring(5, way)


func _brim(way: float) -> float:
	return _ring(5 + _around, way)


func _radius(way: float, high: float) -> float:
	var at := (way / TAU + 0.5) * _around
	var i := int(at)
	var y := clampf(high, 0.0, 1.0) * (_up - 1)
	var j := mini(int(y), _up - 2)
	var from := 5 + 2 * _around
	var a := from + (i % _around) * _up + j
	var b := from + ((i + 1) % _around) * _up + j
	return lerpf(lerpf(_all[a], _all[a + 1], y - j), lerpf(_all[b], _all[b + 1], y - j), at - i)


static func _way(d: Vector3) -> float:
	return atan2(d.x, -d.z)


## The hair as it lies under this hat.
func press(hair: Mesh) -> Mesh:
	var arrays := hair.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var kind: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var light: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var gone := PackedByteArray()
	gone.resize(at.size())
	var drop := _tail_moves(at, kind)
	for i in at.size():
		if kind[i].x > 0.5:
			at[i] += drop
			continue
		var d := at[i] - _middle
		var r := d.length()
		var way := _way(d)
		var high := asin(clampf(d.y / r, -1.0, 1.0))
		var rim := _rim(way)
		var over := (high - rim) * r
		var room := _radius(way, (high - rim) / (PI / 2 - rim)) - AIR
		if over > INSIDE:
			gone[i] = 1
		if over < 0.0:
			room += -over * LOOSE
			light[i] *= 1.0 - 0.5 * _shadow(-over, _brim(way))
		if r > room:
			at[i] = _middle + d * (room / r)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_COLOR] = light
	arrays[Mesh.ARRAY_INDEX] = _seen(arrays[Mesh.ARRAY_INDEX], gone)
	return _mesh(arrays)


## How many corners of the hair that is seen come through the hat. For the tests.
func outside(hair: Mesh) -> int:
	var arrays := hair.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var kind: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var found := {}
	for i in arrays[Mesh.ARRAY_INDEX]:
		var d := at[i] - _middle
		var way := _way(d)
		var high := asin(clampf(d.y / d.length(), -1.0, 1.0))
		var rim := _rim(way)
		if kind[i].x < 0.5 and high > rim and d.length() > _radius(way, (high - rim) / (PI / 2 - rim)):
			found[i] = true
	return found.size()


## A ponytail starts higher than any hat ends. Under one it is tied lower.
func _tail_moves(at: PackedVector3Array, kind: PackedVector2Array) -> Vector3:
	var top := -INF
	for i in at.size():
		if kind[i].x > 0.5:
			top = maxf(top, at[i].y)
	if top == -INF:
		return Vector3.ZERO
	var root := Vector3()
	var n := 0
	for i in at.size():
		if kind[i].x > 0.5 and at[i].y > top - 0.035:
			root += at[i]
			n += 1
	root /= n
	var rim := _rim(PI)
	var r := _radius(PI, 0.0)
	var goal := _middle + Vector3(0.0, sin(rim) * r - TAIL, cos(rim) * r - AIR)
	return goal - root if goal.y < root.y else Vector3.ZERO


## The skin with the hat's shadow on it.
func shade(skin: Mesh) -> Mesh:
	var arrays := skin.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var marks: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in at.size():
		var d := at[i] - _middle
		if d.y < -0.16 or d.length_squared() > 0.04:
			continue
		var way := _way(d)
		var r := d.length()
		marks[i].b = maxf(marks[i].b, _shadow((_rim(way) - asin(clampf(d.y / r, -1.0, 1.0))) * r, _brim(way)))
	arrays[Mesh.ARRAY_COLOR] = marks
	return _mesh(arrays)


static func _shadow(below: float, brim: float) -> float:
	return maxf(exp(-maxf(below, 0.0) / 0.009), 0.85 * (1.0 - smoothstep(0.25, 1.15, below / maxf(brim, 0.001))) if brim > 0.02 else 0.0)


static func _seen(all: PackedInt32Array, gone: PackedByteArray) -> PackedInt32Array:
	var kept := PackedInt32Array()
	for i in range(0, all.size(), 3):
		if not (gone[all[i]] and gone[all[i + 1]] and gone[all[i + 2]]):
			kept.append_array([all[i], all[i + 1], all[i + 2]])
	return kept


static func _mesh(arrays: Array) -> Mesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
