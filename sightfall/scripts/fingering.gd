class_name Fingering
## Works out which finger plays which key, for each hand by itself: the way
## through the whole song that asks the least of the hand. What is hard for a
## hand follows the model of Parncutt, Sloboda, Clarke, Raekallio and Desain
## (1997): stretches, fingers too close together, passing the thumb, thumb and
## little finger on black keys, the weak fourth finger. Chords and held notes
## are weighed with the same spans. Where a sheet has numbers of its own, they win.

## Keys between two fingers of the right hand, in half steps: the least that is
## possible, comfortable and relaxed, then the most that is relaxed, comfortable
## and possible. Below nothing, the thumb passes under or a finger over it.
const SPANS := {
	12: [-5, -3, 1, 5, 8, 10], 13: [-4, -2, 3, 7, 10, 12], 14: [-3, -1, 5, 9, 12, 14], 15: [-1, 1, 7, 10, 13, 15],
	23: [1, 1, 1, 2, 3, 5], 24: [1, 1, 3, 4, 5, 7], 25: [2, 2, 5, 6, 8, 10],
	34: [1, 1, 1, 2, 2, 4], 35: [1, 1, 3, 4, 5, 7], 45: [1, 1, 1, 2, 3, 5],
}
const REACH := 24  # wider steps cost no more than this one
const TOGETHER := 0.03  # seconds within which notes are one chord
const HOLD := 0.09  # a note that goes on for longer than this under the next is held
const WIDEST := 14  # half steps that a hand holds at once
const REST := [0.0, 2.0, 4.0, 5.5, 7.0]  # where the fingers lie when the hand is at rest
# The weights, chosen so that scales, chords, exercises and tunes come out as in
# the books: see dev/fingertune.gd.
const CLOSE := 0.5  # for every half step that two fingers are closer than at rest
const WIDE := 0.3  # or further apart
const PASS := 3.0  # the thumb passes
const SAME := 16.0  # one finger for two keys in a row
const CHANGE := 6.0  # two fingers for one key in a row
const LIFT := 12.0  # no step costs more than to lift the hand
const THREE_FOUR := 0.3
const WEAK := [0.0, 0.0, 0.0, 0.7, 0.7]  # to use a finger at all, for a single note
const WEAK_IN_CHORD := [0.0, 0.0, 0.0, 8.0, 0.2]
const WEAK_IN_THIRD := [0.0, 0.0, 0.0, 0.7, 0.2]  # two keys without the thumb
const THUMB_ON_BLACK := 8.0
const BESIDE_WHITE := 8.0  # thumb or little finger on black, with a white key next
const GRIP := 8.0  # stretches inside a chord
const INTO_CHORD := 7.0  # steps between a chord and a single note
const CHORDS := 2.2  # and between two chords
const SWAP := 5.0  # another finger for a key that both have
const HOP := 6.0  # a finger takes another key, although the keys of one chord lie inside the other
const FREE := 0.4  # half steps that a hand turns without moving
const MOVE := 0.75  # for every half step that it moves
const PRINTED := 60.0  # what it costs to use another finger than the sheet says
const HOPELESS := 40.0  # a hold that is so much worse than the best is not looked at

static var _pairs := PackedFloat32Array()  # [finger][next finger][half steps + REACH][black, next black]
static var _spans := PackedFloat32Array()  # [finger][a finger after it][half steps + REACH], inside a chord
static var _hands: Array = []  # by number of keys: the fingers that may take them, lowest key first


## Gives the notes of a chart their fingers as "f", from 1, the thumb, to 5.
## Notes that a hand cannot take have none.
static func add(notes: Array) -> void:
	if _pairs.is_empty():
		_prepare()
	for h in 2:
		_finger(notes.filter(func(n): return n.h == h), h)


static func _prepare() -> void:
	for count in 6:
		var ways := []
		for bits in 32:
			var used := range(5).filter(func(i): return bits & (1 << i))
			if used.size() == count:
				ways.append(used)
		_hands.append(ways)
	_pairs.resize(5 * 5 * (2 * REACH + 1) * 4)
	_spans.resize(5 * 5 * (2 * REACH + 1))
	for a in 5:
		for b in 5:
			for d in range(-REACH, REACH + 1):
				if a < b:
					_spans[(a * 5 + b) * (2 * REACH + 1) + d + REACH] = _stretch(a, b, d)
				for c in 4:
					_pairs[_at(a, b, d, c)] = _pair(a, b, d, c & 2 != 0, c & 1 != 0)


static func _at(a: int, b: int, d: int, colors: int) -> int:
	return ((a * 5 + b) * (2 * REACH + 1) + clampi(d, -REACH, REACH) + REACH) * 4 + colors


## How far a distance is from what two fingers like.
static func _stretch(a: int, b: int, d: int) -> float:
	var s: Array = SPANS[(a + 1) * 10 + b + 1]
	var thumb := 1.0 if a == 0 else 2.0
	var cost := 0.0
	cost += maxf(0, s[2] - d) * thumb * CLOSE + maxf(0, d - s[3]) * thumb * WIDE
	cost += 2.0 * (maxf(0, s[1] - d) + maxf(0, d - s[4]))
	cost += 10.0 * (maxf(0, s[0] - d) + maxf(0, d - s[5]))
	return cost


## What it costs to go from one key to another, d half steps up for the right hand.
static func _pair(a: int, b: int, d: int, black: bool, next_black: bool) -> float:
	if a == b:
		return 0.0 if d == 0 else SAME + absi(d) * 0.3
	if d == 0:
		return CHANGE
	var cost := _stretch(a, b, d) if a < b else _stretch(b, a, -d)
	if mini(a, b) == 0 and (d < 0) == (a < b):  # the thumb passes
		cost += PASS + (1.0 if black == next_black else 3.0 if (black if a == 0 else next_black) else 0.0)
	for f in [[a, black, next_black], [b, next_black, black]]:
		if f[1] and not f[2] and f[0] in [0, 4]:
			cost += BESIDE_WHITE
	if mini(a, b) == 2 and maxi(a, b) == 3:
		cost += THREE_FOUR
		if (next_black and not black) if b == 3 else (black and not next_black):
			cost += 1.0
	return minf(cost, LIFT)


## The cheapest way through all moments of one hand.
static func _finger(notes: Array, hand: int) -> void:
	var moments := _moments(notes, hand)
	var costs := PackedFloat32Array([0.0])
	var from: Array = []
	for i in moments.size():
		var now: Dictionary = moments[i]
		var before: Dictionary = moments[i - 1] if i else {}
		var next := PackedFloat32Array()
		var back := PackedInt32Array()
		for w in now.ways.size():
			var way: Array = now.ways[w]
			var best := INF
			var by := 0
			for v in costs.size():
				if costs[v] >= best:
					continue
				var cost := costs[v] + (_step(before, before.ways[v], before.places[v], now, way, now.places[w]) if i else 0.0)
				if cost < best:
					best = cost
					by = v
			next.append(best + now.own[w])
			back.append(by)
		costs = next
		from.append(back)
	var at := 0
	for v in costs.size():
		if costs[v] < costs[at]:
			at = v
	for i in range(moments.size() - 1, -1, -1):
		var m: Dictionary = moments[i]
		for k in m.notes.size():
			if m.new[k]:
				m.notes[k]["f"] = m.ways[at][k] + 1
		at = from[i][at]


## What is down at every moment at which something is struck. Keys count from
## the thumb's side, so that the left hand is a right hand in a mirror.
static func _moments(notes: Array, hand: int) -> Array:
	var out := []
	var side := 1 if hand == 0 else -1
	var i := 0
	var down := []
	while i < notes.size():
		var t: float = notes[i].t
		var struck := []
		while i < notes.size() and notes[i].t < t + TOGETHER:
			struck.append(notes[i])
			i += 1
		if struck.size() > 5:  # the outer ones, and the game's advice ends there
			struck.sort_custom(func(a, b): return a.m < b.m)
			struck = struck.slice(0, 5) if hand else struck.slice(-5)
		var held := down.filter(func(n): return n.t + n.d > t + HOLD and struck.all(func(s): return s.m != n.m))
		held.sort_custom(func(a, b): return a.t > b.t)
		var all := struck.duplicate()
		for n in held:
			var keys := all.map(func(o): return o.m) + [n.m]
			if all.size() < 5 and keys.max() - keys.min() <= WIDEST:
				all.append(n)
		all.sort_custom(func(a, b): return a.m * side < b.m * side)
		var m := {"t": t, "end": struck.map(func(n): return n.t + n.d).max(), "notes": all, "new": all.map(func(n): return n in struck), "keys": all.map(func(n): return n.m * side),
			"black": all.map(func(n): return Theory.is_black(n.m)), "ways": [], "own": PackedFloat32Array(), "places": PackedFloat32Array()}
		var grips := PackedFloat32Array()
		var least := INF
		for way in _hands[all.size()]:
			grips.append(_grip(m, way))
			least = minf(least, grips[-1])
		for w in grips.size():
			if grips[w] > least + HOPELESS:
				continue
			var way: Array = _hands[all.size()][w]
			m.ways.append(way)
			m.own.append(grips[w])
			var place := 0.0
			for k in way.size():
				place += m.keys[k] - REST[way[k]]
			m.places.append(place / way.size())
		out.append(m)
		down = all
	return out


## What it costs to hold these keys with these fingers.
static func _grip(m: Dictionary, way: Array) -> float:
	var cost := 0.0
	var weak: Array = WEAK if way.size() == 1 else WEAK_IN_THIRD if way.size() == 2 and way[0] > 0 else WEAK_IN_CHORD
	for k in way.size():
		var f: int = way[k]
		cost += weak[f]
		if m.black[k] and way.size() == 1:
			cost += [THUMB_ON_BLACK, 0.0, 0.0, 0.0, 0.3 * THUMB_ON_BLACK][f]
		if m.new[k] and m.notes[k].has("say") and m.notes[k].say != f + 1:
			cost += PRINTED
		if k:
			cost += _spans[(way[k - 1] * 5 + f) * (2 * REACH + 1) + mini(m.keys[k] - m.keys[k - 1], REACH) + REACH] * GRIP
	if way.size() > 2:
		cost += _spans[(way[0] * 5 + way[-1]) * (2 * REACH + 1) + mini(m.keys[-1] - m.keys[0], REACH) + REACH]
	return cost


## What it costs to get from one hold to the next.
static func _step(a: Dictionary, was: Array, place: float, b: Dictionary, way: Array, next: float) -> float:
	var cost := 0.0
	var single := true
	for k in way.size():
		var key: int = b.keys[k]
		var f: int = way[k]
		if not b.new[k]:  # held on: the same finger stays
			single = false
			var i: int = a.keys.find(key)
			if i >= 0 and was[i] != f:
				cost += 12.0
	if single and way.size() == 1 and was.size() == 1:
		cost += _pairs[_at(was[0], way[0], b.keys[0] - a.keys[0], (2 if a.black[0] else 0) + (1 if b.black[0] else 0))]
	else:
		var sum := 0.0
		var count := 0
		var inside: bool = (a.keys[0] < b.keys[0] and b.keys[-1] < a.keys[-1]) or (b.keys[0] < a.keys[0] and a.keys[-1] < b.keys[-1])
		for k in way.size():
			if not b.new[k]:
				continue
			for i in was.size():
				if inside and was[i] == way[k] and a.keys[i] != b.keys[k]:
					cost += HOP
				sum += minf(_pairs[_at(was[i], way[k], b.keys[k] - a.keys[i], 0)], 12.0)  # a chord brings the hand among the black keys as a whole
				count += 1
				if a.keys[i] == b.keys[k] and was[i] != way[k]:
					cost += SWAP
		cost += sum / maxi(count, 1) * (INTO_CHORD if mini(was.size(), way.size()) == 1 else CHORDS)
	cost += maxf(0.0, absf(next - place) - FREE) * MOVE
	# With time to move, the hand may move.
	var rest: float = b.t - a.end
	return cost * clampf(1.0 - rest * 0.8, 0.3, 1.0)


## Where the hands lie: the fingers for the keys that come next, for as long as
## each finger stays on one key, and for those that are held. Returns {midi: {"f",
## "h", "next"}}, where next says that nothing else comes before.
static func ahead(notes: Array, first: int, now: float, until: float, down: Dictionary) -> Dictionary:
	var out := {}
	var held := []
	var on := {}  # hand and finger -> key
	var done := [false, false]
	var soonest := INF
	var i := first
	while i < notes.size() and notes[i].t <= until and not (done[0] and done[1]):
		var t: float = notes[i].t
		var struck := [[], []]
		while i < notes.size() and notes[i].t < t + TOGETHER:
			var n: Dictionary = notes[i]
			if n.has("f") and n.state == Judge.PENDING:
				struck[n.h].append(n)
			elif n.has("f") and n.state == Judge.HIT and n.t + n.d > now and down.has(n.m):
				held.append(n)
			i += 1
		for h in 2:
			if done[h] or struck[h].is_empty():
				continue
			if struck[h].any(func(n): return on.get(h * 10 + n.f, n.m) != n.m or (out.has(n.m) and (out[n.m].f != n.f or out[n.m].h != h))):
				done[h] = true
				continue
			soonest = minf(soonest, t)
			for n in struck[h]:
				on[h * 10 + n.f] = n.m
				if not out.has(n.m):
					out[n.m] = {"f": n.f, "h": h, "next": t < soonest + TOGETHER}
	for n in held:
		if not out.has(n.m) and not on.has(n.h * 10 + n.f):
			out[n.m] = {"f": n.f, "h": n.h, "next": false}
	return out
