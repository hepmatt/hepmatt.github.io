class_name Report
## What a finished song says about the playing: numbers first, then what to
## work on. No drawing here; report_view.gd shows it.


## wrong is a list of {"t", "m"}: when a wrong key was pressed, and which.
static func read(judge: Judge, bars: Array, wrong: Array, names: Array = Theory.key_names([]), live := false) -> Dictionary:
	var out := {"accuracy": judge.accuracy(), "hits": judge.hits(), "notes": judge.notes.size(), "wrong": judge.wrong,
		"streak": judge.best_streak, "score": judge.score, "counts": judge.counts, "misses": judge.misses, "waited": judge.wait, "live": live}
	out["lost"] = _lost(judge)
	out["hands"] = _hands(judge.notes)
	out["parts"] = _parts(judge.notes, bars, wrong, 0.0)
	out["letters"] = _letters(judge.notes, wrong, names)
	out["timing"] = _timing(judge.notes)
	out["delay"] = 0
	out["corrected"] = out.accuracy
	var delay := 0 if judge.wait else _delay(out.timing)
	if delay:
		var sum := 0.0
		for n in judge.notes:
			sum += _good(n, delay / 1000.0)
		var better := sum / (judge.notes.size() + judge.wrong)
		if better > out.accuracy + 0.02:
			out.delay = delay
			out.corrected = better
	out["weak"] = _weakest(out, _parts(judge.notes, bars, wrong, out.delay / 1000.0))
	out["advice"] = _advice(out)
	return out


## What a note was worth, or would have been with every hit moved by shift.
static func _good(n: Dictionary, shift := 0.0) -> float:
	if n.state != Judge.HIT:
		return 0.0
	return Judge.CREDIT[n.q if shift == 0.0 else Judge.quality(n.err - shift)]


## Where the rest of the accuracy went: [["timing", 7], ["extra keys", 2]], in
## percent, largest first. Adds up to what the ring leaves open.
static func _lost(judge: Judge) -> Array:
	var all := judge.notes.size() + judge.wrong
	if all == 0:
		return []
	var parts := [["timing", 0.0], ["missed notes", 100.0 * judge.misses / all], ["extra keys", 100.0 * judge.wrong / all]]
	parts[0][1] = 100.0 * (1.0 - judge.accuracy()) - parts[1][1] - parts[2][1]
	var left := 100 - roundi(judge.accuracy() * 100)
	var out := []
	for p in parts:
		out.append([p[0], int(p[1] + 0.0001), fposmod(p[1] + 0.0001, 1.0)])
		left -= out[-1][1]
	out.sort_custom(func(a, b): return a[2] > b[2])
	for i in mini(left, 3):
		out[i][1] += 1
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out.filter(func(p): return p[1] > 0).map(func(p): return [p[0], p[1]])


## Milliseconds that nearly every hit is late (or early, below 0), or 0 when
## the hits are spread around the beat. A screen that shows the picture late
## looks like this, and so does a habit. Either way it can be corrected.
static func _delay(timing: Dictionary) -> int:
	if timing.count < 12 or absf(timing.mean) < 25 or absf(timing.mean) < timing.spread:
		return 0
	return roundi(timing.mean / 5.0) * 5


## Share of the notes hit by each hand, or -1 for a hand that had none.
static func _hands(notes: Array) -> Array:
	var out := []
	for h in 2:
		var mine := notes.filter(func(n): return n.h == h)
		out.append(mine.filter(func(n): return n.state == Judge.HIT).size() / float(mine.size()) if mine else -1.0)
	return out


## The song in stretches of a few bars: {from, to, good}, good from 0 to 1.
static func _parts(notes: Array, bars: Array, wrong: Array, shift: float) -> Array:
	if bars.is_empty():
		return []
	var size := maxi(1, ceili(bars.size() / 16.0))
	if bars.size() >= 8:
		size = maxi(size, 2)
	var out := []
	for i in range(0, bars.size(), size):
		var last := mini(i + size, bars.size())
		var from: float = bars[i].t
		var to: float = bars[last].t if last < bars.size() else INF
		var mine := notes.filter(func(n): return n.t >= from - 0.01 and n.t < to - 0.01)
		if mine.is_empty():
			continue
		var slips := wrong.filter(func(w): return w.t >= from and w.t < to).size()
		var sum := 0.0
		for n in mine:
			sum += _good(n, shift)
		out.append({"from": int(bars[i].n), "to": int(bars[last - 1].n), "first": i, "last": last - 1, "good": sum / (mine.size() + slips), "notes": mine.size()})
	return out


## The notes missed most: {name, missed, of, instead}. instead is the key that
## was pressed by mistake around those moments, when one stands out.
static func _letters(notes: Array, wrong: Array, names: Array) -> Array:
	var seen := {}
	for n in notes:
		var name_ := Theory.plain(n.s, names[n.m % 12])
		var e: Dictionary = seen.get_or_add(name_, {"name": name_, "missed": 0, "of": 0, "pressed": {}})
		e.of += 1
		if n.state != Judge.MISSED:
			continue
		e.missed += 1
		for w in wrong:
			if absf(w.t - n.t) < 0.3:
				var key: String = names[w.m % 12]
				e.pressed[key] = e.pressed.get(key, 0) + 1
	var out := seen.values().filter(func(e): return e.missed > 0)
	out.sort_custom(func(a, b): return a.missed > b.missed or (a.missed == b.missed and a.of < b.of))
	for e in out:
		e["instead"] = ""
		for key in e.pressed:
			if e.pressed[key] * 2 >= e.missed and (e.instead == "" or e.pressed[key] > e.pressed[e.instead]):
				e.instead = key
	return out.slice(0, 3)


## {mean, spread, bins}, in milliseconds. The bins run from 200 early to 200 late.
static func _timing(notes: Array) -> Dictionary:
	var errors := notes.filter(func(n): return n.state == Judge.HIT).map(func(n): return n.err * 1000.0)
	var bins := []
	bins.resize(17)
	bins.fill(0)
	if errors.is_empty():
		return {"mean": 0.0, "spread": 0.0, "bins": bins, "count": 0}
	var mean: float = errors.reduce(func(a, b): return a + b, 0.0) / errors.size()
	var spread := 0.0
	for e in errors:
		spread += absf(e - mean) / errors.size()
		bins[clampi(roundi(e / 25.0) + 8, 0, 16)] += 1
	return {"mean": mean, "spread": spread, "bins": bins, "count": errors.size()}


## The bars that went clearly worse than the rest, or empty. parts are as they
## were without a steady delay.
static func _weakest(r: Dictionary, parts: Array) -> Dictionary:
	var worst := {}
	for p in parts:
		if p.notes >= 2 and (worst.is_empty() or p.good < worst.good):
			worst = p
	return worst if worst and worst.good < 0.85 and worst.good < r.corrected - 0.05 else {}


## One or two sentences: the most useful thing to do next. A steady delay comes
## first.
static func _advice(r: Dictionary) -> String:
	if r.waited:
		return "You know the notes now. Turn off \"Wait for me\" and try it in time."
	var lines := []
	if r.delay:
		lines.append("Your hits are steadily about %d ms %s." % [absi(r.delay), "late. A TV that shows the picture late can cause that" if r.delay > 0 else "early"])
	if r.weak:
		var where := "bar %d" % r.weak.from if r.weak.from == r.weak.to else "bars %d to %d" % [r.weak.from, r.weak.to]
		lines.append("Work on %s alone, at a lower speed or with \"Wait for me\" on." % where)
	elif r.corrected < 0.7:
		lines.append(("Practice it at home, at a lower speed." if r.live else "Try it again at a lower speed.") + " Playing it right slowly is what makes it fast later.")
	if r.hands[0] >= 0 and r.hands[1] >= 0 and absf(r.hands[0] - r.hands[1]) > 0.15:
		lines.append("Your %s hand needs more time, so practice it alone." % ("left" if r.hands[1] < r.hands[0] else "right"))
	elif not r.delay and r.timing.count >= 12 and absf(r.timing.mean) >= 25:
		lines.append("You play a little %s. %s" % (["late", "Look further up the lane, not at the keys."] if r.timing.mean > 0 else ["early", "Let the note reach the line before you press."]))
	if lines.is_empty():
		lines.append("Clean playing. Go up a level or try a harder piece." if r.live else "Clean playing. Raise the speed or go up a level.")
	return " ".join(lines.slice(0, 2))
