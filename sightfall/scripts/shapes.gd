class_name Shapes
## Meshes made in code, so that they can have any size without stretched edges.


## A box with rounded edges. Its middle is at the origin.
static func box(size: Vector3, radius: float, steps := 3) -> ArrayMesh:
	var half := size / 2
	var r := minf(radius, minf(half.x, minf(half.y, half.z)))
	var core := half - Vector3.ONE * r
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	# Along each edge: the rounding of one corner, then of the other.
	var marks: Array = []
	for i in steps + 1:
		marks.append([-1.0, -cos(PI / 2 * i / steps)])
	for i in steps + 1:
		marks.append([1.0, sin(PI / 2 * i / steps)])
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var from := points.size()
			for a: Array in marks:
				for b: Array in marks:
					var corner := Vector3.ZERO
					corner[axis] = side * core[axis]
					corner[u] = a[0] * core[u]
					corner[v] = b[0] * core[v]
					var way := n
					way[u] = tan(a[1] * PI / 4)
					way[v] = tan(b[1] * PI / 4)
					way = way.normalized()
					points.append(corner + way * r)
					normals.append(way)
					uvs.append(Vector2(a[1], b[1]) * 0.5 + Vector2(0.5, 0.5))
			var row := marks.size()
			for i in row - 1:
				for j in row - 1:
					var p := from + i * row + j
					var quad := [p, p + row, p + 1, p + 1, p + row, p + row + 1]
					if side > 0:
						quad = [p, p + 1, p + row, p + 1, p + row + 1, p + row]
					index.append_array(PackedInt32Array(quad))
	return _mesh(points, normals, uvs, index)


## A pill lying along z, one unit in radius. The shader pulls its ends apart.
static func pill(around := 20, caps := 7) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var rings: Array = []
	for i in caps + 1:
		rings.append([-1.0, -cos(PI / 2 * i / caps)])
	for i in caps + 1:
		rings.append([1.0, sin(PI / 2 * i / caps)])
	for ring: Array in rings:
		for k in around + 1:
			var a := TAU * k / around
			var wide := sqrt(maxf(0.0, 1.0 - ring[1] * ring[1]))
			var p := Vector3(cos(a) * wide, sin(a) * wide, ring[1])
			points.append(p)
			normals.append(p)
			uvs.append(Vector2(ring[0], 0))
	for i in rings.size() - 1:
		for k in around:
			var p := i * (around + 1) + k
			index.append_array(PackedInt32Array([p, p + around + 1, p + 1, p + 1, p + around + 1, p + around + 2]))
	return _mesh(points, normals, uvs, index)


## Heavy cloth: a sheet with deep, uneven folds, fuller towards the floor.
static func curtain(width: float, height: float, folds: int, depth: float) -> ArrayMesh:
	var across := folds * 14
	var down := 10
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for j in down + 1:
		var y := height * (1.0 - float(j) / down)
		for i in across + 1:
			var x := width * (float(i) / across - 0.5)
			points.append(Vector3(x, y, _fold(float(i) / across * folds, float(j) / down) * depth))
			uvs.append(Vector2(float(i) / across * folds, float(j) / down))
	for j in down + 1:
		for i in across + 1:
			var a := points[j * (across + 1) + maxi(i - 1, 0)]
			var b := points[j * (across + 1) + mini(i + 1, across)]
			var d := b - a
			normals.append(Vector3(-d.z, 0, d.x).normalized())
	for j in down:
		for i in across:
			var p := j * (across + 1) + i
			index.append_array(PackedInt32Array([p, p + 1, p + across + 1, p + 1, p + across + 2, p + across + 1]))
	return _mesh(points, normals, uvs, index)


static func _fold(x: float, down: float) -> float:
	var bend := x + 0.22 * sin(x * 1.7 + 0.6) + 0.13 * sin(x * 0.63 + 2.0 + down * 0.7)
	var wave := absf(sin(bend * PI))
	return (pow(wave, 0.7) + 0.16 * sin(bend * 7.1 + down)) * (0.72 + 0.28 * down)


static func _mesh(points: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, index: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = points
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_INDEX] = index
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
