class_name ChordSheet
## Reads chords written over lyrics, as text. Such a sheet has no melody and
## no rhythm, so every chord gets the same number of beats, set by the player.

const CHORD := "^([A-G])(#|b|♯|♭)?((?:maj|min|dim|aug|sus|add|no|m|M|\\+|-|°|ø|\\d|#|b|\\(|\\)|,)*)(?:/([A-G](?:#|b|♯|♭)?|\\d+))?$"

static var _chord := RegEx.create_from_string(CHORD)
static var _section := RegEx.create_from_string("(?i)^\\s*\\[?\\s*(intro|verse|pre-?\\s?chorus|chorus|bridge|outro|interlude|instrumental|solo|hook|refrain|riff|coda|ending)\\b[^\\]]*\\]?\\s*:?\\s*$")
static var _times := RegEx.create_from_string("(?i)^\\(?(?:x\\s*(\\d+)|(\\d+)\\s*x)\\)?$")
static var _tab := RegEx.create_from_string("^\\s*[eBGDAE]?\\s*\\|?[-\\dhpbrx/\\\\~|()]*-{4,}[-\\dhpbrx/\\\\~|()]*\\s*$")
static var _bpm := RegEx.create_from_string("(?i)(?:tempo\\s*:?\\s*(\\d{2,3})|(\\d{2,3})\\s*bpm)")
static var _inline := RegEx.create_from_string("\\[([^\\]\\s]+)\\]")


static func read(text: String) -> Variant:
	var lines := text.replace("\r", "").replace("\u00a0", " ").replace("\t", " ").split("\n")
	var from := 0
	# Chord diagrams are often printed above the song, so start at the first
	# section heading when there is one.
	for i in lines.size():
		if lines[i].strip_edges().begins_with("[") and _section.search(lines[i]):
			from = i
			break
	var chords := []
	var tabs := 0
	for i in range(from, lines.size()):
		if _tab.search(lines[i]):
			tabs += 1
			continue
		chords.append_array(_line_chords(lines[i]))
	if chords.is_empty():
		if tabs >= 6:
			return "This is guitar tab, which can't be turned into piano notes yet. Look for the Chords version of the song instead."
		return "No chords were found in this file. If it shows notes on a staff, it is a picture of the music, so look for a MusicXML or MIDI version."
	var bpm := 90.0
	var m := _bpm.search(text)
	if m:
		bpm = clampf(float(m.get_string(1) + m.get_string(2)), 40, 240)
	return build({"title": _title(lines, from), "composer": "", "sheet": chords, "beats": 4, "bpm": bpm})


## Lays the chords out in time. Called again when beats or bpm change.
static func build(s: Dictionary) -> Dictionary:
	s.merge({"notes": [], "bars": [], "keys": [[0.0, 0]], "chords": []}, true)
	s["tempos"] = [[0.0, s.bpm]]
	for i in s.sheet.size():
		var at: float = i * s.beats
		s.bars.append([at, s.beats, s.beats, 1.0, i + 1])
		s.chords.append([at] + s.sheet[i])
	return s


static func _line_chords(line: String) -> Array:
	var out := []
	var words := Array(line.replace("|", " ").replace("*", " ").split(" ", false))
	var plain := 0
	for w in words:
		var t: String = w.trim_prefix("[").trim_suffix("]") if w.begins_with("[") else w
		if t in ["-", "–", ".", "/", "%", "N.C.", "NC", "N.C"]:
			continue
		var m := _times.search(t)
		if m and out:
			var once := out.duplicate()
			for k in clampi(int(m.get_string(1) + m.get_string(2)), 1, 16) - 1:
				out.append_array(once)
			continue
		var c := chord(t)
		if c:
			out.append(c)
		else:
			plain += 1
	if plain == 0:
		return out
	# Chords in brackets inside the lyrics: "[G]Some words [Am]here".
	out = []
	for m in _inline.search_all(line):
		var c := chord(m.get_string(1))
		if c:
			out.append(c)
	return out


## Turns "F#m7/C#" into [position, triad, shown name], or [] if it is no chord.
static func chord(t: String) -> Array:
	var m := _chord.search(t)
	if not m:
		return []
	var q := m.get_string(3)
	var alter := 0
	if m.get_string(2) in ["#", "♯"]:
		alter = 1
	elif m.get_string(2) != "":
		alter = -1
	var triad := "maj"
	if q.contains("dim") or q.contains("°") or q.contains("ø") or q.contains("m7b5"):
		triad = "dim"
	elif q.contains("aug") or q.contains("+"):
		triad = "aug"
	elif q.contains("sus") and not q.contains("sus2"):
		triad = "sus"
	elif (q.begins_with("m") and not q.begins_with("maj")) or q.begins_with("-"):
		triad = "min"
	return [Theory.position(m.get_string(1), alter), triad, t.replace("#", "♯").replace("b", "♭")]


static func _title(lines: PackedStringArray, from: int) -> String:
	var tail := RegEx.create_from_string("(?i)\\s+(official\\s+)?(chords|tabs?|ukulele|piano)(\\s*\\(?ver(sion)?\\s*\\d+\\)?)?(\\s+by\\s+.*)?(\\s*[@|].*)?$")
	for i in mini(maxi(from, 1), lines.size()):
		var l := lines[i].strip_edges()
		if l.length() > 2 and l.length() < 90 and not l.contains("://") and not _section.search(l) and _line_chords(l).is_empty() and l[0].to_lower() != l[0].to_upper():
			return tail.sub(l, "")
	return ""
