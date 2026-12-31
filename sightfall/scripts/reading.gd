class_name Reading
extends RefCounted
## Playing from the written page: what is asked next, what went wrong and where,
## and which bars the player knows by heart. No drawing and no sound.
##
## At the player's own pace it stays at a note until it is played. In time it
## goes on, and a note that nobody plays is missed.

signal wrong(midi: int, due: Array)
signal bar_changed(bar: int)
signal spare(note: Dictionary)  # a key that the song has there, but that is not asked for

const OUT := 3  # the state of a note outside the chosen bars, beside those of Judge
const BY_HEART := 2  # clean times in a row until a bar counts as known
const STUCK := 2  # wrong keys at one place until help comes
const WORST := 4  # bars at most that are offered for more practice

var judge := Judge.new([])
var own_pace := true
var from := 0
var to := 0
var helped := false  # the keys are shown, so nothing is played by heart
var tries := 0  # wrong keys at the place where the player is
var bars: Array = []  # for every bar {"of", "left", "wrong"}
var streaks: Array  # for every bar, how often in a row it was clean

var _starts := PackedFloat64Array()
var _at := 0.0  # when the last key was pressed
var _known: Array = []  # as it was before this time through


## notes are kept and marked, so that a page which shows them sees it.
## known holds a number for every bar, see streaks, and is changed too.
func _init(chart: Dictionary, notes: Array, first: int, last: int, waits: bool, rate := 1.0, known := []) -> void:
	from = first
	to = last
	own_pace = waits
	streaks = known
	if streaks.size() != chart.bars.size():
		streaks.resize(chart.bars.size())
		streaks.fill(0)
	_known = streaks.map(func(n): return n >= BY_HEART)
	for b in chart.bars:
		_starts.append(b.t)
		bars.append({"of": 0, "left": 0, "wrong": 0})
	for n in notes:
		var bar := bar_at(n.t)
		n.erase("slip")
		n.erase("err")
		n.state = Judge.PENDING if bar >= from and bar <= to else OUT
		if n.state == Judge.PENDING:
			bars[bar].of += 1
			bars[bar].left += 1
	judge.notes = notes
	judge.others = chart.rest
	judge.wait = waits
	judge.rate = rate
	judge.update(-INF)  # goes to the first note that counts
	judge.note_hit.connect(func(n, _q): _done(n))
	judge.note_missed.connect(_done)
	judge.wrong_key.connect(_on_wrong)


func bar_at(t: float) -> int:
	return maxi(0, _starts.bsearch(t + 0.01, false) - 1)


## The bar that the player is in at a time, always one of the chosen ones.
func bar_now(t: float) -> int:
	return clampi(bar_at(judge.next_time() if own_pace and not is_over() else t), from, to)


## The notes that have to be played now, or next.
func due() -> Array:
	var out := []
	var front := judge.next_time()
	for i in range(judge._first, judge.notes.size()):
		var n: Dictionary = judge.notes[i]
		if n.t > front + Judge.TOGETHER:
			break
		if n.state == Judge.PENDING:
			out.append(n)
	return out


func press(midi: int, t: float) -> void:
	if is_over():
		return
	var before := judge.hits() + judge.wrong
	if own_pace:
		t = judge.next_time()
		judge.press(midi, t)
	elif t >= _starts[from] - Judge.WINDOWS[2] * judge.rate:  # before that it counts in
		_at = t
		judge.press(midi, t)
	else:
		return
	if judge.hits() + judge.wrong == before:
		_look_for_spare(midi, t)


## The nearest of the notes that Judge lets pass.
func _look_for_spare(midi: int, t: float) -> void:
	var near := {}
	for n in judge.others:
		if n.m == midi and (near.is_empty() or absf(n.t - t) < absf(near.t - t)):
			near = n
	if near:
		spare.emit(near)


func update(t: float) -> void:
	if not own_pace:
		judge.update(t)


func is_over() -> bool:
	return judge.finished()


## Whether the player needs to be shown the keys.
func is_stuck() -> bool:
	return own_pace and tries >= STUCK


## Whether a bar is one to play without seeing it. It shows itself after a
## mistake, and when it is over.
func is_by_heart(bar: int) -> bool:
	return bar >= from and bar <= to and _known[bar] and bars[bar].wrong == 0 and bars[bar].left > 0


func count_known() -> int:
	return streaks.filter(func(n): return n >= BY_HEART).size()


## How many bars have something to play and could be known.
func count_bars() -> int:
	var filled := {}
	for n in judge.notes:
		filled[bar_at(n.t)] = true
	return filled.size()


## {"of", "right", "wrong", "weak": [first, last] or []}. A note is right that
## was played before any wrong key at its place.
func result() -> Dictionary:
	var out := {"of": 0, "right": 0, "wrong": 0, "weak": []}
	for n in judge.notes:
		if n.state != OUT:
			out.of += 1
			out.right += int(n.state == Judge.HIT and not n.has("slip"))
	var worst := from
	for i in range(from, to + 1):
		out.wrong += bars[i].wrong
		if bars[i].wrong > bars[worst].wrong:
			worst = i
	if bars[worst].wrong > 0:
		var a := worst
		var b := worst
		while b - a + 1 < WORST and b < to and bars[b + 1].wrong > 0:
			b += 1
		while b - a + 1 < WORST and a > from and bars[a - 1].wrong > 0:
			a -= 1
		out.weak = [a, b]
	return out


func _done(n: Dictionary) -> void:
	var i := bar_at(n.t)
	var bar: Dictionary = bars[i]
	tries = 0 if due().is_empty() or due()[0].t > n.t + Judge.TOGETHER else tries
	bar.left -= 1
	if n.state == Judge.MISSED:
		bar.wrong += 1
		streaks[i] = 0
	if bar.left == 0 and bar.wrong == 0 and not helped:
		streaks[i] = mini(int(streaks[i]) + 1, BY_HEART)
	bar_changed.emit(i)


## A wrong key belongs to the note that is waited for, or in time to the bar
## that is on.
func _on_wrong(midi: int) -> void:
	var asked := due() if own_pace else []
	for n in asked:
		n["slip"] = true
	tries += 1
	var bar := bar_now(_at)
	bars[bar].wrong += 1
	streaks[bar] = 0
	bar_changed.emit(bar)
	wrong.emit(midi, asked)


## Says in words what was wrong. names are those of the twelve keys.
static func explain(midi: int, asked: Array, names: Array) -> String:
	var played: String = names[midi % 12]
	if asked.is_empty():
		return "Wrong key: %s" % played
	for n in asked:
		if n.m % 12 == midi % 12:
			var far: int = absi(n.m - midi) / 12
			return "%s is the right letter. Play it %s %s." % [played, "an octave" if far == 1 else "%d octaves" % far, "higher" if n.m > midi else "lower"]
	var said := {}
	for n in asked:
		said[Theory.plain(n.s, names[n.m % 12])] = true
	return "You played %s. The sheet says %s." % [played, " ".join(said.keys())]


## When the clicks come, as {"t", "first"}: a bar of them to count in, at least
## Section.BREATH long, and then every beat of the chosen bars.
static func clicks(chart: Dictionary, first: int, last: int, rate := 1.0) -> Array:
	var sheet: Dictionary = chart.sheet
	var out := []
	var bar: Array = sheet.bars[first]
	var t0 := Arranger.seconds(sheet.tempo, bar[0])
	var beat: float = (Arranger.seconds(sheet.tempo, bar[0] + bar[1]) - t0) / bar[1] * bar[3]
	var per := maxi(1, roundi(bar[2] / bar[3]))
	# A bar that begins in the middle takes the beats before it from the count.
	var short: int = per - ceili(bar[1] / bar[3] - 0.01) if bar[1] < bar[2] - 0.01 else 0
	var count := per * maxi(1, ceili(Section.BREATH * rate / (per * beat) - 0.01)) + short
	for i in count:
		out.append({"t": t0 - (count - i) * beat, "first": i % per == 0, "left": count - i})
	for k in range(first, last + 1):
		bar = sheet.bars[k]
		var skip: float = fposmod(bar[1], bar[3]) if k == first and short else 0.0
		var at := skip if skip > 0.01 and skip < bar[3] - 0.01 else 0.0
		while at < bar[1] - 0.01:
			out.append({"t": Arranger.seconds(sheet.tempo, bar[0] + at), "first": at == 0.0 and not (k == first and short), "left": 0})
			at += bar[3]
	return out
