class_name MidiFile
## Reads a standard MIDI file into the same score format as MusicXml.

static func read(b: PackedByteArray) -> Variant:
	if b.size() < 14 or b.slice(0, 4).get_string_from_ascii() != "MThd":
		return "This is not a readable MIDI file."
	var ppq := _be(b, 12, 2)
	if ppq & 0x8000 or ppq == 0:
		return "This MIDI file uses film timecode instead of beats, which is not supported."
	var notes := []
	var tempos := [[0.0, 120.0]]
	var times := []
	var keys := [[0.0, 0, false]]  # beat, fifths, minor
	var names := {}
	var pos := 8 + _be(b, 4, 4)
	var track := 0
	var end := 0.0
	while pos + 8 <= b.size():
		var stop := mini(pos + 8 + _be(b, pos + 4, 4), b.size())
		var is_track := b.slice(pos, pos + 4).get_string_from_ascii() == "MTrk"
		pos += 8
		if not is_track:
			pos = stop
			continue
		var tick := 0
		var status := 0
		var on := {}
		var program := {}
		while pos < stop:
			var v := _varint(b, pos, stop)
			tick += v[0]
			pos = v[1]
			if pos >= stop:
				break
			if b[pos] & 0x80:
				status = b[pos]
				pos += 1
			var at := tick / float(ppq)
			if status == 0xFF:
				if pos >= stop:
					break
				var kind := b[pos]
				v = _varint(b, pos + 1, stop)
				pos = v[1]
				var d := b.slice(pos, mini(pos + v[0], stop))
				pos += v[0]
				if kind == 0x51 and d.size() >= 3 and _be(d, 0, 3) > 0:
					tempos.append([at, 60000000.0 / _be(d, 0, 3)])
				elif kind == 0x58 and d.size() >= 2 and d[0] > 0:
					times.append([at, d[0], 1 << mini(d[1], 6)])
				elif kind == 0x59 and d.size() >= 2:
					keys.append([at, clampi(d[0] if d[0] < 128 else d[0] - 256, -7, 7), d[1] == 1])
				elif kind == 0x03:
					names[track] = d.get_string_from_utf8().to_lower()
				elif kind == 0x2F:
					break
				continue
			if status >= 0xF0:
				v = _varint(b, pos, stop)
				pos = v[1] + v[0]
				continue
			if status < 0x80:
				return "This MIDI file is damaged."
			var op := status & 0xF0
			var ch := status & 0x0F
			var need := 1 if op in [0xC0, 0xD0] else 2
			if pos + need > stop:
				break
			var x := b[pos]
			var y := b[pos + 1] if need == 2 else 0
			pos += need
			if op == 0xC0:
				program[ch] = x
			elif op == 0x90 or op == 0x80:
				var id := ch * 128 + x
				if on.get(id, []):
					var n: Dictionary = on[id].pop_front()
					n.d = maxf(at - n.b, 0.05)
					end = maxf(end, at)
				if op == 0x90 and y > 0 and ch != 9:
					var n := {"b": at, "d": 0.25, "m": x, "src": track * 16 + ch, "track": track, "piano": program.get(ch, 0) < 8}
					notes.append(n)
					on.get_or_add(id, []).append(n)
		pos = stop
		track += 1
	if notes.any(func(n): return n.piano):
		notes = notes.filter(func(n): return n.piano)
	if notes.is_empty():
		return "No piano notes were found in this MIDI file."
	notes.sort_custom(func(p, q): return p.b < q.b or (p.b == q.b and p.m < q.m))
	_assign_hands(notes, names)
	tempos.sort_custom(func(p, q): return p[0] < q[0])
	keys.sort_custom(func(p, q): return p[0] < q[0])
	var score := {"title": "", "composer": "", "notes": [], "tempos": tempos, "bars": _bars(times, end), "chords": [], "keys": keys}
	var k := 0
	for n in notes:
		while k + 1 < keys.size() and keys[k + 1][0] <= n.b + 0.01:
			k += 1
		score.notes.append({"b": n.b, "d": n.d, "m": n.m, "s": _name(n.m, keys[k][1], keys[k][2]), "h": n.h})
	return score


## A MIDI file holds keys, not spellings. So a white key is called C or F, and
## B♯ or E♯ only where the scale needs it: its own seven notes, and the raised
## seventh of a minor key.
static func _name(midi: int, fifths: int, minor: bool) -> String:
	var pos := Theory.spell(midi, fifths)
	var needed := pos - fifths in range(-1, 6) or (minor and pos - fifths == 8)
	return Theory.name_at(pos) if needed or Theory.is_black(midi) else Theory.note_name(midi)


static func _bars(times: Array, end: float) -> Array:
	times.sort_custom(func(p, q): return p[0] < q[0])
	if times.is_empty() or times[0][0] > 0:
		times.push_front([0.0, 4, 4])
	var out := []
	var at := 0.0
	var i := 0
	while at < end - 0.01 and out.size() < 5000:
		while i + 1 < times.size() and times[i + 1][0] <= at + 0.01:
			i += 1
		var nominal: float = times[i][1] * 4.0 / times[i][2]
		var length := nominal
		if i + 1 < times.size() and times[i + 1][0] < at + nominal:
			length = times[i + 1][0] - at
		var unit: float = 12.0 / times[i][2] if times[i][1] % 3 == 0 and times[i][2] >= 8 else minf(4.0 / times[i][2], 1.0)
		out.append([at, length, nominal, unit, out.size() + 1])
		at += length
	return out


## Two tracks or channels are taken as the two hands. Anything else is split
## by pitch, following where the gap between the hands sits at each moment.
static func _assign_hands(notes: Array, names: Dictionary) -> void:
	var left := RegEx.create_from_string("(?i)\\b(left|lh|l\\.h|bass|links|gauche)\\b")
	var right := RegEx.create_from_string("(?i)\\b(right|rh|r\\.h|treble|rechts|droite)\\b")
	var groups := {}
	for n in notes:
		var g: Dictionary = groups.get_or_add(n.src, {"sum": 0.0, "n": 0, "track": n.track})
		g.sum += n.m
		g.n += 1
	if groups.size() == 2:
		var ids := groups.keys()
		ids.sort_custom(func(p, q): return groups[p].sum / groups[p].n > groups[q].sum / groups[q].n)
		var a: String = names.get(groups[ids[0]].track, "")
		var b: String = names.get(groups[ids[1]].track, "")
		if groups[ids[0]].track != groups[ids[1]].track and ((left.search(a) and not left.search(b)) or (right.search(b) and not right.search(a))):
			ids.reverse()
		for n in notes:
			n["h"] = 0 if n.src == ids[0] else 1
		return
	var lo := 0
	for i in notes.size():
		var at: float = notes[i].b
		while notes[lo].b < at - 1.0:
			lo += 1
		var near := []
		var k := lo
		while k < notes.size() and notes[k].b <= at + 1.0:
			near.append(notes[k].m)
			k += 1
		near.sort()
		var split := 60.0
		if near[-1] - near[0] > 14:
			var best := -100.0
			for j in range(1, near.size()):
				var mid: float = (near[j] + near[j - 1]) / 2.0
				var worth: float = near[j] - near[j - 1] - absf(mid - 60) * 0.35
				if worth > best:
					best = worth
					split = mid
		notes[i]["h"] = 0 if notes[i].m >= split else 1


static func _be(b: PackedByteArray, at: int, n: int) -> int:
	var v := 0
	for i in n:
		v = v << 8 | b[at + i]
	return v


static func _varint(b: PackedByteArray, at: int, stop: int) -> Array:
	var v := 0
	while at < stop:
		v = v << 7 | (b[at] & 0x7F)
		at += 1
		if b[at - 1] < 0x80:
			break
	return [v, at]
