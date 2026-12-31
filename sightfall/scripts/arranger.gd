class_name Arranger
## Turns a score into something to play at each difficulty.
## Virtuoso teaches the piece, on the keys where it is written.
##   Easy: root notes in the left hand, plain three-note chords in the right.
##   Medium: the same roots, with a simplified melody. Hard: every written note.
## Arcade fits any song into the octave from middle C. Letters stay the same.
##   Easy: the tune on the beat, one key at a time. Medium: almost every note,
##   still one key at a time. Hard: a second key with it on the beats.
##   Expert: every note of the song.

const MIDDLE_C := 60
const EASY_GAP := 0.3  # seconds between two notes in Arcade, Easy
const MEDIUM_GAP := 0.19  # and in Medium and Hard, about five keys a second
const THIN := 0.1  # with fewer moments of two keys or more than this, a song has only single notes
const BEAT := 0.4  # seconds between two beats at least, where a beat asks for more
const REPEAT := 0.11  # a key can't be asked for again sooner than this

const JOIN := 0.05  # seconds that a note goes on under the next one
const KINDS := [
	["maj", "", [0, 4, 7]], ["min", "m", [0, 3, 7]], ["dim", "dim", [0, 3, 6]],
	["maj", "7", [0, 4, 7, 10]], ["min", "m7", [0, 3, 7, 10]], ["maj", "maj7", [0, 4, 7, 11]], ["dim", "dim7", [0, 3, 6, 9]],
]


## Returns {notes, rest, chords, bars, length, fold}, with times in seconds.
## rest holds the written notes the player is not responsible for. fold says
## that a key counts in any octave. chords are the plain ones that the easier
## levels play, see Harmony for those of the whole song. A note's o is the pitch it has in the song,
## and side the hand it was written for where h no longer says so. force is how
## hard it is struck when the game plays it, and hold how long it sounds then.
static func arrange(score: Dictionary, diff: String, hand: int, low := 21, high := 108, arcade := false) -> Dictionary:
	var tempo := _tempo_map(score.tempos)
	var written := []
	for n in score.notes:
		written.append({"b": n.b, "d": n.d, "m": int(n.m), "s": n.s, "h": (1 - int(n.h)) if score.get("swap", false) else int(n.h)})
		if n.has("f") and diff == "Hard" and not arcade:  # the fingers of the sheet are for all of its notes
			written[-1]["say"] = int(n.f)
	written.sort_custom(func(a, b): return a.b < b.b or (a.b == b.b and a.m < b.m))
	var chords := find_chords(score, written, tempo)
	var play := []
	if arcade:
		play = _arcade(score, written, chords, diff, tempo)
	else:
		match diff:
			"Easy":
				play = _roots(chords) + _triads(chords)
			"Medium":
				play = _roots(chords) + _melody(score, written, tempo)
			_:
				play = written.duplicate()
	if hand < 2 and not arcade:
		play = play.filter(func(n): return n.h == hand)
	var used := {}
	for n in play:
		used["%.3f:%d" % [n.b, n.get("o", n.m)]] = true
	var rest := written.filter(func(n): return not used.has("%.3f:%d" % [n.b, n.m]))
	var out := {"notes": _finish(play, tempo, low, high), "rest": _finish(rest, tempo, 21, 108), "chords": [], "bars": [], "length": 0.0, "fold": arcade,
		"sheet": {"bars": score.bars, "keys": score.keys, "tempo": tempo, "swing": score.get("swing", false)}}
	out.chords = Harmony.plain(chords, tempo)
	for b in score.bars:
		out.bars.append({"t": seconds(tempo, b[0]), "n": int(b[4])})
	for n in out.notes + out.rest:
		out.length = maxf(out.length, n.t + n.d)
	_touch(out.notes + out.rest, out.bars)
	_pedal(out.notes + out.rest, out.bars + chords.map(func(c): return {"t": seconds(tempo, c.b)}), out.length)
	return out


## How hard each note is struck when the game plays it, as its force: the melody sings
## over the rest of the right hand and over the left. Higher notes and the first
## of a bar get a little more, those between the beats a little less.
static func _touch(notes: Array, bars: Array) -> void:
	var first := {}
	for b in bars:
		first["%.3f" % b.t] = true
	var top := {}
	for n in notes:
		if n.side == 0:
			var t := "%.3f" % n.t
			top[t] = maxi(top.get(t, 0), n.o)
	for n in notes:
		var t := "%.3f" % n.t
		var f := 0.42 if n.side == 1 else 0.64 if n.o == top[t] else 0.5
		f += clampf((n.o - 66) * 0.002, -0.04, 0.05)
		n["force"] = f + (0.06 if first.has(t) else -0.04 if absf(n.b - roundf(n.b)) > 0.02 else 0.0)


## How long each note sounds when the game plays it, as its hold: a pianist lets
## the notes of a chord ring together until the harmony changes, and joins the
## steps of a melody without blurring them. Never shorter than it is written,
## but for a key that is needed again.
static func _pedal(notes: Array, changes: Array, end: float) -> void:
	var lifts := changes.map(func(c): return c.t)
	lifts.append(end)
	lifts.sort()
	notes.sort_custom(func(a, b): return a.t < b.t)
	for i in notes.size():
		var n: Dictionary = notes[i]
		var written: float = n.t + n.d
		var until := written
		var lift := lifts.bsearch(n.t + 0.02)
		if lift < lifts.size():
			until = maxf(written, lifts[lift] + JOIN)
		for k in range(i + 1, notes.size()):
			var next: Dictionary = notes[k]
			if next.t >= until:
				break
			if next.t < n.t + 0.02:
				continue
			var step := absi(next.o - n.o)
			if step == 0:
				until = next.t - 0.012
			elif step < 3 and next.t > written - 0.02:
				until = next.t + JOIN
		n["hold"] = until - n.t


static func _finish(list: Array, tempo: Array, low: int, high: int) -> Array:
	var seen := {}
	var out := []
	for n in list:
		var m: int = n.m
		# A key the player does not own moves by octaves to one they do.
		while m < low:
			m += 12
		while m > high:
			m -= 12
		var t := seconds(tempo, n.b)
		var d := maxf(0.05, seconds(tempo, n.b + n.d) - t)
		var key := "%.3f:%d" % [n.b, m]
		if seen.has(key):
			seen[key].d = maxf(seen[key].d, d)
			continue
		var o := {"t": t, "d": d, "b": n.b, "v": n.d, "m": m, "o": n.get("o", n.m), "s": n.s, "h": n.h, "side": n.get("side", n.h)}
		if n.has("say"):
			o["say"] = n.say
		seen[key] = o
		out.append(o)
	out.sort_custom(func(a, b): return a.t < b.t or (a.t == b.t and a.m < b.m))
	return out


# --- Tempo ------------------------------------------------------------------

static func _tempo_map(tempos: Array) -> Array:
	var out := [[0.0, 0.0, 100.0]]  # beat, second, bpm
	for t in tempos:
		var last: Array = out[-1]
		var bpm := clampf(t[1], 10, 500)
		if t[0] <= last[0] + 0.0001:
			last[2] = bpm
		elif bpm != last[2]:
			out.append([t[0], last[1] + (t[0] - last[0]) * 60.0 / last[2], bpm])
	return out


static func seconds(tempo: Array, beat: float) -> float:
	var lo := 0
	var hi := tempo.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if tempo[mid][0] <= beat:
			lo = mid
		else:
			hi = mid - 1
	return tempo[lo][1] + (beat - tempo[lo][0]) * 60.0 / tempo[lo][2]


# --- Chords -----------------------------------------------------------------

## One entry per chord strike: {b, d, pos, triad, name}. Chord symbols printed
## in the sheet music win; otherwise the chord is worked out from the notes.
static func find_chords(score: Dictionary, notes: Array, tempo: Array) -> Array:
	var out := []
	var symbols: Array = score.chords
	var k := 0
	var from := 0
	for bar in score.bars:
		var b: float = bar[0]
		var end: float = b + bar[1]
		if symbols:
			var cuts := []
			while k < symbols.size() and symbols[k][0] < end - 0.01:
				cuts.append(symbols[k])
				k += 1
			if (cuts.is_empty() or cuts[0][0] > b + 0.01) and out:
				cuts.push_front([b, out[-1].pos, out[-1].triad, out[-1].name])
			for i in cuts.size():
				var stop: float = cuts[i + 1][0] if i + 1 < cuts.size() else end
				if stop - cuts[i][0] > 0.2:
					out.append({"b": maxf(cuts[i][0], b), "d": stop - cuts[i][0], "pos": int(cuts[i][1]), "triad": cuts[i][2], "name": cuts[i][3]})
			continue
		if bar == score.bars[0] and bar[1] < bar[2] - 0.01:
			continue  # A pickup bar is melody only.
		while from < notes.size() and notes[from].b < b - 16:
			from += 1
		var fifths := _key_at(score.keys, b)
		var whole := _best_chord(notes, from, b, end, fifths)
		if whole.is_empty():
			continue
		var mid: float = b + bar[1] / 2.0
		var parts := [whole]
		if bar[1] >= 2.9 and fmod(bar[1], 2.0) != 1.0 and seconds(tempo, mid) - seconds(tempo, b) >= 0.9:
			var one := _best_chord(notes, from, b, mid, fifths)
			var two := _best_chord(notes, from, mid, end, fifths)
			if one and two and [one.pos, one.triad] != [two.pos, two.triad] and (one.fit + two.fit) / 2 > whole.fit + 0.12:
				parts = [one, two]
		out.append_array(parts)
	if not symbols:
		_borrow_thirds(out)
	return out


## A chord played without its third sounds like the last one on that root.
static func _borrow_thirds(chords: Array) -> void:
	var known := {}
	for c in chords:
		if c.sure:
			known[c.pos] = c
		elif known.has(c.pos) and c.triad in ["maj", "min"] and known[c.pos].triad in ["maj", "min"]:
			c.triad = known[c.pos].triad
			c.name = Theory.name_at(c.pos) + ("m" if c.triad == "min" else "")


static func _key_at(keys: Array, b: float) -> int:
	var f := 0
	for k in keys:
		if k[0] > b + 0.01:
			break
		f = int(k[1])
	return f


static func _best_chord(notes: Array, from: int, b: float, end: float, fifths: int) -> Dictionary:
	var w := PackedFloat32Array()
	w.resize(12)
	var total := 0.0
	var bass := 200.0
	var bass_pc := 0
	var first := end
	for i in range(from, notes.size()):
		var n: Dictionary = notes[i]
		if n.b >= end - 0.01:
			break
		var over: float = minf(n.b + n.d, end) - maxf(n.b, b)
		if over <= 0.05:
			continue
		var weight := minf(over, 2.0) * (1.5 if n.b <= b + 0.05 else 1.0) * (1.3 if n.h == 1 else 1.0)
		w[n.m % 12] += weight
		total += weight
		first = minf(first, maxf(n.b, b))
		var rank: float = n.m + (n.b - b) * 1.5  # low and early sounds like the bass
		if rank < bass:
			bass = rank
			bass_pc = n.m % 12
	if total <= 0:
		return {}
	var best := {}
	for root in 12:
		if w[root] <= 0:
			continue
		for kind in KINDS:
			var inside := 0.0
			var fit := 0.15 if root == bass_pc else 0.0
			for i in kind[2]:
				var have := w[(root + i) % 12] / total
				inside += have
				if have < 0.02:
					fit -= 0.05 if i == 7 else 0.12
					if i in [3, 4] and posmod((root + i) * 7 - fifths + 1, 12) > 6:
						fit -= 0.05  # With no third to hear, take the one in the key.
			fit += inside * 1.6 - 0.6
			if kind[2].size() > 3:
				fit -= 0.08
			if kind[0] == "dim":
				fit -= 0.12  # Usually a seventh chord without its root in the bass.
			if best.is_empty() or fit > best.fit:
				var pos := Theory.spell(root, fifths)
				best = {"b": first, "d": end - first, "pos": pos, "triad": kind[0], "name": Theory.name_at(pos) + kind[1], "fit": fit,
					"sure": w[(root + 3) % 12] + w[(root + 4) % 12] > total * 0.02}
	return best


## Root notes sit between F2 and E3, chords between G3 and C5, so they fit
## every keyboard with four octaves or more.
static func _roots(chords: Array) -> Array:
	return chords.map(func(c): return {"b": c.b, "d": c.d * 0.95, "m": 41 + posmod(c.pos * 7 - 41, 12), "s": Theory.name_at(c.pos), "h": 1})


static func _triads(chords: Array) -> Array:
	var out := []
	for c in chords:
		var root := 55 + posmod(c.pos * 7 - 55, 12)
		for i in Theory.TRIADS[c.triad]:
			out.append({"b": c.b, "d": c.d * 0.95, "m": root + i[0], "s": Theory.name_at(c.pos + i[1]), "h": 0})
	return out


# --- Melody -----------------------------------------------------------------

## The top line of the right hand.
static func _top(notes: Array) -> Array:
	var top := []
	for n in notes:
		if n.h != 0 or n.d < 0.13:
			continue
		if top and absf(top[-1].b - n.b) < 0.06:
			if n.m > top[-1].m:
				top[-1] = n
		elif top and top[-1].m > n.m and top[-1].b + top[-1].d > n.b + 0.06:
			continue  # An inner voice under a melody note that is still held.
		else:
			top.append(n)
	return top


## The top line, thinned to notes on the beat and long notes.
static func _melody(score: Dictionary, notes: Array, tempo: Array) -> Array:
	var top := _top(notes)
	var kept := []
	var i := 0
	for k in score.bars.size():
		var bar: Array = score.bars[k]
		var unit: float = _beat(bar, tempo)
		var origin: float = bar[0] + bar[1] if k == 0 and bar[1] < bar[2] - 0.01 else bar[0]
		while i < top.size() and top[i].b < bar[0] + bar[1] - 0.001:
			var phase := fposmod(top[i].b - origin, unit)
			if minf(phase, unit - phase) < 0.08 or top[i].d >= unit * 0.99:
				kept.append(top[i])
			i += 1
	var out := []
	for j in kept.size():
		var n: Dictionary = kept[j].duplicate()
		var gap: float = kept[j + 1].b - n.b if j + 1 < kept.size() else n.d
		# Hold through the notes that were left out, but not through real rests.
		n.d = minf(gap * 0.95, maxf(n.d, 1.0 if gap < 2.0 else n.d))
		out.append(n)
	return out


# --- Arcade -----------------------------------------------------------------

static func _arcade(score: Dictionary, written: Array, chords: Array, diff: String, tempo: Array) -> Array:
	var out := []
	match diff:
		"Easy":
			out = _filled(_spaced(_melody(score, written, tempo), EASY_GAP, tempo), _bass(chords, written), EASY_GAP, tempo)
		"Medium", "Hard":
			if written.is_empty():  # only chords are known
				out = _broken(chords, tempo) if diff == "Medium" else _triads(chords) + _roots(chords)
			else:
				# What matters most gets its place first: the beats of the tune,
				# then the rest of it, then whatever else is struck.
				out = _spaced(_melody(score, written, tempo), MEDIUM_GAP, tempo)
				out = _filled(out, _top(written), MEDIUM_GAP, tempo)
				out = _filled(out, _singles(written), MEDIUM_GAP, tempo)
				if diff == "Hard":
					out += _seconds(out, score, written, chords, tempo)
		_:
			out = written.map(func(n): return n.duplicate())
	return _one_octave(out, tempo)


## The root of each chord. Where the song has that note at that moment, it is
## the one meant, so that a hit sounds as the song does.
static func _bass(chords: Array, written: Array) -> Array:
	var out := _roots(chords)
	var at := 0
	for n in out:
		while at < written.size() and written[at].b < n.b - 0.01:
			at += 1
		for i in range(at, written.size()):
			if written[i].b > n.b + 0.01:
				break
			if posmod(written[i].m - n.m, 12) == 0:
				n.b = written[i].b
				n.m = written[i].m
				break
	return out


static func _spaced(tune: Array, gap: float, tempo: Array) -> Array:
	var out := []
	var last := -9.0
	for n in tune:
		var t := seconds(tempo, n.b)
		if t - last >= gap:
			out.append(n)
			last = t
	return out


## The tune, with more notes in the places where there is time for them.
static func _filled(tune: Array, more: Array, gap: float, tempo: Array) -> Array:
	var out := tune.duplicate()
	var times := out.map(func(n): return seconds(tempo, n.b))
	for n in more:
		var t := seconds(tempo, n.b)
		var i := times.bsearch(t)
		if (i == 0 or t - times[i - 1] >= gap) and (i == times.size() or times[i] - t >= gap):
			out.insert(i, n.duplicate())
			times.insert(i, t)
	for i in out.size() - 1:
		out[i].d = minf(out[i].d, (out[i + 1].b - out[i].b) * 0.95)
	return out


## One note for every moment at which something is struck: the highest of the
## right hand, or else the lowest of the left.
static func _singles(written: Array) -> Array:
	var out := []
	for n in written:
		if out and n.b - out[-1].b < 0.06:
			var o: Dictionary = out[-1]
			if n.h < o.h or (n.h == o.h and (n.m > o.m) == (n.h == 0)):
				out[-1] = n
		else:
			out.append(n)
	return out


## A second key for the notes on the beats: the lowest one that is struck with
## it, or else the highest. A song of single notes gets one where a chord
## begins: its root, or the fifth when the root is there already.
static func _seconds(tune: Array, score: Dictionary, written: Array, chords: Array, tempo: Array) -> Array:
	var out := []
	var at := 0
	var from := 0
	var chord := 0
	var thin := _is_thin(written)
	for k in score.bars.size():
		var bar: Array = score.bars[k]
		var unit: float = _beat(bar, tempo)
		var origin: float = bar[0] + bar[1] if k == 0 and bar[1] < bar[2] - 0.01 else bar[0]
		while at < tune.size() and tune[at].b < bar[0] + bar[1] - 0.001:
			var n: Dictionary = tune[at]
			at += 1
			var phase := fposmod(n.b - origin, unit)
			if minf(phase, unit - phase) > 0.06:
				continue
			while from < written.size() and written[from].b < n.b - 0.03:
				from += 1
			var more := {}
			for i in range(from, written.size()):
				var w: Dictionary = written[i]
				if w.b > n.b + 0.03:
					break
				if posmod(w.m - n.m, 12) and (more.is_empty() or (more.h == 0 and (w.h == 1 or w.m > more.m)) or (w.h == 1 and w.m < more.m)):
					more = w
			while chord + 1 < chords.size() and chords[chord + 1].b < n.b + 0.03:
				chord += 1
			if more.is_empty() and thin and chords and absf(chords[chord].b - n.b) < 0.03:
				var c: Dictionary = chords[chord]
				more = _roots([c])[0]
				if posmod(more.m - n.m, 12) == 0:
					var fifth: Array = Theory.TRIADS[c.triad][2]
					more.m += fifth[0]
					more.s = Theory.name_at(c.pos + fifth[1])
				more.b = n.b
			if more:
				out.append(more.duplicate())
	for i in out.size() - 1:
		out[i].d = minf(out[i].d, (out[i + 1].b - out[i].b) * 0.95)
	return out


static func _is_thin(written: Array) -> bool:
	var moments := 0
	var full := 0
	var last := {"b": -9.0, "m": 0}
	var counted := false
	for n in written:
		if n.b - last.b > 0.03:
			moments += 1
			counted = false
			last = n
		elif not counted and posmod(n.m - last.m, 12):
			full += 1
			counted = true
	return full < moments * THIN


## The beats of a bar, or every other one where they come fast.
static func _beat(bar: Array, tempo: Array) -> float:
	var unit: float = bar[3]
	while seconds(tempo, bar[0] + unit) - seconds(tempo, bar[0]) < BEAT and unit < bar[2]:
		unit *= 2
	return unit


## Chords one key after the other, for songs of which only the chords are known.
static func _broken(chords: Array, tempo: Array) -> Array:
	var out := []
	for c in chords:
		var three := _triads([c])
		var step := 1.0
		while seconds(tempo, c.b + step) - seconds(tempo, c.b) < EASY_GAP:
			step *= 2
		for i in maxi(1, floori(c.d / step + 0.01)):
			var n: Dictionary = three[[0, 1, 2, 1][i % 4]].duplicate()
			n.b = c.b + i * step
			n.d = minf(step, c.b + c.d - n.b) * 0.95
			out.append(n)
	return out


## Folds everything into the octave from middle C. Where that puts two notes on
## one key at once, the higher one is the player's and the game plays the other.
static func _one_octave(list: Array, tempo: Array) -> Array:
	list.sort_custom(func(a, b): return a.b < b.b - 0.001 or (absf(a.b - b.b) <= 0.001 and a.m > b.m))
	var out := []
	var last := {}  # key -> the note it was last asked for
	for n in list:
		var key := MIDDLE_C + posmod(n.m, 12)
		if last.has(key):
			var before: Dictionary = last[key]
			if seconds(tempo, n.b) - seconds(tempo, before.b) < REPEAT:
				continue
			before.d = minf(before.d, (n.b - before.b) * 0.95)
		n["o"] = n.m
		n["side"] = n.h
		n.m = key
		n.h = 0
		last[key] = n
		out.append(n)
	return out
