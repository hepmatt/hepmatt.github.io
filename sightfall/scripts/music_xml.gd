class_name MusicXml
## Reads MusicXML (.musicxml, .xml, .mxl) into a score, following repeats,
## endings, D.C., D.S. and codas. All positions are in quarter-note beats.

const GRACE := 0.12


static func read(bytes: PackedByteArray) -> Variant:
	var root := _tree(bytes)
	if root.is_empty():
		return "This file is not readable MusicXML."
	if root.n == "score-timewise":
		return "This is the rare time-wise kind of MusicXML. Export it again as a normal (part-wise) file."
	if root.n != "score-partwise":
		return "This XML file is not sheet music."
	var parts := _all(root, "part")
	if parts.is_empty():
		return "This score has no parts."

	var read_parts := parts.map(func(p): return _read_part(p))
	var picked := _pick_parts(read_parts)
	if picked.is_empty():
		return "No playable notes were found in this score."

	var score := {"title": _title(root), "composer": _composer(root), "notes": [], "tempos": [], "bars": [], "chords": [], "keys": []}
	# Tempo, repeats and jumps can sit in any part, so gather them from all.
	var count: int = read_parts.map(func(p): return p.size()).max()
	var roads := []
	for i in count:
		var road := {}
		for p in read_parts:
			if i < p.size():
				road.merge(p[i].road)
		roads.append(road)
	var order := _play_order(roads)
	var tempo_at := _tempo_at_start(read_parts, count)
	var open := {}
	var at := 0.0
	for i in order:
		var length := 0.0
		var nominal := 4.0
		var implicit := false
		for p in read_parts:
			if i < p.size():
				length = maxf(length, p[i].len)
				nominal = p[i].nominal
				implicit = implicit or p[i].implicit
		var lead: Dictionary = picked[0].part[i] if i < picked[0].part.size() else read_parts[0][0]
		var split: bool = roads[i].has("back") or (i > 0 and roads[i - 1].has("back")) or i == 0 or i == count - 1
		if length <= 0 or (length < nominal - 0.01 and not (implicit or split)):
			length = nominal
		score.bars.append([at, length, nominal, lead.unit, i + 1])
		score.keys.append([at, lead.fifths])
		score.tempos.append([at, tempo_at[i]])
		for p in read_parts:
			if i < p.size():
				for t in p[i].tempos:
					score.tempos.append([at + t[0], t[1]])
		for pick in picked:
			if i >= pick.part.size():
				continue
			for c in pick.part[i].chords:
				score.chords.append([at + c[0], c[1], c[2], c[3]])
			for n in pick.part[i].notes:
				var hand: int = pick.hand if pick.hand >= 0 else (0 if n.staff == 1 else 1)
				var b := maxf(0, at + n.b)
				var key := "%d:%d" % [n.m, hand]
				if n.stop and open.has(key) and absf(open[key].b + open[key].d - b) < 0.02:
					open[key].d += n.d
					if not n.start:
						open.erase(key)
					continue
				var note := {"b": b, "d": n.d, "m": n.m, "s": n.s, "h": hand}
				if n.f:
					note["f"] = n.f
				score.notes.append(note)
				if n.start:
					open[key] = note
		at += length
	if score.notes.is_empty():
		return "No playable notes were found in this score."
	return score


## Opens a compressed .mxl file and returns the score inside it.
static func unpack(path: String) -> PackedByteArray:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return PackedByteArray()
	var inner := ""
	if zip.file_exists("META-INF/container.xml"):
		for f in _find(_tree(zip.read_file("META-INF/container.xml")), "rootfile"):
			if inner == "":
				inner = f.a.get("full-path", "")
	if inner == "" or not zip.file_exists(inner):
		for f in zip.get_files():
			if not f.begins_with("META-INF") and f.get_extension().to_lower() in ["xml", "musicxml"]:
				inner = f
	var out := zip.read_file(inner) if inner != "" and zip.file_exists(inner) else PackedByteArray()
	zip.close()
	return out


# --- One part ---------------------------------------------------------------

static func _read_part(part: Dictionary) -> Array:
	var out := []
	var div := 1.0
	var beats := 4.0
	var type := 4.0
	var fifths := 0
	var shift := 0
	var endings := []
	for m in _all(part, "measure"):
		var bar := {"notes": [], "tempos": [], "chords": [], "road": {}, "len": 0.0,
			"implicit": m.a.get("implicit", "no") == "yes"}
		var cur := 0.0
		var chord_at := 0.0
		var graces := []
		var closing := false
		for e in m.c:
			match e.n:
				"attributes":
					div = maxf(float(_text(e, "divisions", str(div))), 0.001)
					var key := _one(e, "key")
					if key:
						fifths = int(_text(key, "fifths", str(fifths)))
					var time := _one(e, "time")
					if time and _one(time, "beats"):
						beats = 0.0
						for b in _text(time, "beats", "4").split("+"):
							beats += float(b)
						beats = maxf(beats, 1)
						type = maxf(float(_text(time, "beat-type", "4")), 1)
					var tr := _one(e, "transpose")
					if tr:
						shift = int(_text(tr, "chromatic", "0")) + 12 * int(_text(tr, "octave-change", "0"))
				"backup":
					cur = maxf(0, cur - float(_text(e, "duration", "0")) / div)
				"forward":
					cur += float(_text(e, "duration", "0")) / div
				"note":
					var grace := not _one(e, "grace").is_empty()
					var dur := 0.0 if grace else float(_text(e, "duration", "0")) / div
					var is_chord := not _one(e, "chord").is_empty()
					var start := chord_at if is_chord else cur
					var pitch := _one(e, "pitch")
					if pitch and not _one(e, "cue"):
						var step := _text(pitch, "step", "C")
						var alter := roundi(float(_text(pitch, "alter", "0")))
						var midi: int = 12 * (int(_text(pitch, "octave", "4")) + 1) + Theory.STEPS.get(step, 0) + alter + shift
						var ties := _all(e, "tie").map(func(t): return t.a.get("type", ""))
						var note := {"b": start, "d": dur, "m": midi, "staff": int(_text(e, "staff", "1")),
							"s": Theory.name_at(Theory.position(step, alter)) if shift % 12 == 0 else Theory.note_name(midi, fifths),
							"start": "start" in ties, "stop": "stop" in ties, "f": _finger(e)}
						if grace:
							if is_chord and graces:
								graces[-1].append(note)
							else:
								graces.append([note])
						elif dur > 0:
							bar.notes.append(note)
					if not grace and not is_chord:
						# Grace notes squeeze in just before the note they lead to.
						for g in graces.size():
							for n in graces[g]:
								n.b = cur - (graces.size() - g) * GRACE
								n.d = GRACE
								bar.notes.append(n)
						graces.clear()
						chord_at = cur
						cur += dur
				"harmony":
					var c := _harmony(e, cur + float(_text(e, "offset", "0")) / div)
					if c:
						bar.chords.append(c)
				"direction":
					var pos := cur + float(_text(e, "offset", "0")) / div
					var sound := _one(e, "sound")
					if sound:
						_read_sound(sound, pos, bar)
					if not sound or not sound.a.has("tempo"):
						for mm in _find(e, "metronome"):
							var bpm := _metronome(mm)
							if bpm > 0:
								bar.tempos.append([pos, bpm])
				"sound":
					_read_sound(e, cur, bar)
				"barline":
					var rep := _one(e, "repeat")
					if rep:
						if rep.a.get("direction", "") == "forward":
							bar.road["fwd"] = true
						else:
							bar.road["back"] = maxi(int(rep.a.get("times", "2")), 2)
					var end := _one(e, "ending")
					if end:
						if end.a.get("type", "") == "start":
							endings = Array(end.a.get("number", "1").replace(" ", ",").split(",", false)).map(func(x): return int(x))
						else:
							closing = true
			bar.len = maxf(bar.len, cur)
		if endings:
			bar.road["endings"] = endings
			if closing:
				bar.road["ending_stop"] = true
				endings = []
		bar["nominal"] = beats * 4.0 / type
		bar["fifths"] = fifths
		var compound := fmod(beats, 3) == 0 and type >= 8
		bar["unit"] = 12.0 / type if compound else minf(4.0 / type, 1.0)
		out.append(bar)
	return out


static func _read_sound(s: Dictionary, pos: float, bar: Dictionary) -> void:
	if float(s.a.get("tempo", "0")) > 0:
		bar.tempos.append([pos, float(s.a.tempo)])
	for k in ["dacapo", "dalsegno", "segno", "coda", "tocoda", "fine"]:
		if s.a.has(k):
			bar.road[k] = true


static func _metronome(m: Dictionary) -> float:
	var per := _text(m, "per-minute", "")
	var digits := ""
	for ch in per:
		if ch.is_valid_int() or (ch == "." and digits):
			digits += ch
		elif digits:
			break
	var unit: float = {"whole": 4.0, "half": 2.0, "quarter": 1.0, "eighth": 0.5, "16th": 0.25}.get(_text(m, "beat-unit", "quarter"), 1.0)
	if _one(m, "beat-unit-dot"):
		unit *= 1.5
	return float(digits) * unit


static func _harmony(e: Dictionary, at: float) -> Array:
	var root := _one(e, "root")
	if not root:
		return []
	var pos := Theory.position(_text(root, "root-step", "C"), roundi(float(_text(root, "root-alter", "0"))))
	var kind := _text(e, "kind", "major")
	if kind == "none":
		return []
	var triad := "maj"
	if kind.begins_with("minor") or kind == "major-minor":
		triad = "min"
	elif kind.contains("diminished"):
		triad = "dim"
	elif kind.begins_with("augmented"):
		triad = "aug"
	elif kind == "suspended-fourth":
		triad = "sus"
	var suffix: String = {"dominant": "7", "major-seventh": "maj7", "minor-seventh": "m7", "half-diminished": "m7♭5",
		"diminished-seventh": "dim7", "major-sixth": "6", "minor-sixth": "m6", "dominant-ninth": "9"}.get(kind,
		{"maj": "", "min": "m", "dim": "dim", "aug": "aug", "sus": "sus4"}[triad])
	return [at, pos, triad, Theory.name_at(pos) + suffix]


## Finds the piano: a two-staff part if there is one, else the first two parts.
static func _pick_parts(parts: Array) -> Array:
	var with_notes := []
	for p in parts:
		var staffs := {}
		var sum := 0.0
		var n := 0
		for bar in p:
			for note in bar.notes:
				staffs[note.staff] = true
				sum += note.m
				n += 1
		if n:
			with_notes.append({"part": p, "two": staffs.size() > 1, "avg": sum / n, "n": n, "hand": -1})
	var two := with_notes.filter(func(p): return p.two)
	if two:
		two.sort_custom(func(a, b): return a.n > b.n)
		return [two[0]]
	if with_notes.size() >= 2:
		var pair := with_notes.slice(0, 2)
		pair.sort_custom(func(a, b): return a.avg > b.avg)
		pair[0].hand = 0
		pair[1].hand = 1
		return pair
	if with_notes:
		with_notes[0].hand = 0 if with_notes[0].avg >= 55 else 1
	return with_notes


static func _tempo_at_start(parts: Array, count: int) -> Array:
	var out := []
	var bpm := 100.0
	for i in count:
		out.append(bpm)
		var last := -1.0
		for p in parts:
			if i < p.size():
				for t in p[i].tempos:
					if t[0] >= last:
						last = t[0]
						bpm = t[1]
	return out


# --- Repeats ----------------------------------------------------------------

## Turns the road signs of each written bar into the order the bars are played.
static func _play_order(roads: Array) -> Array:
	var out := []
	var i := 0
	var start := 0
	var time := 1
	var jumped := false
	while i < roads.size() and out.size() < 4000:
		var r: Dictionary = roads[i]
		if r.has("fwd") and start != i:
			start = i
			time = 1
		var next_is_ending: bool = r.has("ending_stop") and i + 1 < roads.size() and roads[i + 1].has("endings")
		if r.has("endings"):
			var final := i
			while final < roads.size() - 1 and not roads[final].has("ending_stop"):
				final += 1
			var is_last: bool = final + 1 >= roads.size() or not roads[final + 1].has("endings")
			if (is_last != true) if jumped else (time not in r.endings and not (is_last and time > r.endings.max())):
				i += 1
				continue
		out.append(i)
		if jumped and r.has("fine"):
			break
		if jumped and r.has("tocoda"):
			var coda := _sign(roads, "coda", i + 1)
			if coda >= 0:
				i = coda
				continue
		if r.has("back") and not jumped:
			var passes: int = r.back
			if r.has("endings"):
				passes = maxi(passes, r.endings.max() + (1 if next_is_ending else 0))
			if time < passes:
				time += 1
				i = start
				continue
			start = i + 1
			time = 1
		elif r.has("ending_stop") and not next_is_ending:
			start = i + 1
			time = 1
		if not jumped and (r.has("dacapo") or r.has("dalsegno")):
			jumped = true
			i = 0 if r.has("dacapo") else maxi(0, _sign(roads, "segno", 0))
			continue
		i += 1
	return out


static func _sign(roads: Array, key: String, from: int) -> int:
	for i in range(from, roads.size()):
		if roads[i].has(key):
			return i
	return -1


# --- XML helpers ------------------------------------------------------------

static func _title(root: Dictionary) -> String:
	var work := _one(root, "work")
	var t := _text(work, "work-title", "") if work else ""
	if t == "":
		t = _text(root, "movement-title", "")
	return " ".join(t.split("\n", false)).strip_edges()


static func _composer(root: Dictionary) -> String:
	for c in _find(root, "creator"):
		if c.a.get("type", "") == "composer":
			return " ".join(c.t.split("\n", false)).strip_edges()
	return ""


## Loads XML as nested {n: name, a: attributes, c: children, t: text}.
static func _tree(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > 2 and ((bytes[0] == 0xFF and bytes[1] == 0xFE) or (bytes[0] == 0xFE and bytes[1] == 0xFF)):
		bytes = bytes.get_string_from_utf16().trim_prefix("\ufeff").to_utf8_buffer()
	var x := XMLParser.new()
	if bytes.is_empty() or x.open_buffer(bytes) != OK:
		return {}
	var top := {"n": "", "a": {}, "c": [], "t": ""}
	var stack := [top]
	while x.read() == OK:
		match x.get_node_type():
			XMLParser.NODE_ELEMENT:
				var e := {"n": x.get_node_name(), "a": {}, "c": [], "t": ""}
				for i in x.get_attribute_count():
					e.a[x.get_attribute_name(i)] = x.get_attribute_value(i)
				stack[-1].c.append(e)
				if not x.is_empty():
					stack.append(e)
			XMLParser.NODE_ELEMENT_END:
				if stack.size() > 1:
					stack.pop_back()
			XMLParser.NODE_TEXT:
				stack[-1].t += x.get_node_data()
	return top.c[0] if top.c else {}


static func _one(e: Dictionary, n: String) -> Dictionary:
	for c in e.get("c", []):
		if c.n == n:
			return c
	return {}


static func _all(e: Dictionary, n: String) -> Array:
	return e.c.filter(func(c): return c.n == n)


static func _find(e: Dictionary, n: String) -> Array:
	var out := []
	for c in e.get("c", []):
		if c.n == n:
			out.append(c)
		out.append_array(_find(c, n))
	return out


static func _text(e: Dictionary, n: String, fallback: String) -> String:
	var c := _one(e, n)
	return c.t.strip_edges() if c and c.t.strip_edges() != "" else fallback


## The finger that the sheet has printed at a note, or 0.
static func _finger(note: Dictionary) -> int:
	for f in _find(note, "fingering"):
		if f.a.get("substitution", "no") == "no" and f.a.get("alternate", "no") == "no" and int(f.t) in range(1, 6):
			return int(f.t)
	return 0
