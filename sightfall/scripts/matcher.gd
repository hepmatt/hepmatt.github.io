class_name Matcher
extends RefCounted
## Finds a song in a recording by listening, so that nobody has to tap. It
## works on its own thread: start it, watch progress, and take the result.
##
## First it compares the harmony: which of the twelve notes sound at a time in
## the recording, and which should by the sheet. The best way through both of
## them together (dynamic time warping) says about when each bar comes. Then it
## compares the attacks: where notes begin, the sound jumps, and that places
## the bars to within a few hundredths of a second. It does so in two ways, for
## music that keeps a tempo and for music that is played freely, and takes the
## one that meets more attacks.

const EAR := 2  # raise this when it hears better, to have old songs lined up again
const RATE := 5512.0  # enough to hear the notes that carry a harmony
const LONG := 2048  # samples for the harmony, about a third of a second
const SHORT := 256  # samples for the attacks
const HOP := 0.1  # seconds between two looks at the harmony
const FINE := 0.01  # and at the attacks
const LOW := 60.0
const HIGH := 2100.0
const COARSE := 4  # looks taken together the first time
const WAY := 20  # how far the second time may stray from the first
const BEND := 0.08  # what it costs to go faster or slower for a moment
const SKIP := 0.03  # to leave out a look at the start or end of the recording
const CUT := 0.3  # to leave out one at the end of the sheet
const FAR := 1e9
const GRID := 0.5  # seconds between the points of the curve of time
const STIFF := [1.0, 10.0, 100.0, 1000.0]  # from free playing to a steady band
const PASSES := [[0.2, 4.0], [0.1, 3.0], [0.06, 2.0]]  # how far to look for the attacks, and how many seconds agree on it
const CLOSE := [[0.06, 3.0], [0.04, 2.0]]  # when it is almost there
const STEP := 1.0  # seconds of the sheet that keep one speed
const TICK := 0.02  # seconds between the times a step may begin
const REACH := 225  # ticks it may lie away from what the harmony says
const FASTER := 1.02  # from one speed to the next
const SPEEDS := [0.7, 1.6]  # the quickest and the slowest, next to the middle one
const TURN := 2  # speeds it may change by from step to step
const STEADY := 0.6  # what the change to the next speed costs, and four times that for the one after
const STRIKE := 1.5  # what a met attack is worth
const TONE := 25.0  # and a second in the right harmony
const TAPPED := 0.12  # seconds by which people miss when they tap
const TRUST := 4.0  # the most that a tap far from everything can say against it
const TIE := 1.05
const JOLT := 1.2  # a speed so far from the ones around it is odd
const CLEAR := [8.0, 3.0, 4.5, 0.7]  # seconds to each side, and how far the attacks of the notes have to stand out there: between these, by the middle of the song
const MOST := 900.0  # seconds of a recording that are looked at
const BLOCK := 64  # looks done in one piece of work
const EDGE := 60  # looks of silence around the attacks
const SURE := 0.93  # the next best key must fit worse than this

var progress := 0.0
var result := {}  # empty until it is done

var _thread := Thread.new()
var _stop := false
var _chunks: Array = []
var _thin := 1  # samples made into one
var _rate := RATE
var _sound := PackedFloat32Array()


## Begins to look for the notes of a chart. The result holds taps for these
## places, whether it is sure, and what else it noticed. Taps made by hand
## show the way.
func start(stream: AudioStream, chart: Dictionary, places: Array, tapped: Array = []) -> void:
	var times := PackedFloat64Array(places.map(func(p): return Recording.time_of(chart, p)))
	var hands := tapped.map(func(p): return Vector2(Recording.time_of(chart, p[0]), p[1]))
	var notes: Array = chart.notes.map(func(n): return [n.t, maxf(n.d, 0.05), n.m])
	_thread.start(_work.bind(stream, notes, float(chart.length), places, times, hands))


func stop() -> void:
	_stop = true
	if _thread.is_started():
		_thread.wait_to_finish()


func _work(stream: AudioStream, notes: Array, length: float, places: Array, times: PackedFloat64Array, hands: Array) -> void:
	var found := _find(stream, notes, length, times, hands)
	_chunks.clear()
	_sound.clear()
	if not _stop:
		if found.has("seconds"):
			var inside := range(places.size()).filter(func(i): return found.seconds[i] >= 0.0 and found.seconds[i] < found.audio)
			found["taps"] = inside.map(func(i): return [places[i], snappedf(found.seconds[i], 0.001)])
		result = found


## Does something for every number below count, on all processors at once.
func _share(count: int, what: Callable, upto: float) -> void:
	if _stop or count < 1:
		return
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(what, count, -1, true))
	progress = upto


# --- The whole way ----------------------------------------------------------

func _find(stream: AudioStream, notes: Array, length: float, times: PackedFloat64Array, hands: Array = []) -> Dictionary:
	_listen(stream)
	var seconds := _sound.size() / _rate
	if _stop or notes.is_empty() or length < 4.0 or seconds < 4.0:
		return {"sure": false}
	var heard := _harmony(int(seconds / HOP))
	if _stop or heard.first >= heard.last:
		return {"sure": false}
	# The sheet gets as many looks as the recording between its silent ends.
	var hop := clampf(length / (heard.last + 1 - heard.first), HOP * 0.45, HOP * 2.2)
	var written := _written(notes, length, hop)
	var sheet := _level(_every(_soften(written, 2 * COARSE), COARSE))
	var sound := _level(_every(_soften(heard.notes, 2 * COARSE), COARSE))
	# The recording may be in another key, so all twelve are tried.
	var keys := []
	keys.resize(12)
	_share(12, func(k: int): keys[k] = _path(sheet, sound, k), 0.7)
	if _stop:
		return {}
	var key := 0
	for k in 12:
		if keys[k].cost < keys[key].cost:
			key = k
	var next := FAR
	for k in 12:
		if k != key:
			next = minf(next, keys[k].cost)
	var path: Array = _path(_level(written), _level(heard.notes), key, keys[key].path).path
	progress = 0.75
	# The path tells the time where the harmony changes, but not while it stays.
	var at := PackedFloat64Array()
	var to := PackedFloat64Array()
	var say := PackedFloat64Array()
	var calm := _level(_soften(written, 3))
	for p in path:
		at.append(p.x * hop)
		to.append(p.y * HOP - 0.03)
		var same := 1.0
		if p.x >= 3 and p.x < calm.size() / 12 - 3:
			same = 0.0
			for q in 12:
				same += calm[(p.x - 3) * 12 + q] * calm[(p.x + 3) * 12 + q]
		say.append(clampf(1.0 - same, 0.0, 1.0) + 0.01)
	var attacks := _attacks(int(seconds / FINE))
	if _stop:
		return {}
	var starts := {}
	for n in notes:
		var t := snappedf(n[0], 0.001)
		starts[t] = starts.get(t, 0) + 1
	var begins := PackedFloat64Array(starts.keys())
	begins.sort()
	var weights := PackedFloat64Array()
	for t in begins:
		weights.append(sqrt(minf(starts[t], 3)))
	var end: float = path[-1].x * hop
	if end >= length - 4.0:
		end = length
	# Played freely, more or less so.
	var tries := []
	tries.resize(STIFF.size())
	_share(STIFF.size(), func(i: int): tries[i] = _settle(_curve(at, to, say, length, STIFF[i], 0.15), PASSES, STIFF[i], begins, weights, attacks, length), 0.85)
	if _stop:
		return {}
	# With a tempo.
	var steps := _track(_middle(at, to, hands, length), end, written, hop, heard.notes, key, begins, weights, attacks, hands)
	if _stop:
		return {}
	if steps:
		var ones := PackedFloat64Array()
		ones.resize(steps.size())
		ones.fill(1.0)
		var on := PackedFloat64Array(range(steps.size()).map(func(i): return i * STEP))
		tries.append(_settle(_curve(on, steps, ones, length, 10.0, 0.1), CLOSE, 10.0, begins, weights, attacks, length))
	progress = 1.0
	# The right one meets the most attacks. Close to a tie the free way is
	# right: with a tempo to keep to, the other one would do much better.
	var best: Dictionary = tries[0]
	for o in tries:
		if o.hits > best.hits * (TIE if best == tries[0] else 1.0):
			best = o
	var stiff: float = (STIFF + [10.0])[tries.find(best)]
	return {
		"seconds": PackedFloat64Array(Array(times).map(func(t): return _on(best.curve, t))),
		"audio": seconds,
		"sure": keys[key].cost < next * SURE,
		"key": key if key < 7 else key - 12,  # half steps the recording lies above the sheet
		"tune": heard.tune,  # and what is left of a half step
		"end": end,  # where the recording stops, in the written music
		"doubt": _doubt(best.curve, begins, weights, attacks, end) if stiff >= 10.0 else [],
		"curve": 1, "clear": seen,
		"fit": [keys[key].cost, next, best.hits, tries.find(best), tries.map(func(o): return snappedf(o.hits, 0.01))],
	}


# --- Listening --------------------------------------------------------------

## Plays the recording into memory, as one voice and at a low rate.
func _listen(stream: AudioStream) -> void:
	var rate := AudioServer.get_mix_rate()
	_thin = maxi(1, roundi(rate / RATE))
	_rate = rate / _thin
	var play := stream.instantiate_playback()
	play.start()
	var size := _thin * 8192
	while play.is_playing() and _chunks.size() * size < MOST * rate and not _stop:
		var some: PackedVector2Array = play.mix_audio(1.0, size)
		if some.is_empty():
			break
		_chunks.append(some)
	progress = 0.05
	var parts := []
	parts.resize(_chunks.size())
	var bell := PackedFloat32Array()  # takes out what the low rate can't hold
	for i in range(-2 * _thin + 1, 2 * _thin):
		bell.append((0.5 + 0.5 * cos(PI * i / (2.0 * _thin))) / (4.0 * _thin))
	_share(_chunks.size(), func(c: int): parts[c] = _thinned(c, bell), 0.15)
	_chunks.clear()
	for p in parts:
		if p:
			_sound.append_array(p)


func _thinned(c: int, bell: PackedFloat32Array) -> PackedFloat32Array:
	var edge := 2 * _thin
	var here: PackedVector2Array = _chunks[c]
	var x := PackedVector2Array()
	if c > 0:
		x = _chunks[c - 1].slice(-edge)
	else:
		x.resize(edge)
	x.append_array(here)
	if c + 1 < _chunks.size():
		x.append_array(_chunks[c + 1].slice(0, edge))
	x.resize(here.size() + 2 * edge)
	var out := PackedFloat32Array()
	out.resize(here.size() / _thin)
	for k in out.size():
		var from := k * _thin + 1
		var sum := Vector2.ZERO
		for i in bell.size():
			sum += x[from + i] * bell[i]
		out[k] = sum.x + sum.y
	return out


## How loud each pitch is at every look, as logarithms, from one bin to
## another. Two looks go through one Fourier transform.
func _spectra(size: int, hop: float, first: int, count: int, low: int, high: int, table: Dictionary) -> PackedFloat32Array:
	var bins := high - low
	var out := PackedFloat32Array()
	out.resize(count * bins)
	var re := PackedFloat32Array()
	var im := PackedFloat32Array()
	re.resize(size)
	im.resize(size)
	var bell: PackedFloat32Array = table.bell
	var turn: PackedInt32Array = table.turn
	var cosine: PackedFloat32Array = table.cosine
	var sine: PackedFloat32Array = table.sine
	var total := _sound.size()
	for look in range(0, count, 2):
		var a := int((first + look) * hop * _rate) - size / 2
		var b := int((first + look + 1) * hop * _rate) - size / 2
		for i in size:
			var w := bell[i]
			var to := turn[i]
			re[to] = _sound[a + i] * w if a + i >= 0 and a + i < total else 0.0
			im[to] = _sound[b + i] * w if b + i >= 0 and b + i < total else 0.0
		var half := 1
		while half < size:
			var step := size / (2 * half)
			for j in half:
				var c := cosine[j * step]
				var s := sine[j * step]
				for p in range(j, size, 2 * half):
					var q := p + half
					var x := re[q] * c + im[q] * s
					var y := im[q] * c - re[q] * s
					re[q] = re[p] - x
					im[q] = im[p] - y
					re[p] += x
					im[p] += y
			half *= 2
		var row := look * bins
		for k in range(low, high):
			var m := size - k
			var x1 := re[k] + re[m]
			var y1 := im[k] - im[m]
			out[row + k - low] = log(1.0 + sqrt(x1 * x1 + y1 * y1) * 80.0 / size)
			if look + 1 < count:
				var x2 := im[k] + im[m]
				var y2 := re[k] - re[m]
				out[row + bins + k - low] = log(1.0 + sqrt(x2 * x2 + y2 * y2) * 80.0 / size)
	return out


static func _table(size: int) -> Dictionary:
	var out := {"bell": PackedFloat32Array(), "turn": PackedInt32Array(), "cosine": PackedFloat32Array(), "sine": PackedFloat32Array()}
	var bits := roundi(log(size) / log(2))
	for i in size:
		out.bell.append(0.5 - 0.5 * cos(TAU * i / (size - 1)))
		var r := 0
		for b in bits:
			if i & (1 << b):
				r |= 1 << (bits - 1 - b)
		out.turn.append(r)
	for i in size / 2:
		out.cosine.append(cos(TAU * i / size))
		out.sine.append(sin(TAU * i / size))
	return out


## The twelve notes at every look, how far the recording is out of tune, and
## the first and last look that are not silent.
func _harmony(looks: int) -> Dictionary:
	var low := ceili(LOW * LONG / _rate)
	var high := floori(HIGH * LONG / _rate) + 1
	var bins := high - low
	var table := _table(LONG)
	var spectra := []
	var turns := []
	var blocks := ceili(looks / float(BLOCK))
	spectra.resize(blocks)
	turns.resize(blocks)
	_share(blocks, func(b: int):
		if not _stop:
			spectra[b] = _spectra(LONG, HOP, b * BLOCK, mini(BLOCK, looks - b * BLOCK), low, high, table)
			turns[b] = _out_of_tune(spectra[b], bins, low), 0.4)
	if _stop:
		return {"first": 0, "last": 0}
	var sum := Vector2.ZERO
	for t in turns:
		sum += t
	var tune := sum.angle() / TAU
	# Every bin goes to its note, the less the farther it lies from the middle.
	var note := PackedInt32Array()
	var share := PackedFloat32Array()
	for k in range(low, high):
		var m := 69.0 + 12.0 * log(k * _rate / LONG / 440.0) / log(2.0) - tune
		note.append(posmod(roundi(m), 12))
		share.append(pow(cos(PI * (m - roundf(m))), 2))
	var parts := []
	parts.resize(blocks)
	_share(blocks, func(b: int):
		var from: PackedFloat32Array = spectra[b]
		var out := PackedFloat32Array()
		out.resize(from.size() / bins * 12)
		for l in from.size() / bins:
			for k in bins:
				out[l * 12 + note[k]] += from[l * bins + k] * share[k]
		parts[b] = out, 0.45)
	var notes := PackedFloat32Array()
	for p in parts:
		notes.append_array(p)
	var loud := PackedFloat32Array()
	for l in looks:
		var all := 0.0
		for p in 12:
			all += notes[l * 12 + p]
		loud.append(all)
	var order := loud.duplicate()
	order.sort()
	var least := maxf(0.15 * order[looks * 9 / 10], 0.001)
	var first := 0
	var last := looks - 1
	while first < last and loud[first] <= least:
		first += 1
	while first < last and loud[last] <= least:
		last -= 1
	return {"notes": notes, "tune": tune, "first": first, "last": last}


## Adds up where the peaks lie between two notes, as angles.
func _out_of_tune(spectra: PackedFloat32Array, bins: int, low: int) -> Vector2:
	var sum := Vector2.ZERO
	var from := maxi(1, ceili(200.0 * LONG / _rate) - low)
	for row in range(0, spectra.size(), bins):
		for k in range(row + from, row + bins - 1):
			var c := spectra[k]
			var a := spectra[k - 1]
			var b := spectra[k + 1]
			if c > a and c >= b:
				var bin := k - row + low + 0.5 * (a - b) / (a - 2.0 * c + b)
				sum += Vector2.from_angle(TAU * 12.0 * log(bin * _rate / LONG / 440.0) / log(2.0)) * c
	return sum


## How much the sound jumps at every fine look, compared with around it.
func _attacks(looks: int) -> PackedFloat32Array:
	var table := _table(SHORT)
	var blocks := ceili(looks / float(BLOCK))
	var parts := []
	parts.resize(blocks)
	var bins := SHORT / 2 - 3
	_share(blocks, func(b: int):
		if _stop:
			return
		var count := mini(BLOCK, looks - b * BLOCK)
		var s := _spectra(SHORT, FINE, b * BLOCK - 1, count + 2, 3, 3 + bins, table)
		var out := PackedFloat32Array()
		for l in count:
			var sum := 0.0
			for k in range(l * bins, (l + 1) * bins):
				var d := s[k + 2 * bins] - s[k]
				if d > 0.0:
					sum += d
			out.append(sum)
		parts[b] = out, 0.95)
	var jump := PackedFloat32Array()
	for p in parts:
		if p:
			jump.append_array(p)
	var mean := 0.0
	for v in jump:
		mean += v / jump.size()
	var out := PackedFloat32Array()
	out.resize(jump.size() + 2 * EDGE)
	var near := 0.0
	for i in jump.size() + 25:
		near += jump[i] if i < jump.size() else 0.0
		near -= jump[i - 51] if i >= 51 else 0.0
		if i >= 25:
			var level := near / 51.0
			out[EDGE + i - 25] = maxf(0.0, jump[i - 25] - level) / (level + 0.1 * mean + 0.001)
	return out


# --- The sheet, and tables of twelve notes ----------------------------------

static func _written(notes: Array, length: float, hop: float) -> PackedFloat32Array:
	var looks := int(length / hop) + 1
	var out := PackedFloat32Array()
	out.resize(looks * 12)
	for n in notes:
		var from := roundi(n[0] / hop)
		for l in range(from, mini(looks, maxi(from + 1, roundi((n[0] + n[1]) / hop)))):
			var loud := 0.4 + 0.6 * exp((from - l) * hop / 0.5)
			# A string sounds its fifth and its third as well.
			for o in [[0, 1.0], [7, 0.25], [4, 0.1]]:
				out[l * 12 + posmod(n[2] + o[0], 12)] += loud * o[1]
	for i in out.size():
		out[i] = log(1.0 + 3.0 * out[i])
	return out


static func _soften(from: PackedFloat32Array, looks: int) -> PackedFloat32Array:
	var bell := PackedFloat32Array()
	var all := 0.0
	for i in looks:
		bell.append(0.5 - 0.5 * cos(TAU * (i + 1) / (looks + 1)))
		all += bell[i]
	var out := PackedFloat32Array()
	out.resize(from.size())
	for i in from.size():
		var sum := 0.0
		for k in looks:
			var j := i + (k - looks / 2) * 12
			if j >= 0 and j < from.size():
				sum += from[j] * bell[k]
		out[i] = sum / all
	return out


static func _every(from: PackedFloat32Array, looks: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, from.size(), looks * 12):
		out.append_array(from.slice(i, i + 12))
	return out


## Makes all looks equally loud, so that only the mixture counts.
static func _level(from: PackedFloat32Array) -> PackedFloat32Array:
	var out := from.duplicate()
	for i in range(0, out.size(), 12):
		var sum := 0.0
		for p in range(i, i + 12):
			sum += out[p] * out[p]
		var by := 1.0 / sqrt(sum) if sum > 1e-12 else 0.0
		for p in range(i, i + 12):
			out[p] *= by
	return out


# --- The best way through both ----------------------------------------------

## Pairs of looks (sheet, recording) that go together, with the sheet moved up
## by so many half steps, and what it costs. Steps go one look on in both, or
## two in one of them. With a rough path it stays near that.
func _path(sheet: PackedFloat32Array, sound: PackedFloat32Array, key: int, rough: Array = []) -> Dictionary:
	var n := sheet.size() / 12
	var m := sound.size() / 12
	var from := PackedInt32Array()
	var wide := m
	if rough:
		wide = 2 * WAY + 1
		var i := 0
		if rough[-1].x * COARSE < n - COARSE - 1:
			n = rough[-1].x * COARSE + 1  # the recording ends there
		for row in n:
			while i < rough.size() - 2 and rough[i + 1].x * COARSE <= row:
				i += 1
			var a: Vector2i = rough[i]
			var b: Vector2i = rough[mini(i + 1, rough.size() - 1)]
			var on := float(a.y * COARSE + row - a.x * COARSE)
			if b.x > a.x and row <= b.x * COARSE:
				on = lerpf(a.y, b.y, (row / float(COARSE) - a.x) / (b.x - a.x)) * COARSE
			from.append(roundi(on) - WAY)
	else:
		from.resize(n)
	var ways := PackedByteArray()
	ways.resize(n * wide)
	var blank := PackedFloat32Array()
	blank.resize(m + 2)
	blank.fill(FAR)
	var two := blank  # the sums two rows back, with two columns in front
	var one := blank
	var gone := PackedFloat32Array()  # the costs of the row before
	gone.resize(m)
	gone.fill(FAR)
	var ends := FAR
	var end := Vector2i(n - 1, 0)
	for i in n:
		if _stop:
			return {"cost": FAR, "path": [Vector2i.ZERO]}
		var now := blank.duplicate()
		var costs := gone.duplicate()
		costs.fill(FAR)
		var w := PackedFloat32Array()
		for p in 12:
			w.append(sheet[i * 12 + posmod(p - key, 12)])
		var w0 := w[0]; var w1 := w[1]; var w2 := w[2]; var w3 := w[3]; var w4 := w[4]; var w5 := w[5]
		var w6 := w[6]; var w7 := w[7]; var w8 := w[8]; var w9 := w[9]; var w10 := w[10]; var w11 := w[11]
		var first := from[i]
		for j in range(maxi(0, first), mini(m, first + wide)):
			var o := j * 12
			var cost := 1.0 - (w0 * sound[o] + w1 * sound[o + 1] + w2 * sound[o + 2] + w3 * sound[o + 3] + w4 * sound[o + 4] + w5 * sound[o + 5]
				+ w6 * sound[o + 6] + w7 * sound[o + 7] + w8 * sound[o + 8] + w9 * sound[o + 9] + w10 * sound[o + 10] + w11 * sound[o + 11])
			costs[j] = cost
			if i == 0:
				now[j + 2] = cost + (0.0 if rough else SKIP * j)
				continue
			var best := one[j + 1] + cost
			var way := 0
			var fast := one[j] + cost + BEND
			if fast < best:
				best = fast
				way = 1
			if j > 0:
				var slow := two[j + 1] + gone[j] + cost + BEND
				if slow < best:
					best = slow
					way = 2
			now[j + 2] = best
			ways[i * wide + j - first] = way
		if not rough and now[m + 1] + CUT * (n - 1 - i) < ends:
			ends = now[m + 1] + CUT * (n - 1 - i)
			end = Vector2i(i, m - 1)
		two = one
		one = now
		gone = costs
	for j in m:
		var all := one[j + 2] + (0.0 if rough else SKIP * (m - 1 - j))
		if all < ends:
			ends = all
			end = Vector2i(n - 1, j)
	var path: Array = [end]
	var at := end
	while at.x > 0 and at.y > 0:
		at -= [Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 1)][ways[at.x * wide + at.y - from[at.x]]]
		at = at.max(Vector2i.ZERO)
		path.append(at)
	path.reverse()
	return {"cost": ends / n, "path": path}


# --- Music that keeps a tempo -----------------------------------------------

## About where every step of the sheet lies in the recording: what the harmony
## says, and close to a tap made by hand that alone.
static func _middle(at: PackedFloat64Array, to: PackedFloat64Array, hands: Array, length: float) -> PackedFloat64Array:
	var x := PackedFloat64Array()
	var y := PackedFloat64Array()
	for i in at.size():
		if not hands.any(func(h): return absf(h.x - at[i]) < 4.0):
			x.append(at[i])
			y.append(to[i])
	var w := PackedFloat64Array()
	w.resize(x.size())
	w.fill(1.0)
	for h in hands:
		x.append(h.x)
		y.append(h.y)
		w.append(20.0)
	return _curve(x, y, w, length, 300.0, 0.6)


## The best way through place, time and speed at once. Harmony that changes
## rarely, or an attack that is no note of the sheet, can lead the free way
## astray for some bars. Here that would cost a change of speed. Gives the
## second in the recording for every step of the sheet.
func _track(middle: PackedFloat64Array, end: float, written: PackedFloat32Array, hop: float, notes: PackedFloat32Array, key: int, begins: PackedFloat64Array, weights: PackedFloat64Array, attacks: PackedFloat32Array, hands: Array) -> PackedFloat64Array:
	var count := int(end / STEP)
	var wide := 2 * REACH + 1
	var lengths := []
	for k in count:
		lengths.append(_on(middle, (k + 1) * STEP) - _on(middle, k * STEP))
	lengths.sort()
	var usual: float = maxf(lengths[count / 2] / TICK, 8.0)
	var speeds := PackedInt32Array([int(usual * SPEEDS[0])])
	while speeds[-1] < usual * SPEEDS[1]:
		speeds.append(maxi(speeds[-1] + 1, roundi(speeds[-1] * FASTER)))
	var many := speeds.size()
	var hits := _ticks(attacks)
	var sheet := _level(_soften(written, 3))
	var sound := _level(_soften(notes, 3))
	var looks := sound.size() / 12
	var per := roundi(HOP / TICK)
	var bases := PackedInt32Array()  # the first tick at every step
	for k in count + 1:
		bases.append(maxi(-10, roundi(_on(middle, k * STEP) / TICK) - REACH))
	var sums := []
	for j in many:
		var zero := PackedFloat32Array()
		zero.resize(wide)
		sums.append(zero)
	var ways := []
	var i := 0
	for k in count:
		if _stop:
			return PackedFloat64Array()
		var due := PackedFloat32Array()  # the attacks of this step
		var by := PackedFloat32Array()
		while i < begins.size() and begins[i] < (k + 1) * STEP - 0.000001:
			due.append(begins[i] / STEP - k)
			by.append(weights[i] * STRIKE)
			i += 1
		var said := hands.filter(func(h): return h.x >= k * STEP - 0.000001 and h.x < (k + 1) * STEP - 0.000001)
		var here := bases[k]
		var next := bases[k + 1]
		# How well the sheet goes with the sound, early and late in the step.
		var like := []
		var first := floori(here / float(per))
		for part in 2:
			var row := clampi(roundi((k + 0.25 + 0.5 * part) * STEP / hop), 0, sheet.size() / 12 - 1) * 12
			var line := PackedFloat32Array()
			for l in range(first, first + (wide + speeds[-1]) / per + 2):
				var o := clampi(l, 0, looks - 1) * 12
				var sum := 0.0
				for p in 12:
					sum += sheet[row + posmod(p - key, 12)] * sound[o + p]
				line.append(sum * TONE * 0.5)
			like.append(line)
		var after := []
		after.resize(many)
		var way := []
		way.resize(many)
		var from := sums
		var group := func(g: int):
			for j in range(g, many, 8):
				var take := PackedByteArray()
				take.resize(wide)
				after[j] = _step(j, speeds, from, here, next, first, per, due, by, like, hits, said.map(func(h): return Vector2(h.x / STEP - k, h.y)), take)
				way[j] = take
		_share(mini(8, many), group, lerpf(0.85, 0.98, (k + 1.0) / count))
		sums = after
		ways.append(way)
	var best := -FAR
	var j := 0
	var at := 0
	for s in many:
		for t in wide:
			if sums[s][t] > best:
				best = sums[s][t]
				j = s
				at = t
	if best < -FAR / 2.0:
		return PackedFloat64Array()  # No way at any of these speeds.
	var out := PackedFloat64Array([(bases[count] + at) * TICK])
	for k in range(count - 1, -1, -1):
		var turn: int = ways[k][j][at] - TURN
		at = bases[k + 1] + at - speeds[j] - bases[k]
		j += turn
		out.append((bases[k] + at) * TICK)
	out.reverse()
	return out


## One step at one speed, from every tick: the best sum before it, at this
## speed or close to it, and what the step itself is worth.
static func _step(j: int, speeds: PackedInt32Array, sums: Array, here: int, next: int, first: int, per: int, due: PackedFloat32Array, by: PackedFloat32Array, like: Array, hits: PackedFloat32Array, said: Array, take: PackedByteArray) -> PackedFloat32Array:
	var wide := 2 * REACH + 1
	var speed := speeds[j]
	var out := PackedFloat32Array()
	out.resize(wide)
	out.fill(-FAR)
	var from := maxi(0, next - here - speed)
	var to := mini(wide, next - here - speed + wide)
	if from >= to:
		return out
	var most: PackedFloat32Array = sums[j].duplicate()
	take.fill(TURN)
	for turn in range(-TURN, TURN + 1):
		if turn == 0 or j + turn < 0 or j + turn >= speeds.size():
			continue
		var other: PackedFloat32Array = sums[j + turn]
		var cost := STEADY * pow(log(speeds[j + turn] / float(speed)) / log(FASTER), 2)
		for t in range(from, to):
			var v := other[t] - cost
			if v > most[t]:
				most[t] = v
				take[t] = turn + TURN
	for n in due.size():
		var o := here + roundi(due[n] * speed) + EDGE
		var w := by[n]
		for t in range(maxi(from, -o), mini(to, hits.size() - o)):
			most[t] += hits[o + t] * w
	var early: PackedFloat32Array = like[0]
	var late: PackedFloat32Array = like[1]
	var o1 := here + roundi(0.25 * speed) - first * per
	var o2 := here + roundi(0.75 * speed) - first * per
	for t in range(from, to):
		most[t] += early[(o1 + t) / per] + late[(o2 + t) / per]
	for h in said:
		for t in range(from, to):
			most[t] -= minf(pow(((here + t + h.x * speed) * TICK - h.y) / TAPPED, 2) * 0.5, TRUST)
	var on := here + speed - next
	for t in range(from, to):
		out[t + on] = most[t]
	# The ways are kept by where they lead.
	var kept := take.duplicate()
	for t in range(from, to):
		take[t + on] = kept[t]
	return out


## The attacks at every tick, a little spread out, none too loud.
static func _ticks(attacks: PackedFloat32Array) -> PackedFloat32Array:
	var mean := 0.0
	for v in attacks:
		mean += v / (attacks.size() - 2 * EDGE)
	var bell := [0.25 / 3.0, 0.75 / 3.0, 1.0 / 3.0, 0.75 / 3.0, 0.25 / 3.0]
	var by := roundi(TICK / FINE)
	var out := PackedFloat32Array()
	out.resize((attacks.size() - 2 * EDGE) / by + 2 * EDGE)
	for i in range(EDGE, out.size() - EDGE):
		for k in 5:
			out[i] += minf(attacks[(i - EDGE) * by + EDGE + k - 2] / (4.0 * mean + 0.000001), 2.0) * bell[k]
	return out


# --- The curve of time ------------------------------------------------------

## Starts from a rough curve, then listens for the attacks, closer each time.
func _settle(curve: PackedFloat64Array, passes: Array, stiff: float, begins: PackedFloat64Array, weights: PackedFloat64Array, attacks: PackedFloat32Array, length: float) -> Dictionary:
	for p in passes:
		var x := PackedFloat64Array()
		var y := PackedFloat64Array()
		var w := PackedFloat64Array()
		var t := 0.0
		while t < length:
			var near := _nearest(t, p[0], p[1], curve, begins, weights, attacks)
			x.append(t)
			y.append(_on(curve, t) + near.x)
			w.append(near.y * 0.3)
			t += 1.0
		curve = _curve(x, y, w, length, stiff * 0.3, 0.05)
	var sum := 0.0
	var all := 0.0
	for i in begins.size():
		var o := clampi(roundi(_on(curve, begins[i]) / FINE) + EDGE, 1, attacks.size() - 2)
		sum += weights[i] * maxf(attacks[o], maxf(attacks[o - 1], attacks[o + 1]))
		all += weights[i]
	return {"curve": curve, "hits": sum / all}


## How far the notes around a time have to move to meet the attacks, and how
## clear that is.
func _nearest(t: float, reach: float, seconds: float, curve: PackedFloat64Array, begins: PackedFloat64Array, weights: PackedFloat64Array, attacks: PackedFloat32Array) -> Vector2:
	var r := roundi(reach / FINE)
	var sums := PackedFloat32Array()
	sums.resize(2 * r + 1)
	var i := begins.bsearch(t - seconds)
	while i < begins.size() and begins[i] < t + seconds:
		var w := weights[i] * (1.0 - absf(begins[i] - t) / seconds)
		var o := roundi(_on(curve, begins[i]) / FINE) + EDGE - r
		if o >= 0 and o + 2 * r < attacks.size():
			for k in 2 * r + 1:
				sums[k] += attacks[o + k] * w
		i += 1
	var mean := 0.0
	var best := 0.0
	var by := 0.0
	var top := 0.0
	for k in 2 * r + 1:
		var s := 0.5 * sums[k] + 0.25 * (sums[maxi(k - 1, 0)] + sums[mini(k + 1, 2 * r)])
		mean += s / (2 * r + 1)
		var bent := s * (1.0 - 0.3 * pow((k - r) / float(r), 2))
		if bent > best:
			best = bent
			top = s
			by = (k - r) * FINE
	return Vector2(by, maxf(0.0, top / mean - 1.0) if mean > 0.0 else 0.0)


## A curve near the points that bends as little as it can, the less the
## stiffer it is. Points that lie far out lose their say.
static func _curve(x: PackedFloat64Array, y: PackedFloat64Array, w: PackedFloat64Array, length: float, stiff: float, soft: float) -> PackedFloat64Array:
	var n := maxi(3, ceili(length / GRID) + 1)
	var out := PackedFloat64Array()
	for turn in 6:
		var a := PackedFloat64Array()
		a.resize(n)
		var b := a.duplicate()  # beside the diagonal
		var c := a.duplicate()  # and beside that
		var z := a.duplicate()
		a.fill(1e-9)
		for k in range(1, n - 1):
			a[k - 1] += stiff
			a[k] += 4.0 * stiff
			a[k + 1] += stiff
			b[k - 1] -= 2.0 * stiff
			b[k] -= 2.0 * stiff
			c[k - 1] += stiff
		for i in x.size():
			var k := clampi(int(x[i] / GRID), 0, n - 2)
			var f := x[i] / GRID - k
			var q := w[i]
			if out:
				q /= 1.0 + pow((out[k] * (1.0 - f) + out[k + 1] * f - y[i]) / soft, 2)
			a[k] += q * (1.0 - f) * (1.0 - f)
			a[k + 1] += q * f * f
			b[k] += q * f * (1.0 - f)
			z[k] += q * (1.0 - f) * y[i]
			z[k + 1] += q * f * y[i]
		# Solves the five diagonals.
		for i in n:
			if i > 0:
				z[i] -= b[i - 1] * z[i - 1]
				a[i] -= a[i - 1] * b[i - 1] * b[i - 1]
				b[i] -= a[i - 1] * b[i - 1] * c[i - 1]
			if i > 1:
				z[i] -= c[i - 2] * z[i - 2]
				a[i] -= a[i - 2] * c[i - 2] * c[i - 2]
			b[i] /= a[i]
			c[i] /= a[i]
		for i in range(n - 1, -1, -1):
			z[i] = z[i] / a[i] - (b[i] * z[i + 1] if i < n - 1 else 0.0) - (c[i] * z[i + 2] if i < n - 2 else 0.0)
		out = z
	return out


static func _on(curve: PackedFloat64Array, t: float) -> float:
	var k := clampi(int(t / GRID), 0, curve.size() - 2)
	return lerpf(curve[k], curve[k + 1], t / GRID - k)


## Stretches of the sheet, in seconds, where a band that keeps a tempo seems
## to rush or drag, or where few notes meet an attack: the recording leaves
## something out there or plays it again, the sheet was read wrong, or the
## sound is too thick to tell. Someone who plays freely does that all the time.
static var seen := PackedFloat64Array()
static func _doubt(curve: PackedFloat64Array, begins: PackedFloat64Array, weights: PackedFloat64Array, attacks: PackedFloat32Array, end: float) -> Array:
	var speeds := PackedFloat64Array()
	var t := 2.0
	while t < end - 2.0:
		speeds.append((_on(curve, t + 2.0) - _on(curve, t - 2.0)) / 4.0)
		t += 1.0
	var clear := PackedFloat64Array()
	var sums := PackedFloat64Array([0.0])
	for v in attacks:
		sums.append(sums[-1] + v)
	for i in speeds.size():
		clear.append(_clear(maxf(0.0, i + 2.0 - CLEAR[0]), i + 2.0 + CLEAR[0], curve, begins, weights, attacks, sums))
	seen = clear
	var order := clear.duplicate()
	order.sort()
	var least := clampf(order[order.size() / 2] * CLEAR[3], CLEAR[1], CLEAR[2]) if order else 0.0
	var out := []
	for i in speeds.size():
		var near := speeds.slice(maxi(0, i - 20), i + 21)
		near.sort()
		var by := speeds[i] / near[near.size() / 2]
		if by > JOLT or by < 1.0 / JOLT or clear[i] < least:
			if out and i <= out[-1][1]:
				out[-1][1] = i + 4.0
			else:
				out.append([float(i), i + 4.0])
	return out


## How much louder the attacks are where notes begin than anywhere in that
## stretch. Notes in the wrong place meet them only by chance.
static func _clear(from: float, to: float, curve: PackedFloat64Array, begins: PackedFloat64Array, weights: PackedFloat64Array, attacks: PackedFloat32Array, sums: PackedFloat64Array) -> float:
	var met := 0.0
	var all := 0.0
	var i := begins.bsearch(from)
	while i < begins.size() and begins[i] < to:
		var o := clampi(roundi(_on(curve, begins[i]) / FINE) + EDGE, 1, attacks.size() - 2)
		met += weights[i] * maxf(attacks[o], maxf(attacks[o - 1], attacks[o + 1]))
		all += weights[i]
		i += 1
	var a := clampi(roundi(_on(curve, from) / FINE) + EDGE, 0, attacks.size() - 1)
	var b := clampi(roundi(_on(curve, to) / FINE) + EDGE, a + 1, attacks.size())
	return met / all / ((sums[b] - sums[a]) / (b - a) + 0.000001) if all > 0.0 else FAR
