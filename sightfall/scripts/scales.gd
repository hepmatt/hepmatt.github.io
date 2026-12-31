class_name Scales
## Scale training: what to play, which finger plays it, and when it is learned.

## Steps above the root in semitones, and the same steps on the line of fifths
## for spelling.
const TYPES := {
	"Major": {"up": [0, 2, 4, 5, 7, 9, 11], "spell": [0, 2, 4, -1, 1, 3, 5]},
	"Minor": {"up": [0, 2, 3, 5, 7, 8, 10], "spell": [0, 2, -3, -1, 1, -4, -2]},
	"Harmonic minor": {"up": [0, 2, 3, 5, 7, 8, 11], "spell": [0, 2, -3, -1, 1, -4, 5]},
	"Minor pentatonic": {"up": [0, 3, 5, 7, 10], "spell": [0, -3, -1, 1, -2]},
	"Blues": {"up": [0, 3, 5, 6, 7, 10], "spell": [0, -3, -1, -6, 1, -2]},
}
const MAJOR_ROOTS := [0, -5, 2, -3, 4, -1, 6, 1, -4, 3, -2, 5]  # C to B on the line of fifths
const MINOR_ROOTS := [0, 7, 2, -3, 4, -1, 6, 1, 8, 3, -2, 5]
const PATTERNS := ["The scale", "Thirds", "Groups of four", "Broken chords"]
const ABOUT := ["One octave, up and down", "Skip a note each time: 1 3, 2 4, 3 5", "Four notes, then start one higher: 1 2 3 4, 2 3 4 5",
	"The chord on every note of the scale: 1 3 5 3, 2 4 6 4"]
const RUNS := [4, 3, 3, 3]
const TO_LEARN := 3  # clean runs in a row

## Right hand, then left, for one octave going up from C to B.
const MAJOR_FINGERS := [
	["12312345", "54321321"], ["23123412", "32143213"], ["12312345", "54321321"], ["31234123", "32143213"],
	["12312345", "54321321"], ["12341234", "54321321"], ["23412312", "43213214"], ["12312345", "54321321"],
	["34123123", "32143213"], ["12312345", "54321321"], ["21231234", "32143213"], ["12312345", "43214321"]]
const MINOR_FINGERS := [
	["12312345", "54321321"], ["34123123", "32143213"], ["12312345", "54321321"], ["31234123", "21432132"],
	["12312345", "54321321"], ["12341234", "54321321"], ["34123123", "43213214"], ["12312345", "54321321"],
	["34123123", "32132143"], ["12312345", "54321321"], ["21231234", "21321432"], ["12312345", "43214321"]]


static func root_name(root: int, type: String) -> String:
	return Theory.name_at((MAJOR_ROOTS if type == "Major" else MINOR_ROOTS)[root])


static func title(root: int, type: String) -> String:
	return "%s %s" % [root_name(root, type), type.to_lower()]


static func patterns(type: String) -> Array:
	return range(4) if TYPES[type].up.size() == 7 else [0, 1, 2]


## Finger for each note going up, or nothing where players do not agree on one.
static func fingers(root: int, type: String, hand: int) -> String:
	if type == "Major":
		return MAJOR_FINGERS[root][hand]
	if type == "Harmonic minor" and root == 8 and hand == 1:
		return "32143213"  # The raised seventh is a white key, so the thumb takes it.
	return MINOR_FINGERS[root][hand] if type in ["Minor", "Harmonic minor"] else ""


## The order of the notes in one run, counted in steps of the scale.
static func steps(pattern: int, top: int) -> Array:
	var up := []
	var down := []
	match pattern:
		0:
			up = range(top + 1)
			down = range(top - 1, -1, -1)
		1:
			for i in range(0, top - 1):
				up += [i, i + 2]
				down = [i + 2, i] + down
			down.append(0)
		2:
			for i in range(0, top - 2):
				up += [i, i + 1, i + 2, i + 3]
				down = [i + 3, i + 2, i + 1, i] + down
		3:
			for i in range(0, top - 3):
				up += [i, i + 2, i + 4, i + 2]
				if i < top - 4:
					down = [i, i + 2, i + 4, i + 2] + down
			down.append(0)
	return up + down


## The falling notes for one go, in the form the game screen wants, with the
## length of one run in seconds as "run".
static func chart(root: int, type: String, pattern: int, hand: int, low: int, high: int) -> Dictionary:
	var about: Dictionary = TYPES[type]
	var count: int = about.up.size()
	var order := steps(pattern, count)
	var each := 60.0 / 90 if pattern == 0 else 0.5
	var bar := each * (4 if pattern == 0 else 8)
	var run := bar * ceilf((order.size() + 1) * each / bar - 0.001)
	var out := {"notes": [], "rest": [], "chords": [], "bars": [], "length": run * RUNS[pattern], "run": run}
	var beat := 1.0 if pattern == 0 else 0.5
	var fifths: int = MAJOR_ROOTS[root] if type == "Major" else MINOR_ROOTS[root] - 3
	out["sheet"] = {"bars": [], "keys": [[0.0, fifths]], "tempo": [[0.0, 0.0, 60 * beat / each]], "swing": false}
	var bases := []
	for h in 2:
		var base := (60 if root < 7 else 48) + root - 12 * h
		while base < low:
			base += 12
		while base + 12 > high:
			base -= 12
		bases.append(base)
	for r in int(RUNS[pattern]):
		for i in order.size():
			for h in 2:
				if (hand < 2 and h != hand) or (hand == 2 and h == 1 and bases[0] == bases[1]):
					continue
				var step: int = order[i]
				var pos: int = (MAJOR_ROOTS if type == "Major" else MINOR_ROOTS)[root] + about.spell[step % count]
				if pos < -7:
					pos += 12  # B double flat helps nobody.
				var n := {"b": (r * run + i * each) / each * beat, "v": beat, "t": r * run + i * each, "d": each * 0.92, "m": bases[h] + about.up[step % count] + 12 * (step / count),
					"s": Theory.name_at(pos), "h": h}
				var plan := fingers(root, type, h)
				if pattern == 0 and plan:
					n["f"] = int(plan[step])
				out.notes.append(n)
	for b in roundi(out.length / bar) + 1:
		out.bars.append({"t": b * bar, "n": b + 1})
		out.sheet.bars.append([b * 4.0, 4.0, 4.0, 1.0, b + 1])
	return out


## Which runs had every note right and no wrong keys.
static func clean_runs(notes: Array, wrong_at: Array, run: float, runs: int) -> Array:
	var clean := []
	clean.resize(runs)
	clean.fill(true)
	for n in notes:
		if n.state != Judge.HIT:
			clean[clampi(int(n.t / run + 0.001), 0, runs - 1)] = false
	for t in wrong_at:
		clean[clampi(int(t / run), 0, runs - 1)] = false
	return clean


static func key(root: int, type: String, pattern: int, hand: int) -> String:
	return "%d %s, %d, %d" % [root, type, pattern, hand]


## Adds a go to what is on record for one exercise. Clean runs carry over to
## the next go as long as the speed stays the same.
static func record(old: Dictionary, clean: Array, speed: float) -> Dictionary:
	var row: int = int(old.get("row", 0)) if is_equal_approx(old.get("speed", 0.0), speed) else 0
	var learned: float = old.get("learned", 0.0)
	for c in clean:
		row = row + 1 if c else 0
		if row >= TO_LEARN:
			learned = maxf(learned, speed)
	return {"row": row, "speed": speed, "learned": learned}
