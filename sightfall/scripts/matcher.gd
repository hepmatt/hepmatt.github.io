class_name Matcher
extends RefCounted
## Finds a song in a recording by listening, so that nobody has to tap. It
## works on its own thread: start it, watch progress, and take the result.
##
## First it compares the harmony: which of the twelve notes sound at a time in
## the recording, and which should by the sheet. The best way through both of
## them together (dynamic time warping) says about when each bar comes. Then it
## compares the attacks: where notes begin, the sound jumps, and most of all it
## jumps at the pitch of those notes. That places the bars to within a few
## hundredths of a second, and tells one sixteenth from the next. It does so in
## two ways, for music that keeps a tempo and for music that is played freely,
## and takes the one that meets more attacks.

const EAR := 3  # raise this when it hears better, to have songs tried again that it could not find
const FINE_EAR := 2  # and this one to have those lined up again that it did find
const RATE := 5512.0  # enough to hear the notes that carry a harmony
const LONG := 2048  # samples for the harmony, about a third of a second
const SHORT := 256  # samples for the attacks
const MIDDLE := 512  # and for the attacks note by note
const HOP := 0.1  # seconds between two looks at the harmony
const FINE := 0.01  # and at the attacks
const LOW := 60.0
const HIGH := 2100.0
const COARSE := 4  # looks taken together the first time
const WAY := 20  # how far the second time may stray from the first
const BEND := [0.3, 0.08]  # what it costs to go faster or slower for a moment, the first time and the second
const SKIP := 0.03  # to leave out a look at the start or end of the recording
const CUT := 0.3  # to leave out one at the start or end of the sheet, and to leave out both at once
const REST := 0.3  # a rest in the sheet fits everything about so well
const FAR := 1e9
const GRID := 0.5  # seconds between the points of the curve of time
const STIFF := [1.0, 10.0]  # for free playing, more or less so
const STEADIER := [10.0, 1000.0]  # and for music with a tempo, up to a band that plays to a click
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
const PITCH := 0.6  # and one at the pitch of the notes
const BASS := 1.2  # and one of the bass, which tells a beat from what comes between
const DEEP := 8  # samples made into one for the bass
const DEEP_BELL := 64
const NARROW := 256  # of those for the attacks of the bass
const LOWEST := 55  # notes under this are the bass
const APART := 3  # ticks before and after an attack that are compared for that
const LOUDEST := 6.0  # as much as such an attack can count, next to the middle one
const TONE := 25.0  # and a second in the right harmony
const TAPPED := 0.12  # seconds by which people miss when they tap
const TRUST := 4.0  # the most that a tap far from everything can say against it
const TIE := 1.03
const JOLT := 1.2  # a speed so far from the ones around it is odd
const CLEAR := 8.0  # seconds to each side that say whether the notes are in the right place
const AWAY := 100  # ticks to each side where the notes are tried as well
const CERTAIN := 0.85  # how well they have to fit there, next to the best place a little earlier or later
const MOST := 900.0  # seconds of a recording that are looked at
const BLOCK := 64  # looks done in one piece of work
const EDGE := 60  # looks of silence around the attacks
const SURE := 0.74  # it is the song if every other key fits worse than this
const LIKELY := 0.93  # or somewhat worse, and the notes of the sheet are
const STRUCK := 2.6  # struck so much more than notes at any time,
const IN_KEY := 1.45  # or so much more than those of any other key
const LARGELY := 0.5  # for as much of the sheet

var progress := 0.0
var result := {}  # empty until it is done

var _thread := Thread.new()
var _stop := false
var _chunks: Array = []
var _thin := 1  # samples made into one
var _rate := RATE
var _sound := PackedFloat32Array()
var _attack := PackedFloat32Array()  # how much the sound jumps at every fine look
var _jump := PackedFloat32Array()  # and each of the twelve notes at every tick
var _thump := PackedFloat32Array()  # the same in the low octaves only
var _begins := PackedFloat64Array()  # when notes begin in the sheet
var _weights := PackedFloat64Array()  # how much these count
var _notes: Array[PackedInt32Array] = []  # and which of the twelve they are, as the recording has them
var _low := PackedInt32Array()  # which one is the bass, or -1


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
	# The sheet is stretched to be as long as the recording between its silent
	# ends, and also taken at its own tempo. The recording may be in another
	# key, so the first time all twelve are tried, and then the best few.
	var sound := _level(_every(_soften(heard.notes, 2 * COARSE), COARSE))
	var keys := range(12)
	var hop := 0.0
	var key := 0
	var next := FAR
	var cost := FAR
	var rough := []
	for h in [clampf(length / (heard.last + 1 - heard.first), HOP * 0.45, HOP * 2.2), HOP]:
		var sheet := _level(_every(_soften(_written(notes, length, h), 2 * COARSE), COARSE))
		var ways := []
		ways.resize(keys.size())
		_share(keys.size(), func(i: int): ways[i] = _path(sheet, sound, keys[i]), 0.5 if hop == 0.0 else 0.6)
		if _stop:
			return {}
		var order := range(keys.size())
		order.sort_custom(func(a, b): return ways[a].cost < ways[b].cost)
		if ways[order[0]].cost < cost:
			cost = ways[order[0]].cost
			next = ways[order[1]].cost
			rough = ways[order[0]].path
			key = keys[order[0]]
			hop = h
		keys = order.slice(0, 4).map(func(i): return keys[i])
	var written := _written(notes, length, hop)
	var path: Array = _path(_level(written), _level(heard.notes), key, rough).path
	progress = 0.65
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
	_attack = _attacks(int(seconds / FINE))
	_jump = _jumps(int(seconds / TICK), heard.tune, _sound, _rate, MIDDLE, 75.0, HIGH, APART, LOUDEST)
	_thump = _jumps(int(seconds / TICK), heard.tune, _deepened(), _rate / DEEP, NARROW, 38.0, 240.0, APART + 1, LOUDEST + 2.0)
	if _stop:
		return {}
	# Which part of the sheet the recording holds.
	var begin: float = rough[0].x * COARSE * hop
	var end: float = rough[-1].x * COARSE * hop
	if begin < 4.0:
		begin = 0.0
	if end >= length - 4.0:
		end = length
	var starts := {}
	var lows := {}
	for n in notes:
		var t := snappedf(n[0], 0.001)
		if t >= begin - 0.3 and t <= end:
			var p := posmod(int(n[2]) + key, 12)
			if not starts.has(t):
				starts[t] = PackedInt32Array()
			if not p in starts[t]:
				starts[t].append(p)
			if n[2] < LOWEST:
				lows[t] = mini(lows.get(t, LOWEST), int(n[2]))
	_begins = PackedFloat64Array(starts.keys())
	_begins.sort()
	if _begins.size() < 8:
		return {"sure": false}  # A corner of the sheet that has hardly a note is not the song.
	for t in _begins:
		_notes.append(starts[t])
		_weights.append(sqrt(minf(starts[t].size(), 3)))
		_low.append(posmod(lows[t] + key, 12) if lows.has(t) else -1)
	# Played freely, more or less so.
	var tries := []
	tries.resize(STIFF.size())
	_share(STIFF.size(), func(i: int): tries[i] = _settle(_curve(at, to, say, length, STIFF[i], 0.15), PASSES, STIFF[i], length), 0.8)
	if _stop:
		return {}
	# With a tempo.
	at.clear()
	to.clear()
	for p in rough:
		at.append(p.x * COARSE * hop)
		to.append(p.y * COARSE * HOP)
	# Taps that would have the song played at half or twice its speed were
	# not made on every beat.
	if hands.size() > 1:
		var middle := _middle(at, to, [], length)
		var by: float = (hands[-1].y - hands[0].y) / maxf(_on(middle, hands[-1].x) - _on(middle, hands[0].x), 0.001)
		if by < 0.65 or by > 1.5:
			hands = []
	var steps := _track(_middle(at, to, hands, length), begin, end, _level(_soften(written, 3)), hop, _level(_soften(heard.notes, 3)), key, hands)
	if _stop:
		return {}
	if steps:
		var ones := PackedFloat64Array()
		ones.resize(steps.size())
		ones.fill(1.0)
		var on := PackedFloat64Array(range(steps.size()).map(func(i): return (int(begin / STEP) + i) * STEP))
		var more := [{}, {}]
		_share(2, func(i: int): more[i] = _settle(_curve(on, steps, ones, length, STEADIER[i], 0.1), CLOSE, STEADIER[i], length), 0.98)
		if _stop:
			return {}
		tries += more
	progress = 1.0
	# The right one meets the most attacks. Close to a tie the free way is
	# right: with a tempo to keep to, the other one would do much better.
	# A band that plays to a click is best held to it.
	var best: Dictionary = tries[0]
	for o in tries:
		if o.hits > best.hits * (TIE if best == tries[0] else 1.0):
			best = o
	if best != tries[0] and tries[-1].hits * TIE > best.hits:
		best = tries[-1]
	var struck := _struck(best.curve)
	return {
		"seconds": PackedFloat64Array(Array(times).map(func(t): return _on(best.curve, t))),
		"audio": seconds,
		# A few chords that come again and again fit nearly as well in another
		# key. Then it counts whether the very notes are struck.
		"sure": cost < next * SURE or (struck.x > STRUCK and (cost < next * LIKELY or (struck.x > struck.y * IN_KEY and end - begin > length * LARGELY))),
		"key": key if key < 7 else key - 12,  # half steps the recording lies above the sheet
		"tune": heard.tune,  # and what is left of a half step
		"begin": begin,  # where the recording comes in, in the written music
		"end": end,  # and where it stops
		"doubt": _doubt(best.curve, begin, end) if best != tries[0] else [],
		"curve": best.curve,
		"fit": [cost, next, tries.find(best), tries.map(func(o): return snappedf(o.hits, 0.01)), struck],  # to look into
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
func _spectra(sound: PackedFloat32Array, rate: float, size: int, hop: float, first: int, count: int, low: int, high: int, table: Dictionary) -> PackedFloat32Array:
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
	var total := sound.size()
	for look in range(0, count, 2):
		var a := int((first + look) * hop * rate) - size / 2
		var b := int((first + look + 1) * hop * rate) - size / 2
		for i in size:
			var w := bell[i]
			var to := turn[i]
			re[to] = sound[a + i] * w if a + i >= 0 and a + i < total else 0.0
			im[to] = sound[b + i] * w if b + i >= 0 and b + i < total else 0.0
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
			spectra[b] = _spectra(_sound, _rate, LONG, HOP, b * BLOCK, mini(BLOCK, looks - b * BLOCK), low, high, table)
			turns[b] = _out_of_tune(spectra[b], bins, low), 0.4)
	if _stop:
		return {"first": 0, "last": 0}
	var sum := Vector2.ZERO
	for t in turns:
		sum += t
	var tune := sum.angle() / TAU
	var fold := _fold(_rate, LONG, low, high, tune)
	var parts := []
	parts.resize(blocks)
	_share(blocks, func(b: int): parts[b] = _folded(spectra[b], fold), 0.45)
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


## Every bin goes to its note, the less the farther it lies from the middle.
func _fold(rate: float, size: int, low: int, high: int, tune: float) -> Dictionary:
	var out := {"note": PackedInt32Array(), "share": PackedFloat32Array()}
	for k in range(low, high):
		var m := 69.0 + 12.0 * log(k * rate / size / 440.0) / log(2.0) - tune
		out.note.append(posmod(roundi(m), 12))
		out.share.append(pow(cos(PI * (m - roundf(m))), 2))
	return out


static func _folded(from: PackedFloat32Array, fold: Dictionary) -> PackedFloat32Array:
	var note: PackedInt32Array = fold.note
	var share: PackedFloat32Array = fold.share
	var bins := note.size()
	var out := PackedFloat32Array()
	out.resize(from.size() / bins * 12)
	for l in from.size() / bins:
		for k in bins:
			out[l * 12 + note[k]] += from[l * bins + k] * share[k]
	return out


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
		var s := _spectra(_sound, _rate, SHORT, FINE, b * BLOCK - 1, count + 2, 3, 3 + bins, table)
		var out := PackedFloat32Array()
		for l in count:
			var sum := 0.0
			for k in range(l * bins, (l + 1) * bins):
				var d := s[k + 2 * bins] - s[k]
				if d > 0.0:
					sum += d
			out.append(sum)
		parts[b] = out, 0.7)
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


## How much each of the twelve notes jumps at every tick, next to the middle,
## when only what sounds between two pitches counts.
func _jumps(ticks: int, tune: float, sound: PackedFloat32Array, rate: float, size: int, from: float, to: float, apart: int, most: float) -> PackedFloat32Array:
	var low := ceili(from * size / rate)
	var high := floori(to * size / rate) + 1
	var table := _table(size)
	var fold := _fold(rate, size, low, high, tune)
	var blocks := ceili(ticks / float(BLOCK))
	var parts := []
	parts.resize(blocks)
	_share(blocks, func(b: int):
		if not _stop:
			parts[b] = _folded(_spectra(sound, rate, size, TICK, b * BLOCK, mini(BLOCK, ticks - b * BLOCK), low, high, table), fold), 0.72)
	var notes := PackedFloat32Array()
	for p in parts:
		if p:
			notes.append_array(p)
	var out := PackedFloat32Array()
	out.resize(notes.size())
	var mean := 0.000001
	for i in range(apart * 12, notes.size() - apart * 12):
		out[i] = maxf(0.0, notes[i + apart * 12] - notes[i - apart * 12])
		mean += out[i] / notes.size()
	for i in out.size():
		out[i] = minf(out[i] / mean, most)
	return out


## The sound without anything high, at a rate that is enough for the bass.
func _deepened() -> PackedFloat32Array:
	var bell := PackedFloat32Array()
	var all := 0.0
	for i in DEEP_BELL:
		var x := i - (DEEP_BELL - 1) / 2.0
		bell.append(sin(TAU * 250.0 / _rate * x) / x * (0.5 - 0.5 * cos(TAU * (i + 0.5) / DEEP_BELL)))
		all += bell[i]
	var blocks := ceili(_sound.size() / float(DEEP * 4096))
	var parts := []
	parts.resize(blocks)
	_share(blocks, func(b: int):
		var out := PackedFloat32Array()
		for k in range(b * 4096, mini((b + 1) * 4096, _sound.size() / DEEP)):
			var sum := 0.0
			var from := k * DEEP - DEEP_BELL / 2
			for i in range(maxi(0, -from), mini(DEEP_BELL, _sound.size() - from)):
				sum += _sound[from + i] * bell[i]
			out.append(sum / all)
		parts[b] = out, 0.73)
	var out := PackedFloat32Array()
	for p in parts:
		if p:
			out.append_array(p)
	return out


## The same for some of the notes together, from one tick on. More than 0 is
## more than usual.
func _jumps_of(notes: PackedInt32Array, from: int, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var by := 1.0 / notes.size()
	for t in range(maxi(from, 0), mini(from + count, _jump.size() / 12)):
		var sum := -1.0
		for p in notes:
			sum += _jump[t * 12 + p] * by
		out[t - from] = sum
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
	var start := 0
	if rough:
		wide = 2 * WAY + 1
		start = rough[0].x * COARSE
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
	var bend: float = BEND[1 if rough else 0]
	var ends := FAR
	var end := Vector2i(n - 1, 0)
	for i in range(start, n):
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
		var rest := sheet.slice(i * 12, i * 12 + 12).count(0.0) == 12
		var first := from[i]
		for j in range(maxi(0, first), mini(m, first + wide)):
			var o := j * 12
			var cost := 1.0 - (w0 * sound[o] + w1 * sound[o + 1] + w2 * sound[o + 2] + w3 * sound[o + 3] + w4 * sound[o + 4] + w5 * sound[o + 5]
				+ w6 * sound[o + 6] + w7 * sound[o + 7] + w8 * sound[o + 8] + w9 * sound[o + 9] + w10 * sound[o + 10] + w11 * sound[o + 11])
			if rest:
				cost = REST
			costs[j] = cost
			if i == start:
				now[j + 2] = cost + (0.0 if rough else SKIP * j)
				ways[i * wide + j - first] = 3
				continue
			var best := one[j + 1] + cost
			var way := 0
			if not rough and cost + SKIP * j + CUT * (i + mini(i, j)) < best:
				best = cost + SKIP * j + CUT * (i + mini(i, j))  # the recording begins there
				way = 3
			var fast := one[j] + cost + bend
			if fast < best:
				best = fast
				way = 1
			if j > 0:
				var slow := two[j + 1] + gone[j] + cost + bend
				if slow < best:
					best = slow
					way = 2
			now[j + 2] = best
			ways[i * wide + j - first] = way
		if not rough:
			for j in m:
				var all := now[j + 2] + SKIP * (m - 1 - j) + CUT * (n - 1 - i + mini(n - 1 - i, m - 1 - j))
				if all < ends:
					ends = all
					end = Vector2i(i, j)
		two = one
		one = now
		gone = costs
	if rough:
		for j in m:
			if one[j + 2] < ends:
				ends = one[j + 2]
				end = Vector2i(n - 1, j)
	var path: Array = [end]
	var at := end
	while at.x > start and at.y > 0 and ways[at.x * wide + at.y - from[at.x]] < 3:
		at -= [Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 1)][ways[at.x * wide + at.y - from[at.x]]]
		at = at.max(Vector2i(start, 0))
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
func _track(middle: PackedFloat64Array, begin: float, end: float, sheet: PackedFloat32Array, hop: float, sound: PackedFloat32Array, key: int, hands: Array) -> PackedFloat64Array:
	var head := int(begin / STEP)
	var count := int(end / STEP)
	var wide := 2 * REACH + 1
	var lengths := []
	for k in range(head, count):
		lengths.append(_on(middle, (k + 1) * STEP) - _on(middle, k * STEP))
	lengths.sort()
	var usual: float = maxf(lengths[lengths.size() / 2] / TICK, 8.0)
	var speeds := PackedInt32Array([int(usual * SPEEDS[0])])
	while speeds[-1] < usual * SPEEDS[1]:
		speeds.append(maxi(speeds[-1] + 1, roundi(speeds[-1] * FASTER)))
	var many := speeds.size()
	var hits := _ticks(_attack)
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
	var i := _begins.bsearch(head * STEP - 0.000001)
	for k in range(head, count):
		if _stop:
			return PackedFloat64Array()
		var here := bases[k]
		var due := PackedFloat32Array()  # when notes begin in this step
		var worth := []  # and what it is worth if they do so at a tick
		while i < _begins.size() and _begins[i] < (k + 1) * STEP - 0.000001:
			due.append(_begins[i] / STEP - k)
			worth.append(_worth(i, here, wide + speeds[-1] + 1, hits))
			i += 1
		var said := hands.filter(func(h): return h.x >= k * STEP - 0.000001 and h.x < (k + 1) * STEP - 0.000001)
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
				after[j] = _step(j, speeds, from, here, next, first, per, due, worth, like, said.map(func(h): return Vector2(h.x / STEP - k, h.y)), take)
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
	for k in range(count - 1, head - 1, -1):
		var turn: int = ways[k - head][j][at] - TURN
		at = bases[k + 1] + at - speeds[j] - bases[k]
		j += turn
		out.append((bases[k] + at) * TICK)
	out.reverse()
	return out


## What it is worth if the notes that begin together at one time in the sheet
## begin at a tick, for so many ticks from one on.
func _worth(i: int, from: int, count: int, hits: PackedFloat32Array) -> PackedFloat32Array:
	var out := _jumps_of(_notes[i], from, count)
	for t in count:
		var o := from + t + EDGE
		out[t] = _weights[i] * (out[t] * PITCH + (hits[o] * STRIKE if o >= 0 and o < hits.size() else 0.0))
	if _low[i] >= 0:
		for t in range(maxi(from, 0), mini(from + count, _thump.size() / 12)):
			out[t - from] += (_thump[t * 12 + _low[i]] - 1.0) * BASS
	return out


## One step at one speed, from every tick: the best sum before it, at this
## speed or close to it, and what the step itself is worth.
static func _step(j: int, speeds: PackedInt32Array, sums: Array, here: int, next: int, first: int, per: int, due: PackedFloat32Array, worth: Array, like: Array, said: Array, take: PackedByteArray) -> PackedFloat32Array:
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
		var o := roundi(due[n] * speed)
		var line: PackedFloat32Array = worth[n]
		for t in range(from, to):
			most[t] += line[o + t]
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
func _settle(curve: PackedFloat64Array, passes: Array, stiff: float, length: float) -> Dictionary:
	for p in passes:
		var r := roundi(p[0] / FINE)
		var lines := []
		for i in _begins.size():
			lines.append(_strikes(i, roundi(_on(curve, _begins[i]) / FINE) - r, 2 * r + 1))
		var x := PackedFloat64Array()
		var y := PackedFloat64Array()
		var w := PackedFloat64Array()
		var t := 0.0
		while t < length:
			var near := _nearest(t, p[1], lines)
			x.append(t)
			y.append(_on(curve, t) + near.x)
			w.append(near.y * 0.3)
			t += 1.0
		curve = _curve(x, y, w, length, stiff * 0.3, 0.05)
	var sum := 0.0
	var all := 0.0
	for i in _begins.size():
		var line := _strikes(i, roundi(_on(curve, _begins[i]) / FINE) - 1, 3)
		sum += _weights[i] * maxf(line[1], maxf(line[0], line[2]))
		if _low[i] >= 0:
			sum += _thump[clampi(roundi(_on(curve, _begins[i]) / TICK), 0, _thump.size() / 12 - 1) * 12 + _low[i]] * BASS * 0.5
		all += _weights[i]
	return {"curve": curve, "hits": sum / all}


## How well the notes that begin together at one time in the sheet would begin
## at every fine look from one on.
func _strikes(i: int, from: int, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var by := TICK / FINE
	var first := floori(from / by)
	var own := _jumps_of(_notes[i], first, ceili(count / by) + 2)
	for k in count:
		var o := from + k + EDGE
		var on := (from + k) / by - first
		out[k] = (_attack[o] if o >= 0 and o < _attack.size() else 0.0) + PITCH * maxf(0.0, 1.0 + lerpf(own[int(on)], own[int(on) + 1], on - int(on)))
	return out


## How far the notes around a time have to move to meet the attacks, and how
## clear that is.
func _nearest(t: float, seconds: float, lines: Array) -> Vector2:
	var sums := PackedFloat32Array()
	sums.resize(lines[0].size())
	var r := sums.size() / 2
	var i := _begins.bsearch(t - seconds)
	while i < _begins.size() and _begins[i] < t + seconds:
		var w := _weights[i] * (1.0 - absf(_begins[i] - t) / seconds)
		var line: PackedFloat32Array = lines[i]
		for k in 2 * r + 1:
			sums[k] += line[k] * w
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
func _doubt(curve: PackedFloat64Array, begin: float, end: float) -> Array:
	var speeds := PackedFloat64Array()
	var t := begin + 2.0
	while t < end - 2.0:
		speeds.append((_on(curve, t + 2.0) - _on(curve, t - 2.0)) / 4.0)
		t += 1.0
	var lines := []
	var hits := _ticks(_attack)
	for i in _begins.size():
		lines.append(_worth(i, roundi(_on(curve, _begins[i]) / TICK) - AWAY, 2 * AWAY + 1, hits))
	var clear := PackedFloat64Array()
	for i in speeds.size():
		clear.append(_clear(maxf(begin, begin + i + 2.0 - CLEAR), begin + i + 2.0 + CLEAR, lines))
	var out := []
	for i in speeds.size():
		var near := speeds.slice(maxi(0, i - 20), i + 21)
		near.sort()
		var by := speeds[i] / near[near.size() / 2]
		if by > JOLT or by < 1.0 / JOLT or clear[i] < CERTAIN:
			if out and begin + i <= out[-1][1]:
				out[-1][1] = begin + i + 4.0
			else:
				out.append([begin + i, begin + i + 4.0])
	return out


## How much the notes of the sheet begin where the way puts them, and how much
## notes in the best of the other keys would, had the sheet been in that one.
func _struck(curve: PackedFloat64Array) -> Vector2:
	var sums := PackedFloat64Array()
	sums.resize(12)
	var all := 0
	for i in _begins.size():
		var t := roundi(_on(curve, _begins[i]) / TICK)
		if t < 1 or (t + 2) * 12 > _jump.size():
			continue
		for p in _notes[i]:
			all += 1
			for k in 12:
				var q := (p + k) % 12
				sums[k] += maxf(_jump[t * 12 + q], maxf(_jump[t * 12 - 12 + q], _jump[t * 12 + 12 + q]))
	var others := Array(sums.slice(1))
	return Vector2(sums[0], others.max()) / maxi(all, 1)


## How well the notes of a stretch meet their attacks where they are, next to
## where they would meet them best a little earlier or later.
func _clear(from: float, to: float, lines: Array) -> float:
	var sums := PackedFloat32Array()
	sums.resize(2 * AWAY + 1)
	var first := _begins.bsearch(from)
	var i := first
	while i < _begins.size() and _begins[i] < to:
		var line: PackedFloat32Array = lines[i]
		for k in sums.size():
			sums[k] += line[k]
		i += 1
	if i - first < 8:
		return 1.0  # Hardly a note to be wrong about.
	var mean := 0.0
	var here := -FAR
	var there := -FAR
	for k in sums.size():
		mean += sums[k] / sums.size()
		if absi(k - AWAY) <= 2:
			here = maxf(here, sums[k])
		elif absi(k - AWAY) > 5:
			there = maxf(there, sums[k])
	return (here - mean) / maxf(there - mean, 0.000001)
