class_name PdfText
extends RefCounted
## Pulls the text and the pictures out of a PDF, in reading order, as a
## browser or word processor prints it. A page whose music is drawn with lines
## and curves becomes a picture too.

const STAFF_SPACE := 14.0  # pixels between two staff lines in a picture made from a drawing

var _b: PackedByteArray
var _p := 0
var _objects := {}
var _fonts := {}
var _runs: Array = []
var _pictures: Array = []
var _drawing: Array = []  # what the page draws: how to fill, how wide the lines are, and an SVG path
var _levels: Array = []  # the heights at which it has long level lines


static func read(bytes: PackedByteArray) -> Dictionary:
	return PdfText.new()._read(bytes)


func _read(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 8 or bytes.slice(0, 5).get_string_from_ascii() != "%PDF-":
		return {"ok": false, "error": "This is not a readable PDF."}
	_load_objects(bytes)
	var pages := []
	for id in _objects:
		var o = _objects[id].v
		if o is Dictionary and o.get("/Type", "") == "/Catalog":
			pages = []
			_walk(o.get("/Pages"), {}, pages, 0)
	if pages.is_empty():
		return {"ok": false, "error": "This PDF is locked or damaged, so its text could not be read."}
	for i in pages.size():
		_read_page(pages[i], i)
	_pictures.sort_custom(func(a, b): return a.page < b.page or (a.page == b.page and a.y > b.y))
	return {"ok": true, "text": _lines(), "images": _pictures.map(func(p): return p.image)}


# --- Objects ----------------------------------------------------------------

func _load_objects(bytes: PackedByteArray) -> void:
	# Same length as the file, with bytes a string can't hold blanked out.
	var clean := bytes.duplicate()
	for i in clean.size():
		if clean[i] > 126 or clean[i] < 9:
			clean[i] = 32
	var s := clean.get_string_from_ascii()
	var end := 0
	for m in RegEx.create_from_string("(\\d+)\\s+\\d+\\s+obj\\b").search_all(s):
		if m.get_start() < end:
			continue
		_b = bytes
		_p = m.get_end()
		var v = _value()
		var o := {"v": v, "raw": PackedByteArray()}
		_skip()
		if v is Dictionary and s.substr(_p, 6) == "stream":
			var from := _p + 6
			if from < bytes.size() and bytes[from] == 13:
				from += 1
			if from < bytes.size() and bytes[from] == 10:
				from += 1
			var stop := s.find("endstream", from)
			if v.get("/Length") is float and s.substr(from + int(v["/Length"]), 12).strip_edges().begins_with("endstream"):
				stop = from + int(v["/Length"])
			if stop < 0:
				stop = bytes.size()
			o.raw = bytes.slice(from, stop)
			_p = stop
		end = _p
		_objects[int(m.get_string(1))] = o
	for id in _objects.keys():
		var o: Dictionary = _objects[id]
		if o.v is Dictionary and o.v.get("/Type", "") == "/ObjStm":
			_unpack(o)


func _unpack(o: Dictionary) -> void:
	var data := _data(o)
	_b = data
	_p = 0
	var head := []
	for i in int(o.v.get("/N", 0)) * 2:
		head.append(_value())
	for i in range(0, head.size(), 2):
		if head[i] is float and head[i + 1] is float:
			_b = data
			_p = int(o.v.get("/First", 0)) + int(head[i + 1])
			if not _objects.has(int(head[i])):
				_objects[int(head[i])] = {"v": _value(), "raw": PackedByteArray()}


func _data(o: Dictionary) -> PackedByteArray:
	var filter = _get(o.v.get("/Filter"))
	if filter is Array:
		filter = filter[0] if filter.size() == 1 else ""
	if filter == null:
		return o.raw
	if filter != "/FlateDecode" or o.raw.is_empty():
		return PackedByteArray()
	return o.raw.decompress_dynamic(64 * 1024 * 1024, FileAccess.COMPRESSION_DEFLATE)


func _get(v: Variant) -> Variant:
	var depth := 0
	while v is Vector2i and depth < 10:
		v = _objects.get(v.x, {"v": null}).v
		depth += 1
	return v


func _walk(ref: Variant, inherited: Dictionary, pages: Array, depth: int) -> void:
	var node = _get(ref)
	if not node is Dictionary or depth > 30:
		return
	var res = node.get("/Resources", inherited)
	var kids = _get(node.get("/Kids"))
	if kids is Array:
		for k in kids:
			_walk(k, res if res is Dictionary else {"ref": res}, pages, depth + 1)
	else:
		pages.append({"page": node, "res": res.get("ref", res) if res is Dictionary else res})


# --- Reading values ---------------------------------------------------------

func _skip() -> void:
	while _p < _b.size():
		if _b[_p] == 37:  # a comment runs to the end of the line
			while _p < _b.size() and _b[_p] != 10 and _b[_p] != 13:
				_p += 1
		elif _b[_p] > 32:
			return
		else:
			_p += 1


## Numbers become float, names keep their slash, references become Vector2i,
## strings become byte arrays, and operators are returned as {"op": name}.
func _value() -> Variant:
	_skip()
	if _p >= _b.size():
		return null
	var c := _b[_p]
	if c == 60 and _p + 1 < _b.size() and _b[_p + 1] == 60:
		_p += 2
		var d := {}
		while _p < _b.size():
			_skip()
			if _p + 1 >= _b.size() or _b[_p] == 62:
				_p += 2
				break
			var k = _value()
			var v = _value()
			if k is String:
				d[k] = v
			elif k == null:
				break
		return d
	if c == 91:
		_p += 1
		var a := []
		while _p < _b.size():
			_skip()
			if _p >= _b.size() or _b[_p] == 93:
				_p += 1
				break
			a.append(_value())
		return a
	if c == 40:
		return _literal()
	if c == 60:
		var hex := ""
		_p += 1
		while _p < _b.size() and _b[_p] != 62:
			if _b[_p] > 32:
				hex += char(_b[_p])
			_p += 1
		_p += 1
		return (hex + ("0" if hex.length() % 2 else "")).hex_decode()
	if c == 47:
		var from := _p
		_p += 1
		while _p < _b.size() and _regular(_b[_p]):
			_p += 1
		return _b.slice(from, _p).get_string_from_ascii()
	if (c >= 48 and c <= 57) or c in [43, 45, 46]:
		var n := _number()
		# "12 0 R" is a reference to object 12.
		if c >= 48 and c <= 57 and n == floorf(n):
			var back := _p
			_skip()
			var digits := _p
			while _p < _b.size() and _b[_p] >= 48 and _b[_p] <= 57:
				_p += 1
			if _p > digits:
				_skip()
				if _p < _b.size() and _b[_p] == 82 and (_p + 1 >= _b.size() or not _regular(_b[_p + 1])):
					_p += 1
					return Vector2i(int(n), 0)
			_p = back
		return n
	var start := _p
	while _p < _b.size() and _regular(_b[_p]):
		_p += 1
	if _p == start:
		_p += 1
	return {"op": _b.slice(start, _p).get_string_from_ascii()}


func _number() -> float:
	var from := _p
	_p += 1
	while _p < _b.size() and ((_b[_p] >= 48 and _b[_p] <= 57) or _b[_p] in [45, 46]):
		_p += 1
	return float(_b.slice(from, _p).get_string_from_ascii())


func _regular(c: int) -> bool:
	return c > 32 and c not in [40, 41, 60, 62, 91, 93, 123, 125, 47, 37]


func _literal() -> PackedByteArray:
	var out := PackedByteArray()
	var depth := 1
	_p += 1
	while _p < _b.size():
		var c := _b[_p]
		_p += 1
		if c == 92 and _p < _b.size():
			var e := _b[_p]
			_p += 1
			if e >= 48 and e <= 55:
				var v := e - 48
				for i in 2:
					if _p < _b.size() and _b[_p] >= 48 and _b[_p] <= 55:
						v = v * 8 + _b[_p] - 48
						_p += 1
				out.append(v & 255)
			elif e == 13 or e == 10:
				if e == 13 and _p < _b.size() and _b[_p] == 10:
					_p += 1
			else:
				out.append({110: 10, 114: 13, 116: 9, 98: 8, 102: 12}.get(e, e))
			continue
		if c == 40:
			depth += 1
		elif c == 41:
			depth -= 1
			if depth == 0:
				break
		out.append(c)
	return out


# --- Fonts ------------------------------------------------------------------

func _font(ref: Variant) -> Dictionary:
	if ref is Vector2i and _fonts.has(ref):
		return _fonts[ref]
	var out := {"wide": false, "map": {}, "w": {}, "dw": 0.5}
	var f = _get(ref)
	if f is Dictionary:
		out.wide = f.get("/Subtype", "") == "/Type0"
		var tu = f.get("/ToUnicode")
		if tu is Vector2i and _objects.has(tu.x):
			_read_cmap(_data(_objects[tu.x]), out.map)
		if out.wide:
			var kids = _get(f.get("/DescendantFonts"))
			var d = _get(kids[0]) if kids is Array and kids else null
			if d is Dictionary:
				out.dw = float(d.get("/DW", 1000.0)) / 1000.0
				_read_widths(_get(d.get("/W")), out.w)
		else:
			var ws = _get(f.get("/Widths"))
			var first = _get(f.get("/FirstChar"))
			if ws is Array and first is float:
				# Type 3 fonts measure in their own units.
				var fm = _get(f.get("/FontMatrix"))
				var unit: float = fm[0] if fm is Array and fm and f.get("/Subtype", "") == "/Type3" else 0.001
				for i in ws.size():
					var w = _get(ws[i])
					if w is float:
						out.w[int(first) + i] = w * unit
	if ref is Vector2i:
		_fonts[ref] = out
	return out


func _read_widths(list: Variant, out: Dictionary) -> void:
	if not list is Array:
		return
	var i := 0
	while i + 1 < list.size():
		var next = _get(list[i + 1])
		if next is Array:
			for k in next.size():
				out[int(list[i]) + k] = float(next[k]) / 1000.0
			i += 2
		elif i + 2 < list.size():
			for k in range(int(list[i]), mini(int(next), int(list[i]) + 65535) + 1):
				out[k] = float(list[i + 2]) / 1000.0
			i += 3
		else:
			break


func _read_cmap(data: PackedByteArray, map: Dictionary) -> void:
	_b = data
	_p = 0
	var args := []
	while _p < _b.size():
		var v = _value()
		if v == null:
			break
		if not (v is Dictionary and v.has("op")):
			args.append(v)
			continue
		if v.op == "endbfchar":
			for i in range(0, args.size() - 1, 2):
				if args[i] is PackedByteArray and args[i + 1] is PackedByteArray:
					map[_code(args[i])] = _utf16(args[i + 1])
		elif v.op == "endbfrange":
			for i in range(0, args.size() - 2, 3):
				if not args[i] is PackedByteArray or not args[i + 1] is PackedByteArray:
					continue
				var lo := _code(args[i])
				for k in mini(_code(args[i + 1]) - lo + 1, 65536):
					if args[i + 2] is Array:
						if k < args[i + 2].size():
							map[lo + k] = _utf16(args[i + 2][k])
					else:
						var t := _utf16(args[i + 2])
						if t:
							map[lo + k] = t.left(-1) + char(t.unicode_at(t.length() - 1) + k)
		args.clear()


func _code(b: PackedByteArray) -> int:
	var v := 0
	for x in b:
		v = v << 8 | x
	return v


func _utf16(b: PackedByteArray) -> String:
	var s := ""
	var i := 0
	while i + 1 < b.size():
		var u := b[i] << 8 | b[i + 1]
		i += 2
		if u >= 0xD800 and u < 0xDC00 and i + 1 < b.size():
			u = 0x10000 + ((u - 0xD800) << 10) + ((b[i] << 8 | b[i + 1]) - 0xDC00)
			i += 2
		if u > 0:
			s += char(u)
	return s


# --- Pages ------------------------------------------------------------------

func _read_page(entry: Dictionary, number: int) -> void:
	var refs = entry.page.get("/Contents")
	if refs is Vector2i and _get(refs) is Array:
		refs = _get(refs)
	if not refs is Array:
		refs = [refs]
	var data := PackedByteArray()
	for r in refs:
		if r is Vector2i and _objects.has(r.x):
			data.append_array(_data(_objects[r.x]))
			data.append(10)
	_drawing.clear()
	_levels.clear()
	var before := _pictures.size()
	_run(data, _get(entry.res), Transform2D.IDENTITY, number, 0)
	if _pictures.size() == before:
		var img := _draw(_get(entry.page.get("/MediaBox")))
		if img:
			_pictures.append({"page": number, "y": 0.0, "image": img})


## The drawing as a picture, if it has staff lines, at a size the reader likes.
func _draw(box: Variant) -> Image:
	_levels.sort()
	var gaps := {}
	for i in _levels.size() - 1:
		var gap := snappedf(_levels[i + 1] - _levels[i], 0.1)
		if gap > 2.0 and gap < 20.0:
			gaps[gap] = gaps.get(gap, 0) + 1
	var space := 0.0
	for gap in gaps:
		if gaps[gap] > gaps.get(space, 3):
			space = gap
	if space == 0.0:
		return null
	var area := Rect2(0, 0, 612, 792)
	if box is Array and box.size() == 4:
		area = Rect2(_num(box[0]), _num(box[1]), _num(box[2]) - _num(box[0]), _num(box[3]) - _num(box[1]))
	# A line can be given as "as thin as possible", but the reader has to see it.
	var shapes := PackedStringArray()
	for d in _drawing:
		shapes.append("<path %s stroke-width=\"%.3f\" d=\"%s\"/>" % [d[0], maxf(d[1], space * 0.1), d[2]])
	var svg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%.2f\" height=\"%.2f\"><rect width=\"100%%\" height=\"100%%\" fill=\"#fff\"/><g transform=\"matrix(1 0 0 -1 %.2f %.2f)\">%s</g></svg>" % [area.size.x, area.size.y, -area.position.x, area.end.y, "".join(shapes)]
	var img := Image.new()
	return img if img.load_svg_from_string(svg, minf(STAFF_SPACE / space, 6000.0 / maxf(area.size.x, area.size.y))) == OK else null


## Adds a finished shape to the drawing. Light ones are paper, not ink.
func _ink(path: PackedStringArray, fill: bool, stroke: bool, even: bool, st: Dictionary, ctm: Transform2D) -> void:
	fill = fill and st.fill < 0.6
	stroke = stroke and st.stroke < 0.6
	if path.is_empty() or not (fill or stroke):
		return
	var how := "fill=\"%s\" stroke=\"%s\" fill-rule=\"%s\"" % ["#000" if fill else "none", "#000" if stroke else "none", "evenodd" if even else "nonzero"]
	_drawing.append([how, st.width * sqrt(absf(ctm.determinant())), "".join(path)])


## How dark a color is, from 0 for black to 1 for white.
func _light(n: Array) -> float:
	match n.size():
		1:
			return n[0]
		3:
			return (n[0] + n[1] + n[2]) / 3.0
		4:
			return 1.0 - minf(1.0, (n[0] + n[1] + n[2]) / 3.0 + n[3])
	return 0.0


func _run(data: PackedByteArray, res: Variant, ctm: Transform2D, page: int, depth: int) -> void:
	var fonts = _get(res.get("/Font")) if res is Dictionary else null
	var forms = _get(res.get("/XObject")) if res is Dictionary else null
	var stack := []
	var tm := Transform2D.IDENTITY
	var line := Transform2D.IDENTITY
	var st := {"font": {}, "size": 1.0, "lead": 0.0, "c": 0.0, "w": 0.0, "h": 1.0, "fill": 0.0, "stroke": 0.0, "width": 1.0}
	var path := PackedStringArray()
	var at := Vector2.ZERO
	var a := []
	var p := 0
	while p < data.size():
		_b = data
		_p = p
		var v = _value()
		p = _p
		if v == null:
			break
		if not (v is Dictionary and v.has("op")):
			a.append(v)
			continue
		var n := a.filter(func(x): return x is float)
		match v.op:
			"q":
				stack.append([ctm, st.duplicate()])
			"Q":
				if stack:
					var s: Array = stack.pop_back()
					ctm = s[0]
					st = s[1]
			"cm":
				if n.size() == 6:
					ctm = ctm * _matrix(n)
			"w":
				st.width = n[0] if n else 1.0
			"g", "rg", "k", "sc", "scn":
				st.fill = _light(n)
			"G", "RG", "K", "SC", "SCN":
				st.stroke = _light(n)
			"m", "l":
				if n.size() == 2:
					var to := ctm * Vector2(n[0], n[1])
					if v.op == "l":
						_level(at, to)
					path.append("%s%.3f %.3f" % ["M" if v.op == "m" else "L", to.x, to.y])
					at = to
			"c", "v", "y":
				if n.size() == (6 if v.op == "c" else 4):
					var to := ctm * Vector2(n[-2], n[-1])
					var one := at if v.op == "v" else ctm * Vector2(n[0], n[1])
					var two := to if v.op == "y" else ctm * Vector2(n[-4], n[-3])
					path.append("C%.3f %.3f %.3f %.3f %.3f %.3f" % [one.x, one.y, two.x, two.y, to.x, to.y])
					at = to
			"re":
				if n.size() == 4:
					var c: Array = [Vector2(n[0], n[1]), Vector2(n[0] + n[2], n[1]), Vector2(n[0] + n[2], n[1] + n[3]), Vector2(n[0], n[1] + n[3])].map(func(q): return ctm * q)
					_level(c[0], c[1])
					path.append("M%.3f %.3fL%.3f %.3fL%.3f %.3fL%.3f %.3fZ" % [c[0].x, c[0].y, c[1].x, c[1].y, c[2].x, c[2].y, c[3].x, c[3].y])
			"h":
				path.append("Z")
			"f", "F", "f*", "S", "s", "B", "B*", "b", "b*", "n":
				if v.op in ["s", "b", "b*"]:
					path.append("Z")
				_ink(path, v.op[0] in ["f", "F", "B", "b"], v.op[0] in ["S", "s", "B", "b"], v.op.ends_with("*"), st, ctm)
				path.clear()
			"BT":
				tm = Transform2D.IDENTITY
				line = tm
			"Tm":
				if n.size() == 6:
					line = _matrix(n)
					tm = line
			"Td", "TD":
				if n.size() == 2:
					if v.op == "TD":
						st.lead = -n[1]
					line = line * Transform2D(0, Vector2(n[0], n[1]))
					tm = line
			"T*":
				line = line * Transform2D(0, Vector2(0, -st.lead))
				tm = line
			"TL":
				st.lead = n[0] if n else 0.0
			"Tc":
				st.c = n[0] if n else 0.0
			"Tw":
				st.w = n[0] if n else 0.0
			"Tz":
				st.h = n[0] / 100.0 if n else 1.0
			"Tf":
				if a.size() == 2 and fonts is Dictionary and a[0] is String and a[1] is float:
					st.font = _font(fonts.get(a[0]))
					st.size = a[1]
			"Tj", "TJ", "'", "\"":
				if v.op in ["'", "\""]:
					line = line * Transform2D(0, Vector2(0, -st.lead))
					tm = line
				if a and st.font:
					for part in (a[-1] if a[-1] is Array else [a[-1]]):
						if part is float:
							tm = tm * Transform2D(0, Vector2(-part / 1000.0 * st.size * st.h, 0))
						elif part is PackedByteArray:
							tm = _show(part, st, ctm, tm, page)
			"BI":
				# Skip the bytes of an inline image.
				var q := p
				while q + 3 < data.size() and not (data[q] <= 32 and data[q + 1] == 69 and data[q + 2] == 73 and data[q + 3] <= 32):
					q += 1
				p = q + 3
			"Do":
				if forms is Dictionary and a and forms.get(a[0]) is Vector2i and depth < 5:
					var o: Dictionary = _objects.get(forms[a[0]].x, {})
					if o and o.v is Dictionary and o.v.get("/Subtype", "") == "/Form":
						var fm = _get(o.v.get("/Matrix"))
						_run(_data(o), _get(o.v.get("/Resources", res)), ctm * _matrix(fm) if fm is Array and fm.size() == 6 else ctm, page, depth + 1)
					elif o and o.v is Dictionary and o.v.get("/Subtype", "") == "/Image":
						var img := _image(o)
						if img:
							_pictures.append({"page": page, "y": (ctm * Vector2(0, 1)).y, "image": img})
		a.clear()


func _level(from: Vector2, to: Vector2) -> void:
	if absf(from.y - to.y) < 0.05 and absf(from.x - to.x) > 20.0 and not snappedf(from.y, 0.1) in _levels:
		_levels.append(snappedf(from.y, 0.1))


## Pictures big enough to hold a line of music. Browsers store them as plain
## RGB or gray; JPEG works too.
func _image(o: Dictionary) -> Image:
	var w := int(_num(o.v.get("/Width")))
	var h := int(_num(o.v.get("/Height")))
	if w < 200 or h < 40 or w * h > 40000000:
		return null
	var filter = _get(o.v.get("/Filter"))
	if filter is Array and filter.size() == 1:
		filter = filter[0]
	var img := Image.new()
	if filter == "/DCTDecode":
		if img.load_jpg_from_buffer(o.raw) != OK:
			return null
	else:
		var data := _data(o)
		if _num(o.v.get("/BitsPerComponent")) != 8:
			return null
		if data.size() >= w * h * 3:
			img = Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data.slice(0, w * h * 3))
		elif data.size() >= w * h:
			img = Image.create_from_data(w, h, false, Image.FORMAT_L8, data.slice(0, w * h))
		else:
			return null
	# Black ink on a transparent page keeps its shape in the mask.
	var mask = o.v.get("/SMask")
	if mask is Vector2i and _objects.has(mask.x):
		var alpha := _data(_objects[mask.x])
		if alpha.size() == w * h:
			img.convert(Image.FORMAT_L8)
			var ink := img.get_data()
			for i in ink.size():
				ink[i] = 255 - (255 - ink[i]) * alpha[i] / 255
			img = Image.create_from_data(w, h, false, Image.FORMAT_L8, ink)
	return img


func _num(v: Variant) -> float:
	v = _get(v)
	return v if v is float else 0.0


func _matrix(n: Array) -> Transform2D:
	return Transform2D(Vector2(n[0], n[1]), Vector2(n[2], n[3]), Vector2(n[4], n[5]))


func _show(bytes: PackedByteArray, st: Dictionary, ctm: Transform2D, tm: Transform2D, page: int) -> Transform2D:
	var f: Dictionary = st.font
	var step := 2 if f.wide else 1
	for i in range(0, bytes.size() - step + 1, step):
		var code := bytes[i] << 8 | bytes[i + 1] if f.wide else bytes[i]
		var t: String = f.map.get(code, "" if f.wide else char(code))
		var w: float = f.w.get(code, f.dw) * st.size + st.c + (st.w if code == 32 and not f.wide else 0.0)
		var from := ctm * tm.origin
		tm = tm * Transform2D(0, Vector2(w * st.h, 0))
		var to := ctm * tm.origin
		var em: float = absf((ctm * tm).basis_xform(Vector2(0, st.size)).length())
		_runs.append([page, from.y, from.x, to.x, t, em])
	return tm


## Puts the letters back into lines, from top to bottom and left to right.
func _lines() -> String:
	_runs.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] > b[1]))
	var out := PackedStringArray()
	var row := []
	for r in _runs + [[-1, 0.0, 0.0, 0.0, "", 1.0]]:
		if row and (r[0] != row[0][0] or absf(r[1] - row[0][1]) > maxf(row[0][5], 1.0) * 0.3):
			row.sort_custom(func(a, b): return a[2] < b[2])
			var s := ""
			var x: float = row[0][2]
			for g in row:
				if g[2] - x > g[5] * 0.18 and not s.ends_with(" "):
					s += " "
				s += g[4]
				x = g[3]
			out.append(s)
			row = []
		row.append(r)
	return "\n".join(out)
