class_name Scores
## Best results, kept apart for every song, mode, level, hand and speed, so
## that a slowed-down run never stands beside a full-speed one, and a total
## that only grows and decides the rank.
## data is {"total", "songs": {song: {way: {speed in percent: best}}}}, as stored.
##
## The notes of a level can change: a sheet is read again, a recording comes in
## late, a level gets new rules. Results on other notes don't compare, so a best
## keeps those from before in "others", and is itself of the notes played last.

const RANKS := ["Beginner", "Student", "Performer", "Soloist", "Maestro"]
## The total each step needs: three steps for every rank. An easy song played
## well is worth about 10,000.
const STEPS := [0, 5000, 15000, 30000, 50000, 80000, 120000, 180000, 260000, 360000, 500000, 700000, 1000000, 1500000, 2200000]
## What a run adds that is no better than an earlier one.
const REPLAY := 0.25


## Arcade had three levels once. What was Hard then is Expert now, with the same
## notes, so its results go there. Returns whether they were from before that.
static func open(data: Dictionary) -> bool:
	var before: bool = data.has("songs") and int(data.get("levels", 3)) < 4
	if before:
		for song in data.songs.values():
			if song.has("Arcade Hard"):
				song["Arcade Expert"] = song["Arcade Hard"]
				song.erase("Arcade Hard")
	data["levels"] = 4
	return before


static func song_key(song: Dictionary) -> String:
	return "%s|%s" % [song.title, song.get("composer", "")]


## Arcade has no choice of hand.
static func way(mode: String, diff: String, hand: int) -> String:
	return "Arcade " + diff if mode == "Arcade" else "Virtuoso %s, %s" % [diff, App.HANDS[hand].to_lower()]


## The best at one speed, or {} without any. notes is how many the song asks
## for now, or 0 for the notes that were played last.
static func best(data: Dictionary, song: String, how: String, speed: int, notes := 0) -> Dictionary:
	for b in _at(data, song, how, speed):
		if notes == 0 or int(b.notes) == notes:
			return b
	return {}


## The best at the highest speed that has one, with that speed in "speed".
static func fastest(data: Dictionary, song: String, how: String, notes := 0) -> Dictionary:
	var speeds: Array = _speeds(data, song, how).keys().map(func(s): return int(s))
	speeds.sort()
	speeds.reverse()
	for s in speeds:
		var b := best(data, song, how, s, notes)
		if b:
			return b.merged({"speed": s})
	return {}


static func _speeds(data: Dictionary, song: String, how: String) -> Dictionary:
	return data.get("songs", {}).get(song, {}).get(how, {})


## Every best at one speed, that of the notes played last first.
static func _at(data: Dictionary, song: String, how: String, speed: int) -> Array:
	var b: Dictionary = _speeds(data, song, how).get(str(speed), {})
	return [b] + b.get("others", []) if b else []


## What a run adds to the total: its points, less at a lower speed and double
## in Virtuoso. In full only when no earlier run at this speed or a higher one
## had as many points, so that new and harder things count most.
static func worth(data: Dictionary, song: String, how: String, speed: int, run: Dictionary) -> int:
	return roundi(_full(how, speed, run) * (REPLAY if _is_replay(data, song, how, speed, run) else 1.0))


static func _full(how: String, speed: int, run: Dictionary) -> float:
	return run.score * speed / 100.0 * (2.0 if how.begins_with("Virtuoso") else 1.0)


static func _is_replay(data: Dictionary, song: String, how: String, speed: int, run: Dictionary) -> bool:
	for s in _speeds(data, song, how):
		if int(s) >= speed and int(best(data, song, how, int(s), run.notes).get("score", -1)) >= run.score:
			return true
	return false


## Adds a finished run. Returns {"first", "changed", "score", "accuracy", "before",
## "worth", "full"}: whether it is the first one, whether there are results on
## other notes, which bests it beat, the best from before, what it added to the
## total and whether that was in full.
static func add(data: Dictionary, song: String, how: String, speed: int, run: Dictionary) -> Dictionary:
	var before := best(data, song, how, speed, run.notes)
	var others := _at(data, song, how, speed).filter(func(b): return int(b.notes) != int(run.notes))
	var out := {"first": before.is_empty(), "changed": not others.is_empty(), "score": false, "accuracy": false, "before": before, "worth": worth(data, song, how, speed, run), "full": not _is_replay(data, song, how, speed, run)}
	var now := {"score": run.score, "accuracy": run.accuracy, "streak": run.streak, "notes": run.notes, "runs": 1}
	if before:
		out.score = run.score > int(before.score)
		out.accuracy = percent(run) > percent(before)
		now.runs = int(before.runs) + 1
		for k in ["score", "accuracy", "streak"]:
			now[k] = maxf(now[k], before[k]) if k == "accuracy" else maxi(now[k], int(before[k]))
	if others:
		now["others"] = others.map(func(b):
			var alone: Dictionary = b.duplicate()
			alone.erase("others")
			return alone)
	data["total"] = total(data) + out.worth
	data.get_or_add("songs", {}).get_or_add(song, {}).get_or_add(how, {})[str(speed)] = now
	return out


static func total(data: Dictionary) -> int:
	return int(data.get("total", 0))


## The number of the step a total has reached, from 0.
static func step(points: float) -> int:
	return STEPS.rfind_custom(func(s): return points >= s)


static func rank(at: int) -> String:
	return "%s %s" % [RANKS[at / 3], ["I", "II", "III"][at % 3]]


static func percent(b: Dictionary) -> int:
	return roundi(b.accuracy * 100)


## 13375 as 13,375.
static func points(n: int) -> String:
	var text := str(n)
	for at in range(text.length() - 3, 0, -3):
		text = text.insert(at, ",")
	return text


static func runs(data: Dictionary) -> int:
	var sum := 0
	for song in data.get("songs", {}).values():
		for how in song.values():
			for b in how.values():
				sum += int(b.runs)
				for o in b.get("others", []):
					sum += int(o.runs)
	return sum
