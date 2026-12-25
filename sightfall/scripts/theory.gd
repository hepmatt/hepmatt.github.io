class_name Theory
## Note names. Spelling uses the line of fifths: C is 0, G is 1, F is -1.

const STEPS := {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
const FIFTHS := "FCGDAEB"
const TRIADS := {"maj": [[0, 0], [4, 4], [7, 1]], "min": [[0, 0], [3, -3], [7, 1]],
	"dim": [[0, 0], [3, -3], [6, -6]], "aug": [[0, 0], [4, 4], [8, 8]], "sus": [[0, 0], [5, -1], [7, 1]]}


static func name_at(pos: int) -> String:
	var i := pos + 1
	return FIFTHS[posmod(i, 7)] + accidental(floori(i / 7.0))


static func accidental(alter: int) -> String:
	return ["♭♭", "♭", "", "♯", "×"][clampi(alter, -2, 2) + 2]


static func position(step: String, alter: int) -> int:
	return FIFTHS.find(step) - 1 + alter * 7


## The usual spelling of a pitch in a key (fifths: sharps positive, flats negative).
static func spell(midi: int, fifths: int) -> int:
	return posmod(midi * 7 - (fifths - 3), 12) + fifths - 3


static func note_name(midi: int, fifths := 0) -> String:
	return name_at(spell(midi, fifths))


## What is written on the twelve keys. A white key always reads its own letter,
## also in keys where music calls it B♯ or F×. A black key takes the name that
## most of the notes give it, or else the one that suits the key (fifths).
static func key_names(notes: Array, fifths := 0) -> Array:
	var votes := range(12).map(func(_i): return {})
	for n in notes:
		votes[n.m % 12][n.s] = votes[n.m % 12].get(n.s, 0) + 1
	return range(12).map(func(pc):
		if not is_black(pc):
			return note_name(pc)
		var best := note_name(pc, fifths)
		if best.length() != 2 or best[1] == "×":
			best = note_name(pc)
		for name_ in votes[pc]:
			if name_.length() == 2 and name_[1] != "×" and votes[pc][name_] > votes[pc].get(best, 0):
				best = name_
		return best)


## A note's name as its key reads, with the written name behind it where the
## two differ: "G (F×)".
static func plain(written: String, key: String) -> String:
	return key if written == key else "%s (%s)" % [key, written]


static func is_black(midi: int) -> bool:
	return posmod(midi, 12) in [1, 3, 6, 8, 10]
