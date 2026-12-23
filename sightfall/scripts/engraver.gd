class_name Engraver
## Turns the notes being played into written music: chords with stems, beams
## and accidentals, rests and bar lines. It decides what to write; ScoreStrip
## draws it.
##
## Heights count lines and spaces up from middle C, so 0 is C4 and 2 is E4.

const LENGTHS := [4.0, 3.0, 2.0, 1.5, 1.0, 0.75, 0.5, 0.375, 0.25, 0.125]
const TRIPLETS := [2.0 / 3, 1.0 / 3, 1.0 / 6]
const LETTERS := "CDEFGAB"
const SHARPS := "FCGDAEB"
const MIDDLE := [6, -6]  # middle line of the treble and the bass staff
const REACH := [[-6, 16], [-17, 6]]  # beyond this a bar is written an octave away


## Returns {"chords", "rests", "beams", "bars"}. Every entry has "t", the second
## it falls on.
static func write(notes: Array, sheet: Dictionary) -> Dictionary:
	var out := {"chords": [], "rests": [], "beams": [], "bars": []}
	var parts := _by_bar(notes, sheet)
	for i in sheet.bars.size():
		var bar: Array = sheet.bars[i]
		var fifths := _key_at(sheet.keys, bar[0])
		out.bars.append({"t": Arranger.seconds(sheet.tempo, bar[0]), "n": int(bar[4]), "fifths": fifths, "time": _time(bar)})
		for h in 2:
			_write_bar(parts[i][h], bar, h, fifths, sheet, out)
	return out


## Alter each letter carries in a key, by its place in LETTERS.
static func key_alters(fifths: int) -> Array:
	var out := [0, 0, 0, 0, 0, 0, 0]
	for i in absi(fifths):
		var letter := SHARPS[i] if fifths > 0 else SHARPS[6 - i]
		out[LETTERS.find(letter)] = signi(fifths)
	return out


## Height and alter of a spelled note.
static func place(midi: int, spelled: String) -> Array:
	var alter := spelled.count("♯") - spelled.count("♭") + 2 * spelled.count("×")
	return [LETTERS.find(spelled[0]) + 7 * (floori((midi - alter) / 12.0) - 5), alter]


static func _time(bar: Array) -> Array:
	var beats: float = bar[2]
	if is_equal_approx(bar[3], 1.5) or is_equal_approx(bar[3], 0.5):
		return [roundi(beats * 2), 8]
	return [roundi(beats), 4]


static func _key_at(keys: Array, b: float) -> int:
	var f := 0
	for k in keys:
		if k[0] > b + 0.01:
			break
		f = clampi(int(k[1]), -7, 7)
	return f


## Cuts the notes at the bar lines and gives every piece a length that can be
## written. Pieces of one note are tied.
static func _by_bar(notes: Array, sheet: Dictionary) -> Array:
	var bars: Array = sheet.bars
	var out := []
	var straight := []
	for bar in bars:
		out.append([[], []])
		straight.append(not sheet.swing)
	var at := 0
	var home := PackedInt32Array()
	for n in notes:
		while at + 1 < bars.size() and n.b > bars[at + 1][0] - 0.03:
			at += 1
		home.append(at)
		var part := fposmod(n.b - bars[at][0], 1.0) if bars else 0.0
		if absf(part - 0.5) < 0.06 or absf(part - 0.25) < 0.04 or absf(part - 0.75) < 0.04:
			straight[at] = true
	for i in notes.size():
		var n: Dictionary = notes[i]
		var k := home[i]
		if k >= bars.size():
			break
		var from: float = maxf(0.0, _even(n.b - bars[k][0], straight[k]))
		var length := _nearest(_even(n.b + n.v - bars[k][0], straight[k]) - from)
		var spot := place(n.m, n.s)
		var tied := false
		while length > 0.06 and k < bars.size():
			var room: float = bars[k][1] - from
			var here := minf(length, room)
			if length - room < 0.1:
				length = here
			out[k][n.h].append({"u": from, "d": here, "p": spot[0], "alter": spot[1], "i": i, "tied": tied, "on": length - here > 0.06})
			length -= here
			tied = true
			from = 0.0
			k += 1
	return out


## Swung quavers are played long and short but written even.
static func _even(b: float, straight: bool) -> float:
	if straight:
		return b
	var beat := floorf(b + 0.001)
	var part := b - beat
	return beat + (part * 0.75 if part < 0.667 else 0.5 + (part - 0.6667) * 1.5)


static func _nearest(d: float) -> float:
	if d > 4.2:
		return maxf(4.0, roundf(d * 2) / 2)
	if d > 0.1 and absf(d * 8 - roundf(d * 8)) < 0.1:
		return roundf(d * 8) / 8
	var best := 4.0
	for l in LENGTHS + TRIPLETS:
		if absf(log(d / l)) < absf(log(d / best)) - 0.0001:
			best = l
	return best


static func _write_bar(pieces: Array, bar: Array, h: int, fifths: int, sheet: Dictionary, out: Dictionary) -> void:
	var start := func(u: float) -> float: return Arranger.seconds(sheet.tempo, bar[0] + u)
	if pieces.is_empty():
		if bar[1] > 0.9:
			out.rests.append({"t": start.call(bar[1] / 2.0), "d": 4.0, "h": h, "whole": true, "p": MIDDLE[h] + 2})
		return
	pieces.sort_custom(func(a, b): return a.u < b.u or (a.u == b.u and a.p < b.p))
	_trim(pieces)
	var shift := _shift(pieces, h)
	var groups := _groups(pieces, h, fifths, shift)
	for g in groups:
		g["t"] = start.call(g.at)
		g["end"] = start.call(g.at + g.d)
		out.chords.append(g)
	_beam(groups, bar, out.beams)
	for r in _gaps(pieces, bar[1]):
		out.rests.append({"t": start.call(r[0]), "d": r[1], "h": h, "whole": false, "p": MIDDLE[h]})


## A note that runs a hair into the next one is written up to it.
static func _trim(pieces: Array) -> void:
	for a in pieces:
		for b in pieces:
			var over: float = a.u + a.d - b.u
			if b.u > a.u + 0.05 and over > 0 and over < 0.13:
				a.d = b.u - a.u


static func _shift(pieces: Array, h: int) -> int:
	var lo := 99
	var hi := -99
	for p in pieces:
		lo = mini(lo, p.p)
		hi = maxi(hi, p.p)
	var shift := 0
	while hi + shift > REACH[h][1] and shift > -14:
		shift -= 7
	while lo + shift < REACH[h][0] and shift < 14 and shift >= 0:
		shift += 7
	return shift


static func _groups(pieces: Array, h: int, fifths: int, shift: int) -> Array:
	var groups := []
	var now := {}
	var usual := key_alters(fifths)
	for p in pieces:
		var at: float = p.u
		var left: float = p.d
		var tied: bool = p.tied
		while left > 0.06:
			var d := _fits(left)
			var g: Dictionary = {}
			for o in groups:
				if absf(o.at - at) < 0.04 and absf(o.d - d) < 0.02:
					g = o
			if g.is_empty():
				g = {"at": at, "d": d, "h": h, "heads": [], "shift": shift, "stem": 0, "beam": false, "fifths": fifths}
				g.merge(_look(d))
				groups.append(g)
			var mark := 9  # nothing to write
			var known: int = now.get(p.p, usual[posmod(p.p, 7)])
			if not tied and p.alter != known:
				mark = p.alter
				now[p.p] = p.alter
			if not g.heads.any(func(o): return o.p == p.p + shift):
				g.heads.append({"p": p.p + shift, "mark": mark, "i": p.i, "tie": left - d > 0.06 or p.on})
				if tied:
					g.heads[-1]["from"] = true
			at += d
			left -= d
			tied = true
	groups.sort_custom(func(a, b): return a.at < b.at or (a.at == b.at and a.d < b.d))
	for g in groups:
		g.heads.sort_custom(func(a, b): return a.p < b.p)
	for i in groups.size():
		var g: Dictionary = groups[i]
		var mid := _middle(g)
		for o in groups:
			if o != g and o.at < g.at + g.d - 0.04 and g.at < o.at + o.d - 0.04:
				var other := _middle(o)
				if absf(mid - other) > 0.1:
					g.stem = 1 if mid > other else -1
				else:
					g.stem = 1 if g.d < o.d else -1
		g["free"] = g.stem == 0
		if g.stem == 0:
			g.stem = -1 if mid >= MIDDLE[h] else 1
	return groups


static func _middle(g: Dictionary) -> float:
	return (g.heads[0].p + g.heads[-1].p) / 2.0


## The longest single length that fits. What is left over is tied on.
static func _fits(d: float) -> float:
	for l in TRIPLETS:
		if absf(d - l) < 0.03:
			return l
	for l in LENGTHS:
		if d > l - 0.03:
			return l
	return LENGTHS[-1]


## Note head, dot, flags and triplet mark for a length in beats.
static func _look(d: float) -> Dictionary:
	var three := TRIPLETS.any(func(l): return absf(d - l) < 0.03)
	var plain := d * 1.5 if three else d
	var dot := [3.0, 1.5, 0.75, 0.375].any(func(l): return absf(plain - l) < 0.02)
	var base := plain / 1.5 if dot else plain
	return {"head": 0 if base > 3.9 else (1 if base > 1.9 else 2), "dot": dot, "three": three,
		"flags": 0 if base > 0.9 else roundi(-log(base) / log(2))}


## Joins short notes that share a beat.
static func _beam(groups: Array, bar: Array, beams: Array) -> void:
	var beat: float = maxf(bar[3], 1.0) if fmod(bar[2], 1.0) == 0 or bar[3] > 1.0 else bar[2]
	for voice in [0, 1, -1]:
		var run := []
		for g in groups + [{}]:
			if g and (0 if g.free else g.stem) != voice:
				continue
			var joins: bool = g and run and g.flags > 0 and absf(run[-1].at + run[-1].d - g.at) < 0.05 and floorf(g.at / beat + 0.02) == floorf(run[0].at / beat + 0.02)
			if not joins:
				if run.size() > 1:
					_join(run, beams)
				run = []
			if g and g.flags > 0:
				run.append(g)


static func _join(run: Array, beams: Array) -> void:
	if run[0].free:
		var far := 0.0
		for g in run:
			for p in [g.heads[0].p, g.heads[-1].p]:
				var off: float = p - MIDDLE[g.h]
				if absf(off) > absf(far):
					far = off
		for g in run:
			g.stem = -1 if far >= 0 else 1
	for g in run:
		g.beam = true
	beams.append({"t": run[0].t, "end": run[-1].t, "groups": run})


## Silences in a bar, cut so that each starts on a multiple of its length.
static func _gaps(pieces: Array, length: float) -> Array:
	var out := []
	var at := 0.0
	var ends := pieces.map(func(p): return [p.u, p.u + p.d])
	ends.append([length, length])
	for e in ends:
		var to: float = e[0]
		while to - at > 0.2:
			var d := 0.25
			for l in [2.0, 1.0, 0.5]:
				if to - at > l - 0.05 and absf(at / l - roundf(at / l)) < 0.05:
					d = l
					break
			if absf(to - at - 1.0 / 3) < 0.04 or absf(to - at - 2.0 / 3) < 0.04:
				d = to - at  # The silent part of a triplet.
			out.append([at, d])
			at += d
		at = maxf(at, e[1])
	return out
