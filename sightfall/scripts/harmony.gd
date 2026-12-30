class_name Harmony
## Finds the chords in written notes and names them as a lead sheet does:
## Fm, A♭add9, D♭/A♭. The bars are cut where that explains the notes best, so a
## chord begins where the music changes and not on every note that passes by.

const DEGREES := {  # kind -> how far each note is from the root: in half steps, and on the line of fifths
	"": [[0, 0], [4, 4], [7, 1]], "m": [[0, 0], [3, -3], [7, 1]], "5": [[0, 0], [7, 1]],
	"dim": [[0, 0], [3, -3], [6, -6]], "aug": [[0, 0], [4, 4], [8, 8]],
	"sus2": [[0, 0], [2, 2], [7, 1]], "sus4": [[0, 0], [5, -1], [7, 1]],
	"7": [[0, 0], [4, 4], [7, 1], [10, -2]], "m7": [[0, 0], [3, -3], [7, 1], [10, -2]], "maj7": [[0, 0], [4, 4], [7, 1], [11, 5]],
	"add9": [[0, 0], [2, 2], [4, 4], [7, 1]], "m(add9)": [[0, 0], [2, 2], [3, -3], [7, 1]],
	"6": [[0, 0], [4, 4], [7, 1], [9, 3]], "m6": [[0, 0], [3, -3], [7, 1], [9, 3]],
	"root": [[0, 0]],  # one note in the bass, and nothing above it
	"m7♭5": [[0, 0], [3, -3], [6, -6], [10, -2]], "dim7": [[0, 0], [3, -3], [6, -6], [9, -9]], "7sus4": [[0, 0], [5, -1], [7, 1], [10, -2]],
}
const RARE := {"": 0.0, "m": 0.0, "5": 0.05, "dim": 0.12, "aug": 0.18, "sus2": 0.2, "sus4": 0.2, "7": 0.11, "m7": 0.11, "maj7": 0.11,
	"add9": 0.18, "m(add9)": 0.18, "6": 0.3, "m6": 0.3, "root": 0.35, "m7♭5": 0.16, "dim7": 0.14, "7sus4": 0.2}
const HEARD := 0.16  # a note weaker than this is not there
const CHANGE := 0.55  # beats of a perfect fit that a new chord has to be worth
const LANDS := 0.65  # and less where the bass strikes its root
const MOVES := 0.5  # what another bass under the same chord has to be worth
const HIGH := 62  # one voice alone above this is a tune, not a chord
const ASIDE := 0.3  # how little a chord fits whose bass goes elsewhere
const DEEP := 52  # a note on its own below this can stand for a chord
const IN_KEY := {0: "", 2: "m", 4: "m", 5: "", 7: "", 9: "m"}  # the chord on each step of the key, in half steps from its major root

static var _known := []  # [the notes of the last song, its chords]


## The chords of a song for playing: [{t, end, name, tones, root, bass, bare}],
## in seconds. Chord symbols printed in the sheet win. Working them out takes a
## moment, so the last song is kept.
static func of(score: Dictionary, tempo: Array) -> Array:
	if _known.is_empty() or not is_same(_known[0], score.notes):
		_known = [score.notes, [] if score.chords else find(score.notes, score.bars, score.keys)]
	return _timed(Arranger.find_chords(score, [], tempo).map(printed) if score.chords else _known[1], tempo)


## The same for plain chords, as the easier levels play them.
static func plain(chords: Array, tempo: Array) -> Array:
	return _timed(chords.map(printed), tempo)


static func _timed(chords: Array, tempo: Array) -> Array:
	var out := []
	for c in chords:
		if out and out[-1].name == c.name and c.b - out[-1].end < 2.0:
			out[-1].end = c.end
		else:
			out.append(c.duplicate())
	for c in out:
		c["t"] = Arranger.seconds(tempo, c.b)
		c.end = Arranger.seconds(tempo, c.end)
	return out


## A chord of Arranger.find_chords, which has a name but not every note.
static func printed(c: Dictionary) -> Dictionary:
	var root: int = posmod(c.pos * 7, 12)
	var kind: String = c.name.trim_prefix(Theory.name_at(c.pos)).get_slice("/", 0)
	var steps: Array = DEGREES.get(kind, Theory.TRIADS[c.triad])
	var under: String = c.name.get_slice("/", 1) if "/" in c.name else ""
	var bass := root
	for pc in 12:
		if under and under in [key_name(pc, 5), key_name(pc, -5)]:
			bass = pc
	return {"b": c.b, "end": c.b + c.d, "name": c.name, "root": root, "bass": bass, "bare": false, "tones": steps.map(func(d): return (root + d[0]) % 12)}


## Every change of chord, see _chord. Times are in beats and tones are pitch
## classes, from the root upwards.
static func find(notes: Array, bars: Array, keys: Array) -> Array:
	var list := notes.map(func(n): return {"b": n.b, "d": n.d, "m": int(n.m)})
	list.sort_custom(func(a, b): return a.b < b.b)
	var longest := 0.0
	for n in list:
		longest = maxf(longest, n.d)
	var paths := {-1: {"score": 0.0, "way": []}}  # chord -> the best way to be in it now
	var from := 0
	for bar in bars:
		var cuts := _cuts(bar)
		while from < list.size() and list[from].b < bar[0] - longest:
			from += 1
		var near := []  # what sounds in this bar
		for i in range(from, list.size()):
			if list[i].b >= bar[0] + bar[1]:
				break
			if list[i].b + list[i].d > bar[0] + 0.05:
				near.append(list[i])
		var at := [paths]
		for z in range(1, cuts.size()):
			at.append({})
		for a in cuts.size() - 1:
			if at[a].is_empty():
				continue
			var ahead := {"score": -INF}
			for c in at[a]:
				if at[a][c].score > ahead.score:
					ahead = at[a][c]
			for z in range(a + 1, cuts.size()):
				var long: float = cuts[z] - cuts[a]
				var heard := _hear(near, cuts[a], cuts[z])
				var fits := _fits(heard)
				if fits.is_empty():  # silence, or nothing to go by: the chord goes on
					for c in at[a]:
						_keep(at[z], c, at[a][c].score, at[a][c].way, [])
					continue
				var price := CHANGE * (1.0 if a == 0 else 1.6 if absf(cuts[a] - bar[0] - bar[1] / 2.0) < 0.01 else 2.2)
				for c in fits:
					# A bass note struck on the root announces a new chord.
					var root: int = c / DEGREES.size()
					var bass: int = root if heard.first == root else heard.bass
					var cost := price * (LANDS if bass == root and (heard.struck or heard.first == root) else 1.0)
					var part := [cuts[a], cuts[z], c, bass]
					var score: float = fits[c] * long
					_keep(at[z], c, ahead.score + score - cost, ahead.way, part)
					if at[a].has(c):
						var before: Dictionary = at[a][c]
						_keep(at[z], c, before.score + score - (MOVES if before.way and before.way[1][3] != bass else 0.0), before.way, part)
		paths = at[-1]
	var best := {"score": -INF, "way": []}
	for c in paths:
		if paths[c].score > best.score:
			best = paths[c]
	return _named(_unroll(best.way), bars, keys)


static func _keep(into: Dictionary, chord: int, score: float, way: Array, part: Array) -> void:
	if not into.has(chord) or into[chord].score < score:
		into[chord] = {"score": score, "way": [way, part] if part else way}


## A way is the way before it and its last part, which spares copying.
static func _unroll(way: Array) -> Array:
	var out := []
	while way:
		out.append(way[1])
		way = way[0]
	out.reverse()
	return out


## Where a chord may begin in this bar: on its beats.
static func _cuts(bar: Array) -> Array:
	var out := [bar[0]]
	var end: float = bar[0] + bar[1]
	var unit: float = maxf(bar[3], 0.5)
	var b: float = end - unit
	var back := []
	while b > bar[0] + 0.3:
		back.append(b)
		b -= unit
	back.reverse()
	return out + back + [end]


## What sounds between two beats. For each pitch class: how much of it there is,
## 0 to 1 (w), whether it is more than a note that passes by (clear), and for how
## much of the time it is the lowest one held (low). under is how much of the
## time something is lower than the bass, and tune says that it is one voice alone.
static func _hear(near: Array, a: float, z: float) -> Dictionary:
	var w := PackedFloat32Array()
	w.resize(12)
	var struck := PackedInt32Array()
	struck.resize(12)
	var least := 999.0
	var first := 55  # the lowest at the start, if it is a low one
	var bass := {}
	var held := []
	var voices := 0  # that sound together at some point, less one
	var until := -1.0
	for n in near:
		if n.b >= z - 0.05:
			break
		var over: float = minf(n.b + n.d, z) - maxf(n.b, a)
		if over <= 0.05:
			continue
		var passing: bool = n.b > a + 0.05 and n.d < 0.6 and absf(n.b - roundf(n.b)) > 0.05
		w[n.m % 12] += over / (z - a) * (0.6 if passing else 1.0)
		struck[n.m % 12] += 1 if n.b > a - 0.05 else 0
		var rank: float = n.m + maxf(n.b - a, 0.0) * 2.5  # the bass is low and early
		if rank < least:
			least = rank
			bass = n
		if absf(n.b - a) < 0.05 and n.m < first:
			first = n.m
		voices += 1 if n.b < until - 0.05 else 0
		until = maxf(until, n.b + n.d)
		if over > 0.95:
			held.append(n)
	var clear := range(12).map(func(pc): return w[pc] > 0.55 or struck[pc] >= z - a - 0.1)
	for pc in 12:
		w[pc] = sqrt(minf(w[pc], 1.0))
	var low := PackedFloat32Array()
	low.resize(12)
	var under := 0.0
	var at := a + 0.25
	var step := (z - a) / roundf((z - a) * 2.0)
	while held and at < z:
		var least_m := 200
		for n in held:
			if n.b <= at and n.b + n.d > at:
				least_m = mini(least_m, n.m)
		if least_m < 200:
			low[least_m % 12] += step / (z - a)
			if least_m < bass.m:
				under += step / (z - a)
		at += step
	return {"w": w, "first": first % 12 if first < 55 else -1, "clear": clear, "low": low, "under": under, "bass": bass.m % 12 if bass else -1, "deep": least < DEEP, "tune": voices == 0 and least > HIGH,
		"struck": bass and absf(bass.b - a) < 0.05, "early": bass and bass.b < a + 1.05}


## How well each chord explains what is heard: chord -> about 0 to 1.
## A chord is its root and the place of its kind in DEGREES.
static func _fits(heard: Dictionary) -> Dictionary:
	var w: PackedFloat32Array = heard.w
	var total := 0.0
	for v in w:
		total += v
	var out := {}
	if total < 0.3 or heard.tune:
		return out
	var kinds := DEGREES.keys()
	for root in 12:
		if w[root] < HEARD:
			continue
		for k in kinds.size():
			var kind: String = kinds[k]
			if kind == "root" and not heard.deep:
				continue
			var inside := 0.0
			var fit: float = -RARE[kind] - ASIDE * heard.under
			var has_bass := false
			for d in DEGREES[kind]:
				var pc: int = (root + d[0]) % 12
				inside += w[pc]
				if d[0] in [2, 5, 9] and kind != "dim7":
					if not heard.clear[pc]:  # it passes by in the tune
						fit = -INF
						break
					fit -= ASIDE * heard.low[pc]
				has_bass = has_bass or pc == heard.bass
				if w[pc] < HEARD:
					if d[0] == 7 and kind != "5":
						fit -= 0.1 if DEGREES[kind].size() == 3 else 0.16
					elif d[0] in [3, 4] and kind in ["", "m"]:
						fit -= 0.3
					else:
						fit = -INF
						break
			if fit == -INF or (kind in ["", "m"] and w[(root + 7) % 12] < HEARD and w[(root + (4 if kind == "" else 3)) % 12] < HEARD):
				continue
			fit += inside / total + (0.0 if not heard.early and heard.first != root else 0.16 if heard.bass == root or heard.first == root else 0.04 if has_bass else -0.12)
			if fit > 0.3:
				out[root * kinds.size() + k] = fit
	return out


## The parts as chords with names. The same chord over another bass is only a
## chord of its own when it lasts, so that a bass line on its way to the next
## one is not named step by step.
static func _named(parts: Array, bars: Array, keys: Array) -> Array:
	var kinds := DEGREES.keys()
	var runs := []  # the same chord without a break, as [chord, end, [bass, from, to]...]
	for p in parts:
		if runs and runs[-1][0] == p[2] and p[0] - runs[-1][1] < 2.0:
			var last: Array = runs[-1][-1]
			if last[0] == p[3]:
				last[2] = p[1]
			else:
				runs[-1].append([p[3], p[0], p[1]])
			runs[-1][1] = p[1]
		else:
			runs.append([p[2], p[1], [p[3], p[0], p[1]]])
	var out := []
	for r in runs:
		var root: int = r[0] / kinds.size()
		var kind: String = kinds[r[0] % kinds.size()]
		var basses: Array = r.slice(2)
		while basses.size() > 1:
			var least := 0
			for k in basses.size():
				if basses[k][2] - basses[k][1] < basses[least][2] - basses[least][1] + 0.01:
					least = k
			if basses[least][2] - basses[least][1] > _bar_length(bars, basses[least][1]) / 2.0 + 0.01:
				break
			# The shortest goes to its neighbor, the one before if there is one.
			var gone: Array = basses.pop_at(least)
			var to: int = maxi(least - 1, 0)
			basses[to][1] = minf(basses[to][1], gone[1])
			basses[to][2] = maxf(basses[to][2], gone[2])
			if to + 1 < basses.size() and basses[to][0] == basses[to + 1][0]:
				basses[to][2] = basses.pop_at(to + 1)[2]
		for b in basses:
			out.append([root, kind, b[0], b[1], b[2]])
	# Where the third is left out, it is the one that the root has elsewhere.
	var thirds := {}
	for c in out:
		var minor: bool = DEGREES[c[1]].any(func(d): return d[0] == 3)
		if minor or DEGREES[c[1]].any(func(d): return d[0] == 4):
			thirds[c[0]] = thirds.get(c[0], 0.0) + (c[4] - c[3]) * (1 if minor else -1)
	return out.map(func(c): return _chord(c[0], c[1], c[2], c[3], c[4], Arranger._key_at(keys, c[3]), thirds))


static func _bar_length(bars: Array, b: float) -> float:
	var i := bars.bsearch_custom(b + 0.01, func(bar, at): return bar[0] < at) - 1
	return bars[maxi(i, 0)][1]


## {b, end, name, tones, root, bass, bare}. bare says that the root is all that
## is written. What chord it stands for is a guess, so its name is in brackets.
static func _chord(root: int, kind: String, bass: int, b: float, end: float, fifths: int, thirds: Dictionary) -> Dictionary:
	var bare := kind == "root"
	if bare or kind == "5":
		var step := posmod(root - fifths * 7, 12)
		if thirds.has(root):
			kind = "m" if thirds[root] > 0.0 else ""
		elif bare and step == 11:  # the leading note carries the chord of the fifth
			root = posmod(root - 4, 12)
			kind = ""
		else:
			kind = IN_KEY.get(step, "")
	var label := key_name(root, fifths) + kind
	if bass != root:
		label += "/" + key_name(bass, fifths)
	return {"b": b, "end": end, "name": "(%s)" % label if bare else label, "root": root, "bass": bass, "bare": bare,
		"tones": DEGREES[kind].map(func(d): return (root + d[0]) % 12)}


## A white key by its own letter, as everywhere in the game, a black key as the key signature has it.
static func key_name(pc: int, fifths: int) -> String:
	return Theory.note_name(pc, fifths if Theory.is_black(pc) else 0)
