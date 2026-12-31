class_name Judge
extends RefCounted
## The rules, with no drawing or audio. Feed it key presses and the song time.

signal note_hit(note: Dictionary, quality: int)
signal note_missed(note: Dictionary)
signal wrong_key(midi: int)

const WINDOWS := [0.07, 0.13, 0.2]  # Perfect, Good, OK (seconds as felt by the player)
const CREDIT := [1.0, 0.85, 0.6]
const TOGETHER := 0.045  # notes this close count as one chord when waiting
enum {PENDING, HIT, MISSED}

var notes: Array = []
var others: Array = []
var counts := [0, 0, 0]
var misses := 0
var wrong := 0
var streak := 0
var best_streak := 0
var score := 0
var error_sum := 0.0
var wait := false
var rate := 1.0

var _first := 0


## others is what the player is not asked to play. Playing it anyway is not a mistake.
func _init(chart: Array, rest := [], wait_mode := false, tempo := 1.0) -> void:
	for n in chart:
		var c: Dictionary = n.duplicate()
		c["state"] = PENDING
		notes.append(c)
	others = rest
	wait = wait_mode
	rate = tempo


## Whether a press of this key would hit a note now.
func is_due(midi: int, t: float) -> bool:
	var reach: float = WINDOWS[2] * rate
	var front := next_time()
	for n in notes.slice(_first):
		if n.t > t + 0.3 * rate or (wait and n.t > front + TOGETHER):
			return false
		if n.state == PENDING and n.m == midi and (wait or absf(n.t - t) <= reach):
			return true
	return false


func press(midi: int, t: float) -> void:
	var best := {}
	var reach: float = WINDOWS[2] * rate
	var front := next_time()
	for i in range(_first, notes.size()):
		var n: Dictionary = notes[i]
		if wait and (n.t > front + TOGETHER or n.t - t > 0.3 * rate):
			break
		if not wait and n.t > t + reach:
			break
		if n.state == PENDING and n.m == midi and (wait or t - n.t <= reach):
			if best.is_empty() or absf(n.t - t) < absf(best.t - t):
				best = n
	if best:
		_hit(best, (t - best.t) / rate)
	elif _in_song(t) and not _is_other(midi, t):
		wrong += 1
		streak = 0
		wrong_key.emit(midi)


## Trying a key during the count-in or after the last note is no mistake.
func _in_song(t: float) -> bool:
	return not finished() and (_first > 0 or t >= notes[0].t - WINDOWS[2] * rate)


## Moves time on. In wait mode it returns the time held back at the next note
## that still has to be played; otherwise it returns t unchanged.
func update(t: float) -> float:
	if wait:
		_skip_done()
		return minf(t, next_time())
	for i in range(_first, notes.size()):
		var n: Dictionary = notes[i]
		if n.t >= t - WINDOWS[2] * rate:
			break
		if n.state == PENDING:
			n.state = MISSED
			misses += 1
			streak = 0
			note_missed.emit(n)
	_skip_done()
	return t


func next_time() -> float:
	return notes[_first].t if _first < notes.size() else INF


func finished() -> bool:
	return _first >= notes.size()


func hits() -> int:
	return counts[0] + counts[1] + counts[2]


## Share of the notes so far that were hit at all, for the running meter.
func hit_rate() -> float:
	return hits() / float(hits() + misses) if hits() + misses else 1.0


## Share of the notes played well. Wrong keys count against it.
func accuracy() -> float:
	if notes.is_empty():
		return 0.0
	var got: float = float(hits()) if wait else counts[0] * CREDIT[0] + counts[1] * CREDIT[1] + counts[2] * CREDIT[2]
	return got / (notes.size() + wrong)


func mean_error() -> float:
	return error_sum / hits() if hits() else 0.0


func multiplier() -> int:
	return mini(1 + streak / 15, 4)


## 0 for Perfect, 1 for Good, 2 for OK. err is in seconds.
static func quality(err: float) -> int:
	var q := 0
	while q < 2 and absf(err) > WINDOWS[q]:
		q += 1
	return q


func _hit(n: Dictionary, err: float) -> void:
	var q := 0 if wait else quality(err)
	n.state = HIT
	n["q"] = q
	n["err"] = err
	counts[q] += 1
	error_sum += err
	streak += 1
	best_streak = maxi(best_streak, streak)
	score += int(100 * CREDIT[q]) * multiplier()
	_skip_done()
	note_hit.emit(n, q)


func _skip_done() -> void:
	while _first < notes.size() and notes[_first].state != PENDING:
		_first += 1


func _is_other(midi: int, t: float) -> bool:
	var reach := maxf(WINDOWS[2] * rate, 0.25)
	var i := others.bsearch_custom(t - reach, func(n, at): return n.t < at)
	while i < others.size() and others[i].t <= t + reach:
		if others[i].m == midi:
			return true
		i += 1
	return false
