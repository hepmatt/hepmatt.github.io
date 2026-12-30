class_name Section
## A few bars of a song over and over, for practice. Before every time around
## comes a count, which also gives the hands time to go back.

const BREATH := 1.8  # seconds that the count takes at least
const MOST_NOTES := 2500
const TIMES := [10, 40]


## The chart of a whole song without what comes before a bar.
static func begin_at(chart: Dictionary, bar: int) -> Dictionary:
	var out := chart.duplicate()
	for k in ["notes", "rest"]:
		out[k] = chart[k].filter(func(n): return n.t > chart.bars[bar].t - 0.01)
	return out


## The chart of a whole song, cut down to the bars from the one index to the
## other. now runs from -gap. Every time around lasts span and then gap, and
## together they are its period. from_t is where the bars begin in the song.
static func cut(chart: Dictionary, from: int, to: int) -> Dictionary:
	var sheet: Dictionary = chart.sheet
	var bars: Array = sheet.bars
	from = clampi(from, 0, bars.size() - 1)
	to = clampi(to, from, bars.size() - 1)
	var first: Array = bars[from]
	var b0: float = first[0]
	var b1: float = bars[to][0] + bars[to][1]
	var t0 := Arranger.seconds(sheet.tempo, b0)
	var span := Arranger.seconds(sheet.tempo, b1) - t0
	var bpm: float = sheet.tempo[0][2]
	for t in sheet.tempo:
		if t[0] <= b0 + 0.001:
			bpm = t[2]
	var bar_seconds: float = first[2] * 60.0 / bpm
	var count := maxi(1, ceili(BREATH / bar_seconds - 0.01))
	var gap := count * bar_seconds
	var turn: float = b1 - b0 + count * first[2]  # a period, in beats
	var inside := func(n): return n.b > b0 - 0.01 and n.b < b1 - 0.01
	var notes: Array = chart.notes.filter(inside)
	var rest: Array = chart.rest.filter(inside)
	var times := clampi(MOST_NOTES / maxi(notes.size(), 1), TIMES[0], TIMES[1])
	var out := {"notes": [], "rest": [], "chords": [], "bars": [], "fold": chart.fold, "times": times, "gap": gap, "span": span, "period": span + gap, "from_t": t0,
		"length": times * (span + gap) - gap, "ticks": [], "sheet": {"bars": [], "keys": [], "tempo": [], "swing": sheet.swing}}
	for k in times:
		var b := k * turn
		var t := k * out.period as float
		for part in [[notes, out.notes], [rest, out.rest]]:
			for n in part[0]:
				var c: Dictionary = n.duplicate()
				c.t += t - t0
				c.b += b - b0
				# Nothing is held over into the count.
				c.d = minf(c.d, t + span - c.t)
				c.v = minf(c.v, b1 - n.b)
				c.hold = minf(c.get("hold", c.d), t + span + 0.3 - c.t)
				part[1].append(c)
		for c in chart.chords:
			if c.end > t0 + 0.01 and c.t < t0 + span - 0.01:
				var part: Dictionary = c.duplicate()
				part.t = maxf(c.t, t0) + t - t0
				part.end = minf(c.end, t0 + span) + t - t0
				out.chords.append(part)
		for i in range(from, to + 1):
			out.bars.append({"t": chart.bars[i].t + t - t0, "n": chart.bars[i].n})
			out.sheet.bars.append([bars[i][0] + b - b0] + bars[i].slice(1))
		for i in count:
			out.bars.append({"t": t + span + i * bar_seconds, "n": 0})
			out.sheet.bars.append([b + b1 - b0 + i * first[2], first[2], first[2], first[3], 0])
		out.sheet.keys.append([b, _key_at(sheet.keys, b0)])
		for key in sheet.keys:
			if key[0] > b0 + 0.01 and key[0] < b1 - 0.01:
				out.sheet.keys.append([key[0] + b - b0, key[1]])
		out.sheet.tempo.append([b, t, bpm])
		for e in sheet.tempo:
			if e[0] > b0 + 0.001 and e[0] < b1 - 0.001:
				out.sheet.tempo.append([e[0] + b - b0, e[1] + t - t0, e[2]])
		out.sheet.tempo.append([b + b1 - b0, t + span, bpm])
		var beats := roundi(count * first[2] / first[3])
		for i in beats:
			out.ticks.append({"t": t - gap + i * gap / beats, "left": beats - i, "first": i % maxi(1, beats / count) == 0})
	return out


static func _key_at(keys: Array, b: float) -> int:
	var f := 0
	for k in keys:
		if k[0] <= b + 0.01:
			f = int(k[1])
	return f


## Whether it is counting. What is pressed then is no mistake, but for a moment
## at both ends, where it still belongs to a note.
static func counting(chart: Dictionary, t: float, reach := 0.0) -> bool:
	var at := within(chart, t)
	return at >= chart.span + reach and at < chart.period - reach


## How far into its time around t is. The bit more keeps the first beat from
## counting as the end of the time before.
static func within(chart: Dictionary, t: float) -> float:
	return fposmod(t + 0.001, chart.period) - 0.001


## How one time around went: {hit, of, wrong}.
static func result(chart: Dictionary, notes: Array, wrong_at: Array, turn: int) -> Dictionary:
	var from: float = turn * chart.period - chart.gap / 2
	var to: float = from + chart.period
	var mine := notes.filter(func(n): return n.t >= from and n.t < to)
	return {"hit": mine.filter(func(n): return n.state == Judge.HIT).size(), "of": mine.size(),
		"wrong": wrong_at.filter(func(t): return t >= from and t < to).size()}


static func is_clean(r: Dictionary) -> bool:
	return r.hit == r.of and r.wrong == 0


## "Bar 5" or "Bars 5 to 8".
static func title(bars: Array, from: int, to: int) -> String:
	var a := int(bars[from].n)
	var b := int(bars[to].n)
	return "Bar %d" % a if from == to else "Bars %d to %d" % [a, b]


## The click of the count, higher on the first beat of a bar.
static func click(high: bool) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = 44100
	var data := PackedByteArray()
	data.resize(44100 / 10 * 2)
	var pitch := 1760.0 if high else 1174.7
	for i in data.size() / 2:
		var t := i / 44100.0
		var a := exp(-t * 70.0) * minf(1.0, i / 40.0)
		data.encode_s16(i * 2, int(15000 * a * (sin(TAU * pitch * t) + 0.35 * sin(TAU * pitch * 2.76 * t))))
	s.data = data
	return s
