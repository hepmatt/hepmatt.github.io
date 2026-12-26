class_name SheetReader
extends RefCounted
## Reads printed piano music from pictures of its systems (one or more lines
## of music per picture) by looking for each symbol in turn. It is made for
## clean computer engraving, such as Ultimate Guitar's piano PDFs, not scans.
##
## Every picture is first scaled so a staff space is 12 pixels. A "step" is
## half a space, counted down from the top staff line.

const SPACE := 12.0
const STEP := 6.0
const FLAG_BEATS := [1.0, 0.5, 0.25, 0.125]
const SHARP_ROWS := [0, 3, -1, 2, 5, 1, 4]  # F C G D A E B on a treble staff
const FLAT_ROWS := [4, 1, 5, 2, 6, 3, 7]  # B E A D G C F
const CLEFS := {"gclef": {"row": 6, "top": 38, "shift": 0}, "fclef": {"row": 2, "top": 26, "shift": 2}, "cclef": {"row": 4, "top": 32, "shift": 1}}

static var stop := false  # when the game closes
static var _symbols := {}

var _p: PackedByteArray  # darkness, 0 to 255
var _w := 0
var _h := 0
var _from := 0  # the rows that belong to the system being read
var _to := 0


## Returns a score like MusicXml does, with "check" listing the bars whose
## notes do not add up, or a sentence saying what went wrong. Fast takes all
## processors, and otherwise it leaves most of them to the game.
static func read(images: Array, fast := true) -> Variant:
	_load_symbols()
	var results := []
	results.resize(images.size())
	var job := func(i: int) -> void: results[i] = [] if stop else SheetReader.new()._read_image(images[i])
	var task := WorkerThreadPool.add_group_task(job, images.size(), -1, fast)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var systems := []
	for r in results:
		systems.append_array(r)
	if systems.is_empty():
		return "No staff lines were found in this file. It has to be clean, printed notation, not a photo or guitar tab."
	var score := _assemble(systems)
	return "The staff lines were found, but no notes on them." if score.has("error") else score


static func _load_symbols() -> void:
	if _symbols:
		return
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://omr/symbols.json"))
	for n in raw:
		var list := []
		for s in raw[n]:
			list.append(_prepare(int(s.w), int(s.h), int(s.x), int(s.y), Marshalls.base64_to_raw(s.d)))
		_symbols[n] = list


## Adds a blank margin, then stores the numbers a correlation needs, plus a
## few telling pixels that rule out most places without any arithmetic.
static func _prepare(w: int, h: int, x: int, y: int, d: PackedByteArray) -> Dictionary:
	var pw := w + 2
	var ph := h + 2
	var full := PackedByteArray()
	full.resize(pw * ph)
	for r in h:
		for c in w:
			full[(r + 1) * pw + c + 1] = d[r * w + c]
	var cells := []
	for r in range(1, ph - 1):
		for c in range(1, pw - 1):
			var lo := 255
			var hi := 0
			for q in [0, -1, 1, -pw, pw]:
				lo = mini(lo, full[r * pw + c + q])
				hi = maxi(hi, full[r * pw + c + q])
			cells.append([lo, hi, r, c])
	var dark := cells.filter(func(e): return e[0] > 200)
	if dark.size() < 6:
		dark = cells.duplicate()
		dark.sort_custom(func(a, b): return a[0] > b[0])
		dark = dark.slice(0, 8)
	return {"w": pw, "h": ph, "x": x - 1, "y": y - 1, "d": full, "dark": _spread(dark, 5), "light": _spread(cells.filter(func(e): return e[1] < 30), 4)}


static func _spread(cells: Array, count: int) -> Array:
	var out := []
	if cells.is_empty():
		return out
	out.append(Vector2i(cells[0][3], cells[0][2]))
	while out.size() < mini(count, cells.size()):
		var best := Vector2i.ZERO
		var far := -1
		for e in cells:
			var v := Vector2i(e[3], e[2])
			var near := 1 << 30
			for o in out:
				near = mini(near, v.distance_squared_to(o))
			if near > far:
				far = near
				best = v
		out.append(best)
	return out


# --- One picture ------------------------------------------------------------

func _read_image(img: Image) -> Array:
	img = img.duplicate()
	img.convert(Image.FORMAT_L8)
	_w = img.get_width()
	_h = img.get_height()
	_p = img.get_data()
	for i in _p.size():
		_p[i] = 255 - _p[i]
	var staves := _find_staves()
	if staves.is_empty():
		return []
	_erase_lines(staves)
	var space: float = staves[0].space
	var scale := SPACE / space
	var clean := Image.create_from_data(_w, _h, false, Image.FORMAT_L8, _p)
	clean.resize(roundi(_w * scale), roundi(_h * scale), Image.INTERPOLATE_CUBIC)
	_w = clean.get_width()
	_h = clean.get_height()
	_p = clean.get_data()
	for s in staves:
		# Resizing keeps pixel edges aligned, not pixel centers.
		s.top = (s.top + 0.5) * scale - 0.5
		s.x0 = int(s.x0 * scale)
		s.x1 = int(s.x1 * scale)

	# Two staves joined by a barline are one piano system.
	var out := []
	var i := 0
	while i < staves.size():
		var group := [staves[i]]
		while i + 1 < staves.size() and _barlines(staves[i], staves[i + 1]).size() >= 1:
			i += 1
			group.append(staves[i])
		i += 1
		_from = 0 if out.is_empty() else _to
		_to = _h if i >= staves.size() else roundi((staves[i - 1].top + 48 + staves[i].top) / 2.0)
		out.append(_read_system(group.slice(-2)))
	return out


func _find_staves() -> Array:
	var rows := []
	# On a whole page the last system can be a short one.
	var least := _w * (0.35 if _h < _w else 0.12)
	for y in _h:
		var run := 0
		var best := 0
		var best_end := 0
		var total := 0
		var row := y * _w
		for x in range(0, _w, 3):
			var v := _p[row + x]
			if v > 24:
				run += 1
				total += mini(v, 160)
				if run > best:
					best = run
					best_end = x
			else:
				run = 0
		if best * 3 > least:
			rows.append({"y": y, "v": float(total), "x0": best_end - best * 3 + 3, "x1": best_end + 2})
	var lines := []
	for r in rows:
		if lines and r.y - lines[-1].last <= 1:
			var l: Dictionary = lines[-1]
			l.last = r.y
			l.sum += r.y * r.v
			l.v += r.v
			l.x0 = mini(l.x0, r.x0)
			l.x1 = maxi(l.x1, r.x1)
		else:
			lines.append({"first": r.y, "last": r.y, "sum": r.y * r.v, "v": r.v, "x0": r.x0, "x1": r.x1})
	for l in lines:
		l["y"] = l.sum / l.v
	var out := []
	var i := 0
	while i + 3 < lines.size():
		var gap: float = (lines[i + 3].y - lines[i].y) / 3.0
		var n := 1
		while i + n < lines.size() and absf(lines[i + n].y - lines[i + n - 1].y - gap) < maxf(gap * 0.12, 0.7):
			n += 1
		# A picture may cut off the lowest line of a staff.
		if n == 4 and i + n == lines.size() and lines[i + 3].y + gap > _h - 3:
			lines.append({"first": _h - 1, "last": _h - 1, "y": lines[i + 3].y + gap, "x0": lines[i].x0, "x1": lines[i].x1})
			n = 5
		if n == 5 and gap >= 4.5:
			out.append({"top": lines[i].y, "space": gap, "lines": lines.slice(i, i + 5), "x0": lines[i].x0, "x1": lines[i].x1})
			i += 5
		elif n >= 6:
			i += n  # Six lines are guitar tab.
		else:
			i += 1
	return out


## Removes staff lines except where a symbol crosses them.
func _erase_lines(staves: Array) -> void:
	for s in staves:
		for l in s.lines:
			var a: int = maxi(l.first - 1, 0) * _w
			var b: int = mini(l.last + 1, _h - 1) * _w
			var usual := []
			for y in range(l.first, l.last + 1):
				var some := []
				for x in range(0, _w, 7):
					some.append(_p[y * _w + x])
				some.sort()
				usual.append(some[some.size() / 2])
			for x in _w:
				var over := _p[a + x] >= 60
				var under := _p[b + x] >= 60
				if over and under:
					continue
				for y in range(l.first, l.last + 1):
					var at: int = y * _w + x
					_p[at] = maxi(0, _p[at] - int(usual[y - l.first] * 0.6)) if over or under else 0


# --- Looking for symbols ----------------------------------------------------

## How well a symbol fits with its origin at (x, y), from 0 to 1. Rows that
## fall outside the picture are left out when clip is allowed. A few sample
## points rule out most places at once, and pardon says how many may be off.
func _fit(s: Dictionary, x: int, y: int, clip := false, pardon := 0) -> float:
	var left: int = x + s.x
	var top: int = y + s.y
	var w: int = s.w
	var h: int = s.h
	if left < 0 or left + w > _w:
		return 0.0
	var r0 := maxi(0, -top)
	var r1 := mini(h, _h - top)
	if (r0 > 0 or r1 < h) and (not clip or r1 - r0 < h * 0.4):
		return 0.0
	for q in s.dark:
		if q.y >= r0 and q.y < r1 and _p[(top + q.y) * _w + left + q.x] < 90:
			pardon -= 1
			if pardon < 0:
				return 0.0
	for q in s.light:
		if q.y >= r0 and q.y < r1 and _p[(top + q.y) * _w + left + q.x] > 190:
			pardon -= 1
			if pardon < 0:
				return 0.0
	var d: PackedByteArray = s.d
	var n := (r1 - r0) * w
	var sa := 0
	var sb := 0
	var saa := 0
	var sbb := 0
	var sab := 0
	for r in range(r0, r1):
		var i := (top + r) * _w + left
		var j := r * w
		for c in w:
			var a := _p[i + c]
			var b := d[j + c]
			sa += a
			sb += b
			saa += a * a
			sbb += b * b
			sab += a * b
	var va := float(saa) - float(sa) * sa / n
	var vb := float(sbb) - float(sb) * sb / n
	if va <= 1.0 or vb <= 1.0:
		return 0.0
	return (float(sab) - float(sa) * sb / n) / sqrt(va * vb)


## Best fit of a named symbol with its origin inside a box: {score, x, y, w}.
func _best(symbol: String, x0: int, x1: int, y0: int, y1: int, clip := true) -> Dictionary:
	var out := {"score": 0.0, "x": 0, "y": 0, "w": 0, "name": symbol}
	for s in _symbols[symbol]:
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var f := _fit(s, x, y, clip)
				if f > out.score:
					out = {"score": f, "x": x, "y": y, "w": s.w - 2, "name": symbol}
	return out


## Every place in a box where a symbol fits, best first, without overlaps.
func _all(symbol: String, x0: int, x1: int, y0: int, y1: int, least: float, clip := false) -> Array:
	var hits := []
	for s in _symbols[symbol]:
		# One dark pixel, checked here, settles most places at once.
		var q: Vector2i = s.dark[0]
		var from := maxi(x0, -s.x)
		var to := mini(x1, _w - s.w - s.x)
		for y in range(y0, y1 + 1):
			var line: int = y + s.y + q.y
			var seen := line >= 0 and line < _h
			var row: int = line * _w + s.x + q.x
			for x in range(from, to + 1):
				if seen and _p[row + x] < 90:
					continue
				var f := _fit(s, x, y, clip)
				if f >= least:
					hits.append({"score": f, "x": x, "y": y, "w": s.w - 2, "name": symbol})
	hits.sort_custom(func(a, b): return a.score > b.score)
	var out := []
	for h in hits:
		if not out.any(func(o): return absi(o.x - h.x) < 7 and absi(o.y - h.y) < 5):
			out.append(h)
	return out


func _dark(x: int, y: int) -> int:
	return _p[y * _w + x] if x >= 0 and x < _w and y >= 0 and y < _h else 0


## A small round dot on its own, as used for dotted notes and repeats. The dot
## of a long rest may come right beside the block that the rest is.
func _is_dot(x: int, y: int, sure := true, beside := false) -> bool:
	# Solid to the core, unlike the leftovers of a flag or tie.
	var core := _dark(x - 1, y) + _dark(x + 1, y) + _dark(x, y - 1) + _dark(x, y + 1)
	if _dark(x, y) < 200 or core < (760 if sure else 480):
		return false
	var wide := 1
	var tall := 1
	for way in [-1, 1]:
		var d: int = way
		while _dark(x + d, y) > 110 and wide < 9:
			wide += 1
			d += way
		d = way
		while _dark(x, y + d) > 110 and tall < 9:
			tall += 1
			d += way
	if wide < (3 if sure else 2) or wide > 7 or tall < (3 if sure else 2) or tall > 7:
		return false
	for q in [Vector2i(0, -5), Vector2i(0, 5), Vector2i(-5, 0), Vector2i(5, 0), Vector2i(-3, -4), Vector2i(3, 4), Vector2i(3, -4), Vector2i(-3, 4),
			Vector2i(5, 2), Vector2i(5, -2), Vector2i(-5, 2), Vector2i(-5, -2)]:
		if _dark(x + q.x, y + q.y) > 100 and not (beside and q.x == -5):
			return false
	return true


func _find_dot(x0: int, x1: int, y: int, sure := true, beside := false) -> int:
	for x in range(x0, x1 + 1):
		for dy in [0, -1, 1, -2, 2]:
			if _is_dot(x, y + dy, sure, beside):
				return x
	return -1


## Columns that are dark all the way from the first staff to the last.
func _barlines(a: Dictionary, b: Dictionary) -> Array:
	var y0 := roundi(a.top)
	var y1 := roundi(b.top + 4 * SPACE)
	var out := []
	# A line within one staff has to be flawless, or a stack of time
	# signature digits would pass for one.
	var most := 5 if a != b else 1
	var share := 0.12 if a != b else 0.03
	for x in range(maxi(0, a.x0 - 4), mini(_w, a.x1 + 5)):
		var bad := 0
		var gap := 0
		for y in range(y0 + 1, mini(y1, _h)):
			if maxi(_dark(x, y), _dark(x + 1, y)) < 70:
				bad += 1
				gap += 1
				if gap > most or bad > (y1 - y0) * share:
					break
			else:
				gap = 0
		if gap > most or bad > (y1 - y0) * share:
			continue
		if a == b and maxi(_dark(x, y0 - 6), _dark(x, y1 + 6)) > 90:
			continue  # A stem runs past the staff, a barline does not.
		if a == b:
			# A barline is equally wide all the way down, digits are not.
			var widths := []
			for y in range(y0 + 2, mini(y1 - 1, _h)):
				var n := 0
				for d in range(-9, 10):
					n += 1 if _dark(x + d, y) > 90 else 0
				widths.append(n)
			widths.sort()
			if widths[widths.size() * 9 / 10] - widths[widths.size() / 10] > 4 and not _only_ties(x, y0, y1):
				continue
		if out and x - out[-1].x1 <= 9:
			out[-1].x1 = x
		else:
			out.append({"x0": x, "x1": x})
	return out


## Whether what lies beside a line is thin: ties cross a barline, while note
## heads, beams and digits are thicker than that.
func _only_ties(x: int, y0: int, y1: int) -> bool:
	for d in range(3, 10):
		for side in [-1, 1]:
			var run := 0
			for y in range(y0, mini(y1 + 1, _h)):
				run = run + 1 if _dark(x + d * side, y) > 90 else 0
				if run > 5:
					return false
	return true


# --- One system -------------------------------------------------------------

func _read_system(staves: Array) -> Dictionary:
	var lines := _barlines(staves[0], staves[-1])
	var heads := []
	for i in staves.size():
		var lo := _from if i == 0 else roundi((staves[i - 1].top + 4 * SPACE + staves[i].top) / 2.0)
		var hi := _to if i == staves.size() - 1 else roundi((staves[i].top + 4 * SPACE + staves[i + 1].top) / 2.0)
		heads.append(_find_heads(staves[i], lo, hi))
	if staves.size() == 2:
		# Some engravers stop barlines at each staff instead of joining them.
		var lower := _barlines(staves[1], staves[1])
		for l in _barlines(staves[0], staves[0]):
			if lower.any(func(o): return absi(o.x0 - l.x0) <= 2) and not lines.any(func(o): return absi(o.x0 - l.x0) <= 9 or absi(o.x1 - l.x1) <= 9):
				lines.append(l)
		lines.sort_custom(func(p, q): return p.x0 < q.x0)
	if staves.size() == 1:
		lines = lines.filter(func(l): return not heads[0].any(func(h): return absi(h.x - l.x0) < 12))
	var edges := lines.duplicate()
	if edges.is_empty() or edges[0].x0 > staves[0].x0 + 60:
		edges.push_front({"x0": staves[0].x0, "x1": staves[0].x0})
	if edges[-1].x1 < staves[0].x1 - 24:
		edges.append({"x0": staves[0].x1, "x1": staves[0].x1})

	var bars := []
	for i in edges.size() - 1:
		if edges[i + 1].x0 - edges[i].x1 > 24:
			bars.append({"x0": edges[i].x1 + 1, "x1": edges[i + 1].x0 - 1, "staves": [], "road": {}, "tempo": 0.0, "swing": -1, "rest": 1})
			var open := _repeat_dots(staves[0], edges[i].x1, 1)
			if open >= 0:
				bars[-1].road["fwd"] = true
				_erase_repeat(staves, open)
			var close := _repeat_dots(staves[0], edges[i + 1].x0, -1)
			if close >= 0:
				bars[-1].road["back"] = 2
				_erase_repeat(staves, close)
	for s in staves.size():
		var staff: Dictionary = staves[s]
		var octaves := _octave_marks(staff, staves[s - 1] if s > 0 else {}, staves[s + 1] if s + 1 < staves.size() else {})
		for b in bars.size():
			var bar: Dictionary = bars[b]
			var side := _read_header(staff, bar, b == 0, heads[s])
			var mine: Array = heads[s].filter(func(h): return h.x > side.x and h.x < bar.x1)
			var rests := _rests(staff, side.x, bar.x1, mine)
			side["events"] = _chords(staff, mine, bar, rests) + rests
			side.events.sort_custom(func(p, q): return p.x < q.x)
			side["threes"] = _all("three", side.x, bar.x1 - 18, maxi(18, roundi(staff.top) - 60), mini(_h - 2, roundi(staff.top) + 120), 0.78) if side.events.size() > 1 else []
			for e in side.events:
				for h in e.get("heads", []):
					h["shift"] = 0
					for o in octaves:
						if h.x >= o.x0 - 8 and h.x <= o.x1 + 8:
							h.shift = o.shift
			_ties(side.events, bar)
			bar.staves.append(side)
	for bar in bars:
		# Only a bar without notes: a beam looks like a long rest as well.
		if staves[0].top > 0 and not bar.staves.any(func(side): return side.events.any(func(e): return e.has("heads"))):
			bar.rest = _long_rest(staves[0], bar)
	_tempo_marks(staves[0], bars)
	_endings(staves[0], bars)
	return {"bars": bars}


func _repeat_dots(staff: Dictionary, x: int, side: int) -> int:
	for d in range(3, 20):
		if _find_dot(x + d * side, x + d * side, roundi(staff.top + 3 * STEP), false) >= 0 and _find_dot(x + d * side, x + d * side, roundi(staff.top + 5 * STEP), false) >= 0:
			return x + d * side
	return -1


## Takes the dots of a repeat sign away once they are read, so that they don't
## lengthen the last note or rest before them.
func _erase_repeat(staves: Array, x: int) -> void:
	for s in staves:
		for step in [3, 5]:
			for y in range(roundi(s.top + step * STEP) - 5, roundi(s.top + step * STEP) + 6):
				for i in range(maxi(x - 5, 0), mini(x + 6, _w)):
					if y >= 0 and y < _h:
						_p[y * _w + i] = 0


# --- Clef, key and time -----------------------------------------------------

## Reads what stands at the start of a bar. Missing pieces are left out, and
## carry on from the bar before.
func _read_header(staff: Dictionary, bar: Dictionary, first: bool, heads: Array) -> Dictionary:
	var x: int = bar.x0
	var top: float = staff.top
	var out := {"x": x}
	var clef := {}
	for c in CLEFS:
		var y := roundi(top + CLEFS[c].row * STEP)
		var f := _best(c, x, x + (34 if first else 18), y - 1, y + 1)
		if f.score > 0.58 and f.score > clef.get("score", 0.0):
			clef = f
	if clef:
		out["clef"] = clef.name
		x = clef.x + clef.w + 1
		staff["clef"] = clef.name
	elif first:
		x += 40
	var shift: int = CLEFS[staff.get("clef", "gclef")].shift

	var from := x
	var naturals := 0
	for rows in [SHARP_ROWS, FLAT_ROWS]:
		while naturals < 7 and not first:
			var f := _key_mark("natural", x, top + (rows[naturals] + shift) * STEP, x == from, heads)
			if not f:
				break
			naturals += 1
			x = f.x + f.w
		if naturals:
			break
	var fifths := 0
	for kind in [["sharp", SHARP_ROWS, 1], ["flat", FLAT_ROWS, -1]]:
		var n := 0
		while n < 7:
			var f := _key_mark(kind[0], x, top + (kind[1][n] + shift) * STEP, x == from, heads)
			if not f:
				break
			n += 1
			x = f.x + f.w
		if n:
			fifths = n * kind[2]
			break
	if first and clef or fifths != 0 or naturals:
		out["fifths"] = fifths

	var time := _read_time(x, top)
	if time:
		out["time"] = time.time
		x = time.x
	out.x = x
	return out


func _key_mark(symbol: String, x: int, y: float, opening: bool, heads: Array) -> Dictionary:
	var f := _best(symbol, x, x + (24 if opening else 9), roundi(y) - 1, roundi(y) + 1)
	if f.score < 0.66:
		return {}
	# Right before a note on the same row, it belongs to that note.
	if heads.any(func(h): return absf(h.y - y) < 4 and h.x > f.x and h.x < f.x + f.w + 22):
		return {}
	return f


func _read_time(x: int, top: float) -> Dictionary:
	for c in ["common", "cut"]:
		var f := _best(c, x, x + 26, roundi(top + 24) - 1, roundi(top + 24) + 1)
		if f.score > 0.75:
			return {"time": [4, 4] if c == "common" else [2, 2], "x": f.x + f.w}
	var upper := _digits("t", x, x + 40, roundi(top + 12), 0.68)
	var lower := _digits("t", x, x + 40, roundi(top + 36), 0.68)
	if upper.n > 0 and lower.n in [1, 2, 4, 8, 16, 32] and absi(upper.mid - lower.mid) < 8:
		return {"time": [upper.n, lower.n], "x": maxi(upper.x, lower.x)}
	return {}


## Reads a number whose first digit starts between x0 and x1.
func _digits(style: String, x0: int, x1: int, y: int, least: float) -> Dictionary:
	var n := 0
	var from := -1
	var x := x0
	var reach := x1
	for k in 3:
		var best := {"score": least}
		for d in 10:
			var f := _best(style + str(d), x, reach, y - 1, y + 1)
			if f.score > best.score:
				best = f
				best["d"] = d
		if not best.has("d"):
			break
		n = n * 10 + best.d
		if from < 0:
			from = best.x
		x = best.x + best.w - 1
		reach = x + 6
	return {"n": n, "x": x, "mid": (from + x) / 2, "from": from}


# --- Notes ------------------------------------------------------------------

func _find_heads(staff: Dictionary, lo: int, hi: int) -> Array:
	var found := []
	for step in range(-16, 25):
		var y := roundi(staff.top + step * STEP)
		if y < maxi(lo, 1) or y > mini(hi, _h + 1):
			continue
		var row := mini(y, _h - 1) * _w
		var ledger := posmod(step, 2) == 0 and (step < 0 or step > 8)
		for kind in [["black", 0.68], ["half", 0.62], ["whole", 0.66]]:
			for s in _symbols[kind[0]]:
				var mid: int = s.x + s.w / 2
				var solid: bool = kind[0] == "black"
				var rim: int = 4 if solid else maxi(6, s.w / 2 - 3)
				# Half notes differ most from font to font: thin or thick, with
				# a wide or narrow hole, and a ledger line may cross the hole.
				var half: bool = kind[0] == "half"
				for x in range(maxi(staff.x0, 2), mini(staff.x1, _w) - mid - 8):
					var c := _p[row + x + mid]
					if (c < 170) if solid else (c > 150 and not (half and ledger)):
						continue
					if _p[row + x + mid - rim] < 90 or _p[row + x + mid + rim] < 90:
						continue
					var f := maxf(_fit(s, x, y, true), maxf(_fit(s, x, y - 1, true), _fit(s, x, y + 1, true)))
					if half:
						var g := maxf(_fit(s, x, y, true, 2), maxf(_fit(s, x, y - 1, true, 2), _fit(s, x, y + 1, true, 2)))
						if g > 0.7:
							f = maxf(f, g)
					if f > (0.7 if half and c > 150 else kind[1]):
						found.append({"score": f, "x": x + mid, "y": y, "step": step, "kind": kind[0], "w": s.w - 2})
	found.sort_custom(func(a, b): return a.score > b.score)
	var out := []
	for h in found:
		if out.any(func(o): return absi(o.x - h.x) < 10 and absi(o.y - h.y) < 9):
			continue
		if not _has_ledger(staff, h):
			continue
		h["stems"] = _stems_at(h)
		if h.kind != "whole" and h.stems.is_empty():
			continue
		out.append(h)
	return out


func _has_ledger(staff: Dictionary, h: Dictionary) -> bool:
	if h.step > -2 and h.step < 10:
		return true
	var near: int = h.step + posmod(h.step, 2) if h.step < 0 else h.step - posmod(h.step, 2)
	var y := roundi(staff.top + near * STEP)
	var r: int = h.w / 2 + 1
	for dy in [0, -1, 1]:
		for way in [-1, 1]:
			if _dark(h.x + r * way, y + dy) > 40 and _dark(h.x + (r + 1) * way, y + dy) > 20:
				return true
	return false


## Stems touching a head: {x, top, bottom, right}.
func _stems_at(h: Dictionary) -> Array:
	var out := []
	for side in [1, -1]:
		var best := {}
		for d in range(4, 10):
			var x: int = h.x + d * side
			var top := _reach(x, h.y - 1, -1)
			var bottom := _reach(x, h.y + 1, 1)
			if bottom - top >= 24 and bottom - top > best.get("bottom", 0) - best.get("top", 0) + 2:
				best = {"x": x, "top": top, "bottom": bottom, "right": side == 1}
		if best and maxi(h.y - best.top, best.bottom - h.y) >= 18:
			out.append(best)
	return out


func _reach(x: int, y: int, way: int) -> int:
	var last := y
	var gap := 0
	while y >= 0 and y < _h and gap <= 3:
		if maxi(_dark(x, y), _dark(x + 1, y)) > 80:
			last = y
			gap = 0
		else:
			gap += 1
		y += way
	return last


func _chords(staff: Dictionary, heads: Array, bar: Dictionary, rests: Array) -> Array:
	var out := []
	heads.sort_custom(func(a, b): return a.x < b.x)
	for h in heads:
		if h.kind == "whole":
			var mate = out.filter(func(e): return e.whole and absi(e.x - h.x) < 22)
			if mate:
				mate[0].heads.append(h)
			else:
				out.append({"x": h.x, "heads": [h], "whole": true, "beats": 4.0, "up": true})
			continue
		var stem: Dictionary = h.stems[0]
		for s in h.stems:
			if s.bottom - s.top > stem.bottom - stem.top + 2:
				stem = s
		var mate := {}
		for e in out:
			if not e.whole:
				for s in h.stems:
					if absi(e.stem.x - s.x) <= 2 and s.top < e.stem.bottom and e.stem.top < s.bottom:
						mate = e
		if mate:
			mate.heads.append(h)
			mate.stem.top = mini(mate.stem.top, stem.top)
			mate.stem.bottom = maxi(mate.stem.bottom, stem.bottom)
		else:
			out.append({"x": h.x, "heads": [h], "whole": false, "stem": stem.duplicate(), "beats": 1.0, "up": true})
	for e in out:
		e.heads.sort_custom(func(a, b): return a.y < b.y)
		if not e.whole:
			var ups: int = e.heads[0].y - e.stem.top
			var downs: int = e.stem.bottom - e.heads[-1].y
			e.up = ups > downs
			if e.heads[0].kind == "half":
				e.beats = 2.0
			else:
				e.beats = FLAG_BEATS[_count_flags(e.stem, e.up, maxi(ups, downs))]
		var plain: float = e.beats
		e.beats = plain * _dotted(e, rests, true)
		e["or_beats"] = plain * _dotted(e, rests, false)
		for h in e.heads:
			h["mark"] = _accidental(h, heads, bar.x0)
	return out


## 0 for a plain stem, 1 for an eighth note, 2 for a sixteenth, 3 for a 32nd.
func _count_flags(stem: Dictionary, up: bool, room: int) -> int:
	var tip: int = stem.top if up else stem.bottom
	var way := 1 if up else -1
	var beams := 0
	for dx in [-8, 8]:
		var n := 0
		var y := tip - 3 * way
		var last := tip
		while absi(y - tip) < 36:
			var thick := 0
			while _dark(stem.x + dx, y) > 120 and thick < 12:
				thick += 1
				y += way
			if thick >= 4:
				if absi(y - way * thick - last) > 7:
					break
				n += 1 if thick < 11 else 2
				last = y
			y += way
		beams = maxi(beams, n)
	if beams:
		return mini(beams, 3)
	# Each flag leaves the stem as a stroke of its own.
	var count := 0
	for dx in [4, 5]:
		var n := 0
		var last := tip
		var y := tip
		while absi(y - tip) < mini(34, room - 8):
			var thick := 0
			while _dark(stem.x + dx, y) > 110 and thick < 16:
				thick += 1
				y += way
			if thick >= 3 and thick < 14 and absi(y - way * thick - last) <= (15 if n == 0 else 9):
				n += 1
				last = y
			y += way
		count = maxi(count, n)
	return mini(count, 3)


func _dotted(e: Dictionary, rests: Array, sure: bool) -> float:
	for h in e.heads:
		# The ball of an eighth rest looks like a dot, so stop short of any rest.
		var limit: int = h.x + 34
		for q in rests:
			if q.x > h.x:
				limit = mini(limit, q.x - 10)
		var y: int = h.y if posmod(h.step, 2) else h.y - 6
		var x := _find_dot(h.x + 10, limit, y, sure)
		if x < 0 and posmod(h.step, 2) == 0:
			x = _find_dot(h.x + 10, limit, h.y + 6, sure)
		if x >= 0:
			return 1.75 if _find_dot(x + 5, x + 11, y, sure) >= 0 else 1.5
	return 1.0


func _accidental(h: Dictionary, heads: Array, left: int) -> String:
	var from := maxi(h.x - 72, left)
	for o in heads:
		if o.x < h.x - 12 and absi(o.y - h.y) < 4:
			from = maxi(from, o.x + 8)
	var best := {"score": 0.6}
	for n in ["sharp", "flat", "natural", "dsharp", "dflat"]:
		var f := _best(n, from, h.x - 15, h.y - 2, h.y + 2)
		if f.score - (h.x - f.x) * 0.001 > best.score:
			best = f
			best.score -= (h.x - f.x) * 0.001
	return best.get("name", "")


func _rests(staff: Dictionary, x0: int, x1: int, heads: Array) -> Array:
	var mid := roundi(staff.top + 24)
	var found := []
	# The lower part of a sixteenth rest looks just like an eighth rest, so the
	# taller one goes first when both fit.
	for k in [["r4", 1.0, 0.0], ["r8", 0.5, 0.0], ["r16", 0.25, 0.1], ["r32", 0.125, 0.2]]:
		for dy in [0, -12, 12, -24, 24, -36, 36]:
			for f in _all(k[0], x0, x1 - 8, mid + dy - 1, mid + dy + 1, 0.68):
				found.append({"x": f.x + f.w / 2, "y": f.y, "beats": k[1], "score": f.score + k[2], "rest": true})
	# Whole rests hang from the second line, half rests sit on the third.
	for k in [[15, 4.0], [21, 2.0]]:
		var y := roundi(staff.top + k[0])
		var x := x0
		while x < x1:
			var run := 0
			while x + run < x1 and _dark(x + run, y) > 150 and run < 40:
				run += 1
			if run >= 9 and run <= 22:
				var c := x + run / 2
				if _dark(c, y - 6) < 100 and _dark(c, y + 6) < 100 and _dark(c - 4, y - 2) > 100 and _dark(c + 4, y + 2) > 100 and _dark(c - 4, y + 2) > 100 and _dark(c + 4, y - 2) > 100:
					found.append({"x": c, "y": y, "beats": k[1], "score": 0.9, "rest": true, "whole_rest": k[1] == 4.0})
			x += maxi(run, 1)
	found.sort_custom(func(a, b): return a.score > b.score)
	var out := []
	for r in found:
		if out.any(func(o): return absi(o.x - r.x) < 10 and absi(o.y - r.y) < 30):
			continue
		if heads.any(func(h): return absi(h.x - r.x) < 11 and absi(h.y - r.y) < 14):
			continue
		if _find_dot(r.x + 8, r.x + 22, roundi(staff.top + 18) + (0 if r.has("whole_rest") else r.y - mid), true, r.has("whole_rest")) >= 0:
			r.beats *= 1.5
		out.append(r)
	return out


## A thick bar across the staff with a number above stands for several bars.
func _long_rest(staff: Dictionary, bar: Dictionary) -> int:
	var y := roundi(staff.top + 24)
	var run := 0
	for x in range(bar.x0, bar.x1):
		if _dark(x, y) > 150 and _dark(x, y - 2) > 120 and _dark(x, y + 2) > 120 and _dark(x, y - 9) < 90:
			run += 1
	if run < 36 or run < (bar.x1 - bar.x0) * 0.45:
		return 1
	for dy in range(12, 34):
		var n := _digits("t", bar.x0 + 4, bar.x1 - 24, roundi(staff.top) - dy, 0.72)
		if n.n > 0:
			return n.n
	return 1


# --- Lines over the notes ---------------------------------------------------

## Finds "8 - - -" above (an octave higher) or below (an octave lower).
func _octave_marks(staff: Dictionary, over: Dictionary, under: Dictionary) -> Array:
	var out := []
	var top := roundi(staff.top)
	var above := roundi((over.top + 48 + staff.top) / 2) + 12 if over else _from
	var below := roundi((staff.top + 48 + under.top) / 2) if under else (_to if _to < _h else _h + 10)
	for zone in [[above, top - 2, 1], [top + 48 + 24, below, -1]]:
		for k in [["ott8", 12], ["ott15", 24]]:
			for f in _all(k[0], staff.x0, staff.x1 - 20, zone[0], zone[1], 0.74, true):
				var end := _dashes_end(f.x + f.w, f.y - 24, f.y + 8)
				if end < 0:
					# Cut off at the edge of the picture: trust it to the end.
					if f.y < 26 or f.y > _h - 10:
						end = staff.x1
					else:
						continue
				if not out.any(func(o): return absi(o.x0 - f.x) < 20 and absi(o.y - f.y) < 20):
					out.append({"x0": f.x, "x1": end, "y": f.y, "shift": k[1] * zone[2]})
	return out


func _dashes_end(x: int, y0: int, y1: int) -> int:
	var best := -1
	for y in range(maxi(y0, 0), mini(y1, _h - 1) + 1):
		var last := x
		var gaps := 0
		var at := x
		while at < _w and at - last < 16:
			if _dark(at, y) > 60:
				if at - last > 3:
					gaps += 1
				last = at
			at += 1
		if gaps >= 3 and last > best:
			best = last
	return best


## Marks a chord as tied to the next one when a thin arc joins them.
func _ties(events: Array, bar: Dictionary) -> void:
	var chords := events.filter(func(e): return e.has("heads"))
	for i in chords.size():
		var a: Dictionary = chords[i]
		var ax: int = a.heads.map(func(h): return h.x + h.w / 2).max()
		if i + 1 < chords.size():
			a["tie"] = _arc(a, ax + 3, chords[i + 1].heads.map(func(h): return h.x - h.w / 2).min() - 3)
		else:
			# Across the barline: look on both sides of it.
			a["tie_out"] = _arc(a, ax + 3, bar.x1 - 2)
		if i == 0:
			a["tie_in"] = _arc(a, maxi(bar.x0 + 2, a.heads[0].x - 40), a.heads.map(func(h): return h.x - h.w / 2).min() - 3)


func _arc(a: Dictionary, x0: int, x1: int) -> bool:
	if x1 - x0 < 6:
		return false
	for h in a.heads:
		for way in [-1, 1]:
			var good := 0
			var total := 0
			for x in range(x0, x1 + 1, 2):
				total += 1
				for d in range(1, 20):
					var y: int = h.y + d * way
					if _dark(x, y) > 70:
						var thick := 0
						while _dark(x, y) > 70 and thick < 8:
							thick += 1
							y += way
						good += 1 if thick <= 5 else 0
						break
			if good >= total * 0.74:
				return true
	return false


# --- Text over the staff ----------------------------------------------------

func _tempo_marks(staff: Dictionary, bars: Array) -> void:
	var limit := roundi(staff.top) - 20
	for y in range(maxi(4, _from), limit):
		var x: int = staff.x0
		while x < staff.x1 - 20:
			if not _is_equals(x, y):
				x += 1
				continue
			var bar: Dictionary = bars[0]
			for b in bars:
				if x > b.x0 + 24:
					bar = b
			var n := {"n": 0}
			for base in range(y + 4, y + 14):
				n = _digits("n", x + 9, x + 24, base, 0.7)
				if n.n >= 20:
					break
			if n.n >= 20:
				bar.tempo = float(n.n)
			elif n.n == 0:
				# Two small pairs of notes. The second pair has a beam only when
				# the rhythm is straight.
				bar.swing = 0 if _same_beam(x, y) else 1
			x += 12
	return


func _is_equals(x: int, y: int) -> bool:
	# Two short level strokes, one above the other, with nothing around them.
	for d in range(1, 9):
		if _dark(x + d, y) < 120:
			return false
	if _dark(x - 2, y) > 60 or _dark(x + 15, y) > 60:
		return false
	for gap in range(4, 7):
		var ok := true
		for d in range(1, 9):
			if _dark(x + d, y + gap) < 120 or _dark(x + d, y + gap / 2) > 110 or _dark(x + d, y - 3) > 60 or _dark(x + d, y + gap + 4) > 60:
				ok = false
				break
		if ok:
			return true
	return false


func _same_beam(x: int, y: int) -> bool:
	for d in range(-7, 4):
		if _level_run(x - 28, x - 2, y + d) >= 8:
			return _level_run(x + 13, x + 40, y + d) >= 8
	return true


func _level_run(x0: int, x1: int, y: int) -> int:
	var best := 0
	var run := 0
	for x in range(x0, x1):
		run = run + 1 if _dark(x, y) > 100 else 0
		best = maxi(best, run)
	return best


## Brackets over a repeat, taken as first ending, second ending and so on.
func _endings(staff: Dictionary, bars: Array) -> void:
	for y in range(maxi(4, _from), roundi(staff.top) - 16):
		for b in bars.size():
			var bar: Dictionary = bars[b]
			if bar.has("bracket"):
				continue
			var from: int = bar.x0
			if b == 0:
				# On a new line the bracket begins after the clef.
				var after: int = bar.staves[0].x + 24
				while from < after and maxi(_dark(from, y), _dark(from, y + 1)) <= 60:
					from += 1
				if from == after:
					continue
			var good := 0
			for x in range(from + 6, bar.x1 - 6, 3):
				good += 1 if maxi(_dark(x, y), _dark(x, y + 1)) > 60 else 0
			if good * 3 >= (bar.x1 - from - 12) * 0.96:
				var hook := false
				for x in range(from - 6, from + 7):
					hook = hook or range(2, 14).all(func(d): return maxi(_dark(x, y + d), _dark(x + 1, y + d)) > 60)
				bar["bracket"] = hook


# --- Putting it together ----------------------------------------------------

static func _assemble(systems: Array) -> Dictionary:
	var score := {"title": "", "composer": "", "notes": [], "tempos": [], "bars": [], "chords": [], "keys": [], "check": [], "swing": false}
	var time := [4, 4]
	var bpm := 100.0
	var swing := false
	var state := [{"clef": "gclef", "fifths": 0}, {"clef": "fclef", "fifths": 0}]
	var written := []
	var pickup := 0.0
	for sys in systems:
		for bar in sys.bars:
			if bar.tempo > 0:
				bpm = bar.tempo
			if bar.swing >= 0:
				swing = bar.swing == 1
				score.swing = score.swing or swing
			for side in bar.staves:
				if side.has("time"):
					time = side.time
			var nominal: float = time[0] * 4.0 / time[1]
			var out := {"notes": [], "road": bar.road, "nominal": nominal, "len": nominal, "bpm": bpm, "ok": true, "fifths": 0, "swing": swing,
				"unit": 12.0 / time[1] if time[0] % 3 == 0 and time[1] >= 8 else minf(4.0 / time[1], 1.0), "bracket": bar.get("bracket")}
			var ends := []
			for s in bar.staves.size():
				var side: Dictionary = bar.staves[s]
				state[s].clef = side.get("clef", state[s].clef)
				state[s].fifths = side.get("fifths", state[s].fifths)
				var end := _time_events(side.events, side.threes, nominal)
				if end > 0 and absf(end - nominal) > 0.02:
					end = _try_dots(side.events, side.threes, nominal, end)
				ends.append(end)
				_name_notes(side.events, state[s], s, out.notes)
			out.fifths = state[0].fifths
			var longest: float = ends.max()
			var agreed := longest > 0 and longest < nominal - 0.01 and ends.all(func(e): return e == 0 or absf(e - longest) < 0.01)
			if written.is_empty() and agreed:
				out.len = longest  # A pickup bar.
				pickup = longest
			elif agreed and absf(longest + pickup - nominal) < 0.01 and (bar.road.has("back") or bar == systems[-1].bars[-1]):
				out.len = longest  # The pickup bar fills up the last one.
			else:
				for s in ends.size():
					if ends[s] > 0 and absf(ends[s] - nominal) > 0.02:
						out.ok = false
						_squeeze(bar.staves, s, ends[s], nominal, out.notes)
			written.append(out)
			for k in bar.rest - 1:
				var empty := out.duplicate()
				empty.notes = []
				empty.road = {}
				written.append(empty)
	_number_endings(written)
	_join_ties(written)

	var at := 0.0
	for i in MusicXml._play_order(written.map(func(b): return b.road)):
		var bar: Dictionary = written[i]
		score.bars.append([at, bar.len, bar.nominal, bar.unit, i + 1])
		score.keys.append([at, bar.fifths])
		if score.tempos.is_empty() or score.tempos[-1][1] != bar.bpm:
			score.tempos.append([at, bar.bpm])
		if not bar.ok and i + 1 not in score.check:
			score.check.append(i + 1)
		for n in bar.notes:
			if not n.get("held", false):
				score.notes.append({"b": at + _swung(n.b, bar.swing), "d": _swung(n.b + n.d, bar.swing) - _swung(n.b, bar.swing), "m": n.m, "s": n.s, "h": n.h})
		at += bar.len
	if score.notes.is_empty():
		return {"error": true}
	return score


## Swing: the second eighth of each beat comes two thirds of the way in.
static func _swung(b: float, on: bool) -> float:
	if not on:
		return b
	var beat := floorf(b + 0.001)
	var part := b - beat
	return beat + (part * 4.0 / 3.0 if part <= 0.5 else 2.0 / 3.0 + (part - 0.5) * 2.0 / 3.0)


## Gives every event its start beat. Returns where the bar ends.
static func _time_events(events: Array, threes: Array, nominal: float) -> float:
	if events.is_empty():
		return 0.0
	for e in events:
		e["d"] = nominal if e.get("whole_rest", false) and events.size() == 1 else e.beats
	for t in threes:
		_triplet(events, t.x + t.w / 2)
	var now := 0.0
	var ends := []
	var i := 0
	while i < events.size():
		var column := [events[i]]
		while i + 1 < events.size() and events[i + 1].x - column[0].x < 13:
			i += 1
			column.append(events[i])
		i += 1
		for e in column:
			e["b"] = now
			ends.append(now + e.d)
		ends = ends.filter(func(q): return q > now + 0.001)
		var next := now
		if ends:
			next = ends.min()
		if i < events.size():
			now = next
	return snappedf(ends.max() if ends else now, 0.001)


## When a bar does not add up, faint dots get the benefit of the doubt, first
## one at a time and then together, if that makes it come out right.
static func _try_dots(events: Array, threes: Array, nominal: float, end: float) -> float:
	var unsure := events.filter(func(e): return e.has("or_beats") and e.or_beats != e.beats)
	for pick in unsure.map(func(e): return [e]) + [unsure]:
		for e in pick:
			var was: float = e.beats
			e.beats = e.or_beats
			e.or_beats = was
		if absf(_time_events(events, threes, nominal) - nominal) < 0.02:
			return nominal
		for e in pick:
			var was: float = e.beats
			e.beats = e.or_beats
			e.or_beats = was
	return _time_events(events, threes, nominal)


## Shortens the notes a triplet 3 stands over: the run centered on it whose
## written length is three equal parts.
static func _triplet(events: Array, x: int) -> void:
	var best := []
	var off := 16.0
	for i in events.size():
		var sum := 0.0
		for j in range(i, mini(i + 6, events.size())):
			sum += events[j].beats
			if j == i or not [0.375, 0.75, 1.5, 3.0].any(func(q): return absf(q - sum) < 0.001):
				continue
			var d := absf((events[i].x + events[j].x) / 2.0 - x)
			if d < off:
				off = d
				best = range(i, j + 1)
	for k in best:
		events[k].d = events[k].beats * 2.0 / 3.0


static func _name_notes(events: Array, state: Dictionary, hand: int, out: Array) -> void:
	var marks := {}
	var key := {}
	for i in absi(state.fifths):
		key["FCGDAEB"[i] if state.fifths > 0 else "BEADGCF"[i]] = signi(state.fifths)
	var last := {}
	for e in events:
		if not e.has("heads"):
			last = {}
			continue
		var names := []
		for h in e.heads:
			var place: int = CLEFS[state.clef].top - h.step
			var letter: String = "CDEFGAB"[posmod(place, 7)]
			if h.mark:
				marks[place] = {"sharp": 1, "flat": -1, "natural": 0, "dsharp": 2, "dflat": -2}[h.mark]
			var alter: int = marks.get(place, key.get(letter, 0))
			var midi: int = 12 * (floori(place / 7.0) + 1) + Theory.STEPS[letter] + alter + h.shift
			names.append({"b": e.b, "d": e.d, "m": midi, "s": Theory.name_at(Theory.position(letter, alter)), "h": hand, "place": place, "marked": h.mark != "",
				"tie_out": e.get("tie_out", false), "tie_in": e.get("tie_in", false)})
		if last.get("tie", false):
			_tie(last.names, names)
		out.append_array(names)
		last = {"names": names, "tie": e.get("tie", false)}


## Joins the notes two chords share, if they are the same chord.
static func _tie(a: Array, b: Array) -> bool:
	var same := b.all(func(n): return a.any(func(o): return o.m == n.m or (o.place == n.place and not n.marked)))
	if not same:
		return false
	for n in b:
		for o in a:
			if o.m == n.m or (o.place == n.place and not n.marked):
				n.m = o.m
				n.s = o.s
				var root: Dictionary = o.get("root", o)
				root.d += n.d
				n["held"] = true
				n["root"] = root
	return true


static func _join_ties(written: Array) -> void:
	for i in range(1, written.size()):
		for hand in 2:
			var a: Array = written[i - 1].notes.filter(func(n): return n.h == hand)
			var b: Array = written[i].notes.filter(func(n): return n.h == hand and n.b == 0.0)
			if a.is_empty() or b.is_empty():
				continue
			a = a.filter(func(n): return n.b == a[-1].b)
			if a[0].tie_out and b[0].tie_in:
				_tie(a, b)


## When a staff does not add up, places its notes by where they are printed,
## using the other staff as a ruler if that one is fine.
static func _squeeze(staves: Array, s: int, end: float, nominal: float, notes: Array) -> void:
	var ruler := []
	for o in staves.size():
		if o != s and staves[o].events.size() > 1:
			var total: float = staves[o].events.map(func(e): return e.b + e.d).max()
			if absf(total - nominal) < 0.02:
				ruler = staves[o].events
	var moved := {}
	var by := 0.0  # how far the ruler moved the last one, and so what follows
	for e in staves[s].events:
		var b: float = e.b * nominal / end if end > nominal else e.b
		var on := ruler.filter(func(r): return absi(r.x - e.x) < 7)
		if on:
			by = on[0].b - b
		moved[e.b] = clampf(b + by, 0.0, nominal)
	for n in notes:
		if n.h == s and moved.has(n.b):
			n.b = moved[n.b]
			n.d = clampf(n.d, 0.1, maxf(0.1, nominal - n.b))


static func _number_endings(written: Array) -> void:
	var n := 0
	for i in written.size():
		var bar: Dictionary = written[i]
		if bar.bracket == null:
			n = 0
			continue
		if bar.bracket or n == 0:
			n += 1
		bar.road["endings"] = [n]
		var next = written[i + 1].bracket if i + 1 < written.size() else null
		if next == null or next == true:
			bar.road["ending_stop"] = true
