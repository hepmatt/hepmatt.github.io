class_name Report
## What a finished song says about the playing: numbers first, then what to
## work on. No drawing here; report_view.gd shows it.


## wrong is a list of {"t", "m"}: when a wrong key was pressed, and which.
static func read(judge: Judge, bars: Array, wrong: Array) -> Dictionary:
	var out := {"accuracy": judge.accuracy(), "hits": judge.hits(), "notes": judge.notes.size(), "wrong": judge.wrong,
		"streak": judge.best_streak, "score": judge.score, "counts": judge.counts, "misses": judge.misses, "waited": judge.wait}
	out["hands"] = _hands(judge.notes)
	out["parts"] = _parts(judge.notes, bars, wrong)
	out["letters"] = _letters(judge.notes, wrong)
	out["timing"] = _timing(judge.notes)
	out["advice"] = _advice(out)
	return out


static func _good(n: Dictionary) -> float:
	return Judge.CREDIT[n.q] if n.state == Judge.HIT else 0.0


## Share of the notes hit by each hand, or -1 for a hand that had none.
static func _hands(notes: Array) -> Array:
	var out := []
	for h in 2:
		var mine := notes.filter(func(n): return n.h == h)
		out.append(mine.filter(func(n): return n.state == Judge.HIT).size() / float(mine.size()) if mine else -1.0)
	return out


## The song in stretches of a few bars: {from, to, good}, good from 0 to 1.
static func _parts(notes: Array, bars: Array, wrong: Array) -> Array:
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
			sum += _good(n)
		out.append({"from": int(bars[i].n), "to": int(bars[last - 1].n), "good": sum / (mine.size() + slips), "notes": mine.size()})
	return out


## The notes missed most: {name, missed, of, instead}. instead is the key that
## was pressed by mistake around those moments, when one stands out.
static func _letters(notes: Array, wrong: Array) -> Array:
	var seen := {}
	for n in notes:
		var e: Dictionary = seen.get_or_add(n.s, {"name": n.s, "missed": 0, "of": 0, "pressed": {}})
		e.of += 1
		if n.state != Judge.MISSED:
			continue
		e.missed += 1
		for w in wrong:
			if absf(w.t - n.t) < 0.3:
				var key := Theory.note_name(w.m)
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


## One or two sentences: the most useful thing to do next.
static func _advice(r: Dictionary) -> String:
	if r.waited:
		return "You know the notes now. Turn off \"Wait for me\" and try it in time."
	var lines := []
	var worst := {}
	for p in r.parts:
		if p.notes >= 2 and (worst.is_empty() or p.good < worst.good):
			worst = p
	if worst and worst.good < 0.85 and worst.good < r.accuracy - 0.05:
		var where := "bar %d" % worst.from if worst.from == worst.to else "bars %d to %d" % [worst.from, worst.to]
		lines.append("Work on %s first, at a lower speed or with \"Wait for me\" on." % where)
	elif r.accuracy < 0.7:
		lines.append("Try it again at a lower speed. Playing it right slowly is what makes it fast later.")
	if r.hands[0] >= 0 and r.hands[1] >= 0 and absf(r.hands[0] - r.hands[1]) > 0.15:
		lines.append("Your %s hand needs more time, so practice it alone." % ("left" if r.hands[1] < r.hands[0] else "right"))
	elif r.timing.count >= 12 and absf(r.timing.mean) >= 25:
		lines.append("You play a little %s. %s" % (["late", "Look further up the lane, not at the keys."] if r.timing.mean > 0 else ["early", "Let the note reach the line before you press."]))
	if lines.is_empty():
		lines.append("Clean playing. Raise the speed or go up a level.")
	return " ".join(lines.slice(0, 2))
