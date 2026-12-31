extends Node
## Run with: godot --headless --path . res://tests/tests.tscn
## or only some of them: godot --headless --path . res://tests/tests.tscn -- judge scores

const TESTS := ["theory", "key_names", "repeats", "musicxml", "midi", "builtin_songs", "difficulties", "harmony", "arcade", "keyboard_size", "judge", "report", "scores", "chord_sheets", "recording", "mood", "scales", "fingering", "engraver", "library", "name_match", "intake", "goods", "purse", "career", "wardrobe", "instruments", "midi_input", "arcade_play", "views", "leftovers", "places", "crowd", "verdicts", "reactions", "piano", "performer", "best_in_menu", "keeping_scores", "live", "dev_mode", "clips", "players", "music", "section", "bars", "line_up", "matcher", "reading", "read_page", "song_panel"]

var failed := 0
var ran := 0


func check(ok: bool, what: String) -> void:
	ran += 1
	if not ok:
		failed += 1
		printerr("FAIL: " + what)


func _ready() -> void:
	App.settings_path = "user://test_settings.json"
	App.scores_path = "user://test_scores.json"
	App.players_dir = "user://test_players"
	forget_players()
	App.load_player(Roster.add(App.players_dir, "Test"))
	App.signed_in = true
	var wanted := OS.get_cmdline_user_args()
	for name_ in TESTS:
		if wanted.is_empty() or name_ in wanted:
			await call("test_" + name_)
	print("%d checks, %d failed" % [ran, failed])
	get_tree().quit(1 if failed else 0)


func forget_players() -> void:
	for f in DirAccess.get_files_at(App.players_dir) if DirAccess.dir_exists_absolute(App.players_dir) else PackedStringArray():
		DirAccess.remove_absolute(App.players_dir.path_join(f))


## The one who plays, as on the disk.
func on_disk() -> Dictionary:
	return Roster.all(App.players_dir).filter(func(p): return p.id == App.player.id)[0]


func song(title: String) -> Dictionary:
	for s in App.list_songs():
		if s.title.begins_with(title):
			return s
	return {}


func _erase(dir: String) -> void:
	for x in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(x))
	for x in DirAccess.get_directories_at(dir):
		_erase(dir.path_join(x))
	DirAccess.remove_absolute(dir)


## Until the game is through with the files it was given.
func _settle() -> void:
	while App.intake.is_busy() or App.intake._tending:
		await get_tree().process_frame
	await get_tree().process_frame


func names(list: Array) -> String:
	return " ".join(list.map(func(n): return n.s + str(n.m / 12 - 1)))


func test_theory() -> void:
	check(Theory.note_name(66, 1) == "F♯" and Theory.note_name(66, -5) == "G♭", "spelling follows the key")
	check(Theory.note_name(70) == "B♭" and Theory.note_name(61) == "C♯", "common spelling in C")
	check(Theory.name_at(Theory.position("B", -1)) == "B♭" and Theory.name_at(Theory.position("F", 1)) == "F♯", "step and alter")


## A key's label is the plain name of the key, whatever the scale calls it.
func test_key_names() -> void:
	var white := func(keys: Array) -> String: return "".join([0, 2, 4, 5, 7, 9, 11].map(func(pc): return keys[pc]))
	var odd := {}
	for type in Scales.TYPES:
		for root in 12:
			var chart := Scales.chart(root, type, 0, 2, 36, 84)
			var keys := Theory.key_names(chart.notes, chart.sheet.keys[0][1])
			check(white.call(keys) == "CDEFGAB", "white keys in %s: %s" % [Scales.title(root, type), " ".join(keys)])
			check([1, 3, 6, 8, 10].all(func(pc): return keys[pc].length() == 2 and keys[pc][1] in "♯♭"), "black keys in " + Scales.title(root, type))
			for n in chart.notes:
				var pitch: int = Theory.STEPS[n.s[0]] + [-2, -1, 0, 1, 2][["♭♭", "♭", "", "♯", "×"].find(n.s.substr(1))]
				if posmod(pitch - n.m, 12) != 0:
					check(false, "%s has %s on key %s" % [Scales.title(root, type), n.s, keys[n.m % 12]])
				if n.s != keys[n.m % 12]:
					odd.get_or_add(Scales.title(root, type), {})[Theory.plain(n.s, keys[n.m % 12])] = true
	check(odd.get("G♯ harmonic minor", {}).keys() == ["G (F×)"], "the falling note says both names: %s" % [odd])
	for fifths in range(-7, 8):
		check(white.call(Theory.key_names([], fifths)) == "CDEFGAB", "white keys in a song with %d sharps" % fifths)
	check(Theory.plain("C", "C") == "C" and Theory.plain("G♭", "F♯") == "F♯ (G♭)", "both names only where they differ")
	check(MidiFile._name(60, 4, false) == "C" and MidiFile._name(60, 4, true) == "B♯" and MidiFile._name(65, 6, false) == "E♯", "a MIDI file's white keys keep plain names outside the key")
	print("  notes with two names: ", odd)


func test_repeats() -> void:
	var order := func(r: Array) -> Array: return MusicXml._play_order(r)
	check(order.call([{}, {"back": 2}, {}]) == [0, 1, 0, 1, 2], "a plain repeat")
	check(order.call([{"fwd": true}, {"endings": [1], "ending_stop": true, "back": 2}, {"endings": [2], "ending_stop": true}, {}]) == [0, 1, 0, 2, 3], "two endings")
	check(order.call([{}, {"endings": [1, 2], "ending_stop": true, "back": 2}, {"endings": [3], "ending_stop": true}]) == [0, 1, 0, 1, 0, 2], "three passes")
	check(order.call([{"segno": true}, {"tocoda": true}, {"dalsegno": true}, {"coda": true}]) == [0, 1, 2, 0, 1, 3], "D.S. al Coda")
	check(order.call([{}, {"fine": true}, {"dacapo": true}]) == [0, 1, 2, 0, 1], "D.C. al Fine")


func test_musicxml() -> void:
	var xml := """<?xml version="1.0"?><!DOCTYPE score-partwise PUBLIC "x" "y"><score-partwise><movement-title>T &amp; U</movement-title><part id="P1">
	<measure number="1"><attributes><divisions>2</divisions><key><fifths>-1</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time></attributes>
	<harmony><root><root-step>F</root-step></root><kind>major</kind></harmony>
	<note><grace/><pitch><step>A</step><octave>4</octave></pitch><staff>1</staff></note>
	<note><pitch><step>B</step><alter>-1</alter><octave>4</octave></pitch><duration>8</duration><tie type="start"/><staff>1</staff></note>
	<note><chord/><pitch><step>D</step><octave>5</octave></pitch><duration>8</duration><staff>1</staff></note>
	<backup><duration>8</duration></backup><note><pitch><step>F</step><octave>2</octave></pitch><duration>8</duration><staff>2</staff></note></measure>
	<measure number="2"><direction><direction-type><metronome><beat-unit>half</beat-unit><per-minute>60</per-minute></metronome></direction-type></direction>
	<note><pitch><step>B</step><alter>-1</alter><octave>4</octave></pitch><duration>4</duration><tie type="stop"/><staff>1</staff></note></measure></part></score-partwise>"""
	var s = MusicXml.read(xml.to_utf8_buffer())
	check(s is Dictionary, "reads MusicXML")
	if not s is Dictionary:
		return
	check(s.title == "T & U", "title with an entity")
	var b = s.notes.filter(func(n): return n.s == "B♭")
	check(b.size() == 1 and b[0].d == 6.0 and b[0].m == 70, "a tie across the barline makes one note")
	check(s.notes.filter(func(n): return n.h == 1).size() == 1, "staff two is the left hand")
	check(s.notes.any(func(n): return n.s == "A" and n.d < 0.2), "grace note")
	check(s.chords[0][3] == "F" and s.tempos[-1][1] == 120.0, "chord symbol and half-note tempo")
	check(MusicXml.read("<html/>".to_utf8_buffer()) is String and MusicXml.read(PackedByteArray([1, 2, 3])) is String, "refuses other files")
	var utf16 := PackedByteArray([0xFF, 0xFE])
	utf16.append_array(xml.to_utf16_buffer())
	check(MusicXml.read(utf16) is Dictionary, "reads UTF-16")
	var zip := ZIPPacker.new()
	zip.open("user://t.mxl")
	zip.start_file("META-INF/container.xml")
	zip.write_file('<container><rootfiles><rootfile full-path="a/score.xml"/></rootfiles></container>'.to_utf8_buffer())
	zip.close_file()
	zip.start_file("a/score.xml")
	zip.write_file(xml.to_utf8_buffer())
	zip.close_file()
	zip.close()
	check(App.read_sheet("user://t.mxl") is Dictionary, "reads compressed MusicXML")
	DirAccess.remove_absolute("user://t.mxl")


func midi_file(tracks: Array) -> PackedByteArray:
	var b := "MThd".to_ascii_buffer() + PackedByteArray([0, 0, 0, 6, 0, 1, 0, tracks.size(), 0, 96])
	for t in tracks:
		var d := PackedByteArray(t) + PackedByteArray([0, 0xFF, 0x2F, 0])
		b += "MTrk".to_ascii_buffer() + PackedByteArray([0, 0, d.size() >> 8, d.size() & 255]) + d
	return b


func test_midi() -> void:
	# Tempo 120 to 60, 3/4, G major; two hands; running status; note-on with speed 0 as note-off.
	var meta := [0, 0xFF, 0x51, 3, 0x0F, 0x42, 0x40, 0, 0xFF, 0x58, 4, 3, 2, 24, 8, 0, 0xFF, 0x59, 2, 1, 0]
	var right := [0, 0x90, 78, 80, 96, 78, 0, 0, 79, 80, 96, 79, 0]
	var left := [0, 0x91, 43, 80, 0x81, 0x40, 0x81, 43, 0]
	var s = MidiFile.read(midi_file([meta, right, left]))
	check(s is Dictionary, "reads MIDI")
	if s is Dictionary:
		check(s.notes.size() == 3 and s.notes.filter(func(n): return n.h == 1).size() == 1, "tracks become hands")
		check(s.notes.any(func(n): return n.s == "F♯" and n.d == 1.0), "key signature and running status")
		check(s.bars[0][1] == 3.0 and s.tempos[-1][1] == 60.0, "time signature and tempo")
	var one = MidiFile.read(midi_file([[0, 0x90, 40, 80, 0, 47, 80, 0, 72, 80, 0, 76, 80, 96, 40, 0, 0, 47, 0, 0, 72, 0, 0, 76, 0]]))
	check(one is Dictionary and one.notes.map(func(n): return n.h) == [1, 1, 0, 0], "one track is split by pitch")
	check(MidiFile.read("nope".to_ascii_buffer()) is String, "refuses other files")
	var cut := midi_file([meta, right])
	for n in range(14, cut.size(), 3):
		MidiFile.read(cut.slice(0, n))
	check(true, "survives cut-off files")


func test_builtin_songs() -> void:
	check(App.list_songs().size() >= 4, "built-in songs load")
	var elise := song("Für Elise")
	check(elise.bars.size() == 18, "first and second endings are played out")
	for s in App.list_songs():
		for d in App.DIFFS.Virtuoso:
			for h in 3:
				var a := App.arrange(s, d, h)
				if s.dir == "":
					check(a.notes.size() > 0, "%s %s hand %d has notes" % [s.title, d, h])
				check(range(1, a.notes.size()).all(func(i): return a.notes[i].t >= a.notes[i - 1].t), "notes in order")


## Names the chords of whole songs, where they begin and what is in them.
func test_harmony() -> void:
	var said := func(chords: Array) -> String: return " ".join(chords.map(func(c): return c.name))
	var of := func(title: String) -> Array:
		var s := song(title)
		return Harmony.of(s, App.arrange(s, "Hard", 2).sheet.tempo)
	var canon: Array = of.call("Canon")
	check(said.call(canon.slice(0, 8)) == "D A Bm F♯m G D G A", "the eight chords of the Canon: " + said.call(canon.slice(0, 8)))
	var bars: Array = App.arrange(song("Canon"), "Hard", 2).bars
	check(canon[2].t == bars[1].t and absf(canon[2].end - canon[3].t) < 0.001 and canon[3].t > bars[1].t and canon[3].t < bars[2].t, "each from its beat to the next one")
	var prelude: String = said.call(of.call("Prelude").slice(0, 8))
	check(prelude == "C Dm7/C G7/B C Am/C D7/C G/B Cmaj7/B", "the bass is named where it is not the root: " + prelude)
	check(said.call(of.call("Twinkle").slice(0, 6)) == "C F C F C G", "a tune over the chord does not change its name: " + said.call(of.call("Twinkle").slice(0, 6)))
	check(said.call(of.call("Für").slice(0, 3)) == "Am E Am", "a tune alone is no chord")
	for s in App.list_songs():
		var list := Harmony.of(s, App.arrange(s, "Hard", 2).sheet.tempo)
		check(list and range(1, list.size()).all(func(i): return list[i].t > list[i - 1].t and list[i].end > list[i].t and list[i].name != "") and list.all(func(c): return c.root in c.tones), "%s has chords, one after the other" % s.title)
	# Written out by hand: beat, length, keys.
	var made := func(fifths: int, count: int, parts: Array) -> Array:
		var notes := []
		for part in parts:
			for m in part[2]:
				notes.append({"b": float(part[0]), "d": float(part[1]), "m": m, "h": 0, "s": ""})
		return Harmony.find(notes, range(count).map(func(i): return [i * 4.0, 4.0, 4.0, 1.0, i + 1]), [[0.0, fifths]])
	var over := func(at: float, keys: Array) -> Array:  # a bass, and two halves of a chord in turns
		var out := [[at, 2, [keys[0]]], [at + 2, 2, [keys[0]]]]
		for i in 4:
			out.append([at + i, 0.5, keys[1]])
			out.append([at + i + 0.5, 0.5, keys[2]])
		return out
	var got: Array = made.call(-5, 4, over.call(0, [34, [58, 70], [61, 65]]) + over.call(4, [32, [56, 68], [61, 65]]) + over.call(8, [29, [56, 68], [61, 65]]) + over.call(12, [30, [58, 66], [61, 65]]))
	check(said.call(got) == "B♭m D♭/A♭ D♭/F G♭maj7" and got.map(func(c): return c.b) == [0.0, 4.0, 8.0, 12.0], "broken chords in flats: " + said.call(got))
	check(got[1].tones == [1, 5, 8] and got[1].bass == 8 and got[3].tones == [6, 10, 1, 5], "with their notes from the root upwards")
	got = made.call(-2, 4, [[0, 4, [39, 51]], [4, 4, [41, 53]], [8, 4, [43, 55]], [12, 2, [46, 58]], [14, 2, [45, 57]]])
	check(said.call(got) == "(E♭) (F) (Gm) (B♭) (F/A)" and got.all(func(c): return c.bare), "a bass alone stands for the chord of the key, in brackets: " + said.call(got))
	got = made.call(0, 4, [[0, 4, [48, 55]], [4, 4, [57, 64]], [12, 4, [57, 64]]])
	check(said.call(got) == "C Am Am" and got[1].end <= 8.0 and got[2].b == 12.0, "the key fills in a third, and a rest ends a chord: " + said.call(got))
	got = made.call(0, 2, [[0, 1, [48, 60, 64, 67]], [1, 1, [43, 60, 64]], [2, 1, [48, 60, 64, 67]], [3, 1, [43, 60, 64]], [4, 1, [47, 59, 62, 67]], [5, 1, [43, 59, 62]], [6, 1, [47, 59, 62, 67]], [7, 1, [43, 59, 62]]])
	check(got.size() == 2 and got[0].name == "C" and got[1].root == 7, "a bass that goes up and down is one chord: " + said.call(got))
	check(made.call(0, 2, []).is_empty(), "nothing is no chord")
	check(Harmony.key_name(10, -2) == "B♭" and Harmony.key_name(4, -5) == "E" and Harmony.key_name(5, 7) == "F", "white keys keep their letters")
	# Printed in the sheet.
	var g := Harmony.printed({"b": 0.0, "d": 4.0, "pos": 1, "triad": "maj", "name": "G/B"})
	check(g.tones == [7, 11, 2] and g.bass == 11 and g.root == 7, "a chord symbol with its bass")
	check(Harmony.printed({"b": 0.0, "d": 4.0, "pos": 3, "triad": "min", "name": "Am7"}).tones == [9, 0, 4, 7], "and one with a seventh")
	# Bars for practice take what sounds in them.
	var whole := App.arrange(song("Ode"), "Easy", 2)
	whole.chords = [{"t": 0.0, "end": whole.bars[2].t, "name": "C"}, {"t": whole.bars[2].t, "end": whole.bars[3].t, "name": "G"}]
	var part := Section.cut(whole, 1, 2)
	check(part.chords.slice(0, 3).map(func(c): return c.name) == ["C", "G", "C"] and part.chords[0].t == 0.0 and absf(part.chords[2].t - part.period) < 0.001, "a chord that began before the bars is there from their start")
	# On the screen.
	var before: Dictionary = App.settings.duplicate()
	App.song = song("Canon")
	for how in [["Virtuoso", "Hard", true], ["Virtuoso", "Easy", false], ["Arcade", "Easy", true]]:
		App.settings.merge({"mode": how[0], "diff": how[1], "sheet": how[2], "chords": true}, true)
		var game: Control = load("res://scenes/game.tscn").instantiate()
		add_child(game)
		await get_tree().process_frame
		check(game._band.at() == 0 and game._band.offset_top == (game._strip.offset_bottom if how[2] else game.HEADER) and Stage.clear_top == game._band.offset_bottom / game.size.y, "%s %s: the chords are under the sheet" % how.slice(0, 2))
		game._band.now = game.chart.chords[3].t + 0.1
		check(game._band.at() == 3 and game._band.letters(game.chart.chords[3]) == ["F♯", "A", "C♯"], "and go along with the song")
		game.free()
	App.settings.chords = false
	var plain: Control = load("res://scenes/game.tscn").instantiate()
	add_child(plain)
	check(plain._band == null and plain.chart.chords.is_empty(), "they can be turned off")
	plain.free()
	App.settings.merge(before, true)
	App.song = {}


func test_difficulties() -> void:
	var elise := App.arrange(song("Für Elise"), "Easy", 0)
	check(elise.notes.all(func(n): return not n.s.begins_with("C♯")), "Für Elise stays in A minor")
	var p := song("Prelude")
	var easy := App.arrange(p, "Easy", 2)
	var got: Array = easy.chords.map(func(c): return c.name)
	print("Prelude chords: ", " ".join(got))
	check(got.slice(0, 8) == ["C", "Dm7", "G7", "C", "Am", "D7", "G", "Cmaj7"], "finds the Prelude's chords")
	check(got[-1] == "C", "ends on C")
	var ode := song("Ode")
	check(names(App.arrange(ode, "Easy", 1).notes.slice(0, 2)) == "C3 G2", "Easy left hand plays roots")
	check(names(App.arrange(ode, "Easy", 0).notes.slice(0, 3)) == "C4 E4 G4", "Easy right hand plays plain chords")
	var mel: Array = App.arrange(ode, "Medium", 0).notes
	check(names(mel.slice(0, 8)) == "E4 E4 F4 G4 G4 F4 E4 D4", "Medium right hand keeps the tune")
	check(mel.size() < App.arrange(ode, "Hard", 0).notes.size(), "Medium leaves out the quick notes")
	var both := App.arrange(ode, "Medium", 2)
	check(both.notes.size() == mel.size() + App.arrange(ode, "Medium", 1).notes.size(), "both hands is the sum of the two")
	var hard := App.arrange(ode, "Hard", 0)
	check(hard.rest.size() > 0 and hard.rest.all(func(n): return n.h == 1), "the game plays the other hand")
	check(App.arrange(ode, "Hard", 2).rest.is_empty(), "nothing is left over when playing everything")
	ode["swap"] = true
	check(App.arrange(ode, "Hard", 1).notes.size() == hard.notes.size(), "swapping hands")


func test_arcade() -> void:
	var ode := song("Ode")
	check(names(App.arrange(ode, "Easy", 2, "Arcade").notes.slice(0, 4)) == "E4 E4 F4 G4", "Arcade starts with the tune")
	for s in App.list_songs().filter(func(x): return x.dir == ""):
		var moments := {}
		var twos := {}
		var sizes := {}
		var all := App.arrange(s, "Hard", 2)
		for d in App.DIFFS.Arcade:
			var a := App.arrange(s, d, 2, "Arcade")
			var what := "%s, Arcade %s" % [s.title, d]
			check(a.fold and a.notes.all(func(n): return n.m >= 60 and n.m <= 71 and posmod(n.m - n.o, 12) == 0), what + " keeps the letters in one octave")
			check(a.notes.all(func(n): return n.h == 0), what + " has no hands")
			var ends := {}
			var clear := true
			var times := []
			var keys := []
			for n in a.notes:
				clear = clear and n.t > ends.get(n.m, -1.0)
				ends[n.m] = n.t + n.d
				if times.is_empty() or n.t - times[-1] > 0.02:
					times.append(n.t)
					keys.append(0)
				keys[-1] += 1
			check(clear, what + " never has two notes on one key at once")
			var nearest: float = range(1, times.size()).map(func(i): return times[i] - times[i - 1]).min()
			if d == "Easy" or d == "Medium":
				check(keys.max() == 1 and range(1, a.notes.size()).all(func(i): return a.notes[i].t >= a.notes[i - 1].t + a.notes[i - 1].d - 0.001), what + " asks for one key at a time")
			if d == "Hard":
				check(keys.max() == 2, what + " asks for two keys at most")
			if d != "Expert":
				check(nearest > (0.25 if d == "Easy" else 0.18), what + " leaves time between notes: %.2f" % nearest)
			else:
				check(a.notes.size() + a.rest.size() == all.notes.size(), what + " plays the whole song between player and game")
			moments[d] = times.size()
			twos[d] = keys.filter(func(k): return k > 1).size()
			sizes[d] = a.notes.size()
		print("%-34s %s, %d and %d moments with two keys" % [s.title, sizes.values(), twos.Hard, twos.Expert])
		check(moments.Easy <= moments.Medium and moments.Medium == moments.Hard and moments.Hard <= moments.Expert, s.title + ": every level has more to play: %s" % moments)
		check(moments.Medium >= 0.7 * moments.Expert, s.title + ": Medium has almost every note: %s" % moments)
		check(twos.Hard * 20 >= moments.Hard and (sizes.Hard <= sizes.Expert or twos.Expert < 0.1 * moments.Expert), s.title + ": Hard has a second key now and then, and adds none that the song has not, unless it has next to none")


func test_keyboard_size() -> void:
	var p := song("Prelude")
	for lim in [[36, 84], [36, 96]]:
		var a := Arranger.arrange(p, "Hard", 2, lim[0], lim[1])
		check(a.notes.all(func(n): return n.m >= lim[0] and n.m <= lim[1]), "notes move onto a small keyboard")
	for d in ["Easy", "Medium"]:
		check(Arranger.arrange(p, d, 1).notes.all(func(n): return n.m >= 36), "roots fit a small keyboard")


func note(t: float, m: int, d := 0.5) -> Dictionary:
	return {"t": t, "m": m, "d": d, "h": 0, "s": ""}


func test_judge() -> void:
	var j := Judge.new([note(1, 60), note(1, 64), note(2, 62)])
	j.press(60, 1.02)
	j.press(64, 0.9)
	check(j.counts == [1, 1, 0], "perfect and good")
	j.press(61, 1.5)
	check(j.wrong == 1 and j.streak == 0, "a wrong key breaks the streak")
	j.update(2.3)
	check(j.misses == 1 and j.finished(), "a missed note")
	check(j.accuracy() < 0.5, "wrong keys lower accuracy")
	var o := Judge.new([note(1, 60)], [note(1, 48)])
	o.press(48, 1.0)
	check(o.wrong == 0, "playing the other hand as well is fine")
	var r := Judge.new([note(1.0, 60), note(1.15, 60)])
	r.press(60, 1.0)
	r.press(60, 1.16)
	check(r.counts == [2, 0, 0], "quick repeats of one key")
	var idle := Judge.new([note(1, 60), note(2, 62)])
	idle.press(65, -1.0)
	idle.press(60, 0.5)
	check(idle.wrong == 0, "keys tried during the count-in do not count")
	idle.press(65, 0.9)
	check(idle.wrong == 1, "a wrong key at the first note does")
	idle.press(60, 1.0)
	idle.press(62, 2.0)
	idle.press(62, 2.1)
	check(idle.wrong == 1 and idle.streak == 2, "nor do keys after the last note")
	var slow := Judge.new([note(1, 60)], [], false, 0.5)
	slow.press(60, 1.03)
	check(slow.counts[0] == 1, "timing is judged in real time at half speed")

	var w := Judge.new([note(1, 60), note(1, 64), note(2, 62)], [], true)
	check(w.update(5.0) == 1.0, "waits at the first chord")
	w.press(62, 1.0)
	check(w.wrong == 1, "the next note is not accepted early")
	w.press(60, 1.0)
	check(w.update(5.0) == 1.0, "waits for the whole chord")
	w.press(64, 1.0)
	check(w.update(1.5) == 1.5 and w.update(5.0) == 2.0, "then moves on")
	w.press(62, 1.85)
	check(w.finished() and w.update(9.0) == 9.0, "slightly early is fine")


func test_report() -> void:
	var notes := []
	for i in 16:
		var n := note(i * 0.5, 60 + (i % 2) * 6)
		n.s = "F♯" if i % 2 else "C"
		n.h = i % 2
		notes.append(n)
	var bars := range(4).map(func(i): return {"t": i * 2.0, "n": i + 1})
	var j := Judge.new(notes)
	var wrong := []
	j.wrong_key.connect(func(m): wrong.append({"t": 5.5, "m": m}))
	for i in 16:
		j.update(i * 0.5)
		if i == 11:
			j.press(65, 5.5)
		elif not (i > 7 and i % 2):
			j.press(notes[i].m, i * 0.5 + 0.04)
	j.update(20)
	check(is_equal_approx(j.hit_rate(), 0.75), "hit percentage")
	var r := Report.read(j, bars, wrong)
	check(r.hits == 12 and r.misses == 4 and r.wrong == 1 and r.notes == 16, "counts")
	check(r.parts.size() == 4 and r.parts[0].good == 1.0 and r.parts[2].good < 0.6, "finds the weak bars")
	check(r.letters.size() == 1 and r.letters[0].name == "F♯" and r.letters[0].missed == 4 and r.letters[0].of == 8, "finds the note missed most")
	check(absf(r.timing.mean - 40.0) < 0.5, "late by 40 ms")
	check(r.hands[0] == 1.0 and r.hands[1] == 0.5, "hands apart")
	check(r.advice.contains("bar 3") and r.advice.contains("left hand"), "advice names the bar and the hand: " + r.advice)
	check(r.lost == [["missed notes", 23], ["extra keys", 6]] and roundi(r.accuracy * 100) == 71, "says where the rest went: %s" % str(r.lost))
	check(r.delay == 0, "no correction offered when it would not help")
	# The run in the photo: every note hit, on a screen that is 60 ms behind.
	var tv := Judge.new(range(57).map(func(i): return note(i * 0.5, 60)))
	for i in 57:
		tv.press(60, i * 0.5 + 0.06 + [-0.05, 0.03, 0.06, -0.02, -0.02][i % 5])
	var late := Report.read(tv, bars, [])
	check(late.delay == 60 and late.corrected > late.accuracy + 0.05, "a steady delay is found: %d ms, %.2f to %.2f" % [late.delay, late.accuracy, late.corrected])
	check(late.lost.size() == 1 and late.lost[0] == ["timing", 100 - roundi(late.accuracy * 100)], "and all that is missing is timing")
	check(late.advice.contains("60 ms late") and not late.advice.contains("bar"), "and it does not blame the bars: " + late.advice)
	var loose := Judge.new(range(40).map(func(i): return note(i * 0.5, 60)))
	for i in 40:
		loose.press(60, i * 0.5 + (0.12 if i % 2 else -0.06))
	check(Report.read(loose, bars, []).delay == 0, "scattered timing is not taken for a delay")
	var clean := Judge.new([note(1, 60)])
	clean.press(60, 1.0)
	check(Report.read(clean, bars, []).advice.begins_with("Clean"), "praise for clean playing")
	check(Report.read(Judge.new([note(1, 60)], [], true), [], []).parts.is_empty(), "a report without bars")


func test_scores() -> void:
	var data := {}
	var easy := Scores.way("Arcade", "Easy", 0)
	check(easy == Scores.way("Arcade", "Easy", 2) and Scores.way("Virtuoso", "Hard", 0) != Scores.way("Virtuoso", "Hard", 2), "hands count apart in Virtuoso only")
	var run := func(score: int, accuracy: float, notes := 57) -> Dictionary: return {"score": score, "accuracy": accuracy, "streak": 20, "notes": notes}
	check(Scores.add(data, "Ode", easy, 100, run.call(13375, 0.906)).first, "the first run")
	var b := Scores.add(data, "Ode", easy, 100, run.call(12000, 0.95))
	check(not b.score and b.accuracy and int(b.before.score) == 13375, "better accuracy with fewer points")
	check(Scores.best(data, "Ode", easy, 100).score == 13375 and Scores.percent(Scores.best(data, "Ode", easy, 100)) == 95, "each best is kept")
	b = Scores.add(data, "Ode", easy, 70, run.call(18000, 1.0))
	check(b.first and Scores.best(data, "Ode", easy, 100).score == 13375, "a slow run does not replace a full-speed best")
	check(Scores.fastest(data, "Ode", easy).speed == 100, "and the fastest comes first")
	# As it comes back from the file.
	data = JSON.parse_string(JSON.stringify(data))
	b = Scores.add(data, "Ode", easy, 100, run.call(13376, 0.951))
	check(b.score and not b.accuracy and Scores.runs(data) == 4, "the same after saving, and 95% is not beaten by 95%")
	check(Scores.best(data, "Ode", easy, 100, 60).is_empty() and Scores.add(data, "Ode", easy, 100, run.call(10, 0.1, 60)).first, "a changed song starts over")
	check(int(Scores.best(data, "Ode", easy, 100, 57).score) == 13376 and Scores.best(data, "Ode", easy, 100).score == 10 and Scores.runs(data) == 5, "but what was reached on the other notes is kept")
	data = JSON.parse_string(JSON.stringify(data))
	check(Scores.worth(data, "Ode", easy, 100, run.call(13000, 0.9)) == 3250, "so going back to them is a replay")
	# The total: 13375 + a quarter of 12000 + 70% of 18000 + 13376 + 10 for the changed song.
	check(Scores.total(data) == 13375 + 3000 + 12600 + 13376 + 10, "new bests count in full, replays a quarter: %d" % Scores.total(data))
	check(Scores.worth(data, "Ode", easy, 60, run.call(18000, 1.0)) == 2700, "going slower to score the same is a replay too")
	check(Scores.worth(data, "Ode", Scores.way("Virtuoso", "Easy", 2), 100, run.call(100, 1.0)) == 200, "Virtuoso counts double")
	check(Scores.rank(Scores.step(0)) == "Beginner I" and Scores.rank(Scores.step(4999)) == "Beginner I" and Scores.rank(Scores.step(5000)) == "Beginner II", "the first ranks")
	check(Scores.rank(Scores.step(30000)) == "Student I" and Scores.rank(Scores.step(9e9)) == "Maestro III", "and the others")
	check(Scores.STEPS.size() == Scores.RANKS.size() * 3, "three steps for every rank")
	b = Scores.add(data, "Ode", easy, 100, run.call(14000, 0.9))
	check(b.changed and b.score and int(b.before.score) == 13376 and Scores.best(data, "Ode", easy, 100).score == 14000 and int(Scores.best(data, "Ode", easy, 100, 60).score) == 10 and Scores.runs(data) == 6, "and both go on side by side")
	check(data.songs.Ode[easy]["100"].others.size() == 1 and not data.songs.Ode[easy]["100"].others[0].has("others"), "each once")
	# Arcade Hard is Expert since there are four levels.
	var old := {"total": 500, "songs": {"Ode": {"Arcade Hard": {"100": {"score": 9, "accuracy": 1.0, "streak": 1, "notes": 101, "runs": 2}}, "Arcade Medium": {}, "Virtuoso Hard, both hands": {}}}}
	check(Scores.open(old) and old.songs.Ode.keys() == ["Arcade Medium", "Virtuoso Hard, both hands", "Arcade Expert"] and Scores.best(old, "Ode", "Arcade Expert", 100, 101).score == 9 and old.total == 500, "results on Hard move to Expert")
	Scores.add(old, "Ode", "Arcade Hard", 100, run.call(5, 1.0))
	check(not Scores.open(old) and old.songs.Ode.has("Arcade Hard") and int(old.songs.Ode["Arcade Expert"]["100"].score) == 9, "once")
	check(not Scores.open({}), "and somebody new has nothing to move")
	check(Scores.points(13375) == "13,375" and Scores.points(950) == "950" and Scores.points(1234567) == "1,234,567", "points are easy to read")


## What the menu says beside the speed.
func test_best_in_menu() -> void:
	App.song = song("Ode")
	App.settings.merge({"mode": "Arcade", "diff": "Medium", "tempo": 1.0, "wait": false, "recording": true}, true)
	var notes: int = App.arrange(App.song, "Medium", 2, "Arcade").notes.size()
	var id := Scores.song_key(App.song)
	var said := []
	for n in [0, notes + 7, notes]:
		App.scores = {}
		if n:
			Scores.add(App.scores, id, "Arcade Medium", 100, {"score": 4200, "accuracy": 0.71, "streak": 9, "notes": n})
		var menu: Control = load("res://scenes/menu.tscn").instantiate()
		add_child(menu)
		said.append(menu._best.text)
		menu.queue_free()
		await get_tree().process_frame
	App.scores = {}
	check(said == ["No score yet", "Best with other notes: 4,200 points", "Best: 4,200 points, 71%"], "the menu says what there is: %s" % [said])


## A whole run through the game screen, then a better one.
func test_keeping_scores() -> void:
	App.scores = {}
	App.song = song("Hot Cross")
	App.demo = false
	App.settings.merge({"mode": "Arcade", "diff": "Easy", "tempo": 1.0, "wait": false, "recording": false, "offset_ms": 0.0}, true)
	var said := []
	for late in [0.1, 0.0]:
		var game: Control = load("res://scenes/game.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		for n in game.judge.notes:
			game.judge.press(n.m, n.t + late)
		game._finish()
		said.append(" ".join(game._overlay.find_children("*", "Label", true, false).map(func(l): return l.text)) + " ".join(game._overlay.find_children("*", "Button", true, false).map(func(b): return b.text)))
		game.queue_free()
		await get_tree().process_frame
	Synth.silence()
	check(said[0].contains("First score saved") and said[1].contains("New best score! Before: "), "the report says so: " + said[1])
	var id := Scores.song_key(App.song)
	var saved: Dictionary = on_disk().scores
	check(Scores.percent(Scores.best(saved, id, "Arcade Easy", 100)) == 100, "and the best is on disk")
	check(said[0].contains("+$") and said[0].contains("the bedroom") and Purse.money(saved) > 10 and Purse.money(saved) < 60 and Career.best(saved, 0) >= 3, "with the money: $%d" % Purse.money(saved))
	# The longest report: a new rank, a new place, a steady delay and three weak notes.
	App.scores = {}
	Career.open(App.scores)
	App.scores.career.fame[0] = 40.0
	App.song = song("Amazing")
	App.settings.merge({"mode": "Virtuoso", "diff": "Hard", "hand": 2}, true)
	var full: Control = load("res://scenes/game.tscn").instantiate()
	add_child(full)
	full.set_process(false)
	for i in full.judge.notes.size():
		var n: Dictionary = full.judge.notes[i]
		if i % 9 == 8:
			full.judge.press(n.m + 1, n.t)
		else:
			full.judge.press(n.m, n.t + 0.06 + 0.01 * (i % 3))
		full.judge.update(n.t)
	for i in 200:
		full._audience.update(1.0, 1.0, 1.0, 0.1, 0.3)
	full.set_anchors_preset(Control.PRESET_TOP_LEFT)
	full.size = Vector2(1280, 660)
	full._finish()
	for i in 3:
		await get_tree().process_frame
	var panel: Control = full._overlay.get_child(0)
	var place := full.get_global_transform().affine_inverse() * panel.get_global_transform() * Rect2(Vector2.ZERO, panel.size)
	check(full._offer == 1 and full._overlay.find_children("*", "Button", true, false).size() == 5, "a new place is offered")
	check(panel.size.y > full.size.y and place.position.y > -1.0 and place.end.y < full.size.y + 1.0, "and the longest report fits on the screen: %s, scaled by %.2f" % [place, panel.scale.y])
	full.queue_free()
	Synth.silence()
	App.scores = on_disk().scores
	App.song = song("Hot Cross")
	App.settings.merge({"mode": "Arcade", "diff": "Easy"}, true)
	var before := Scores.runs(App.scores)
	App.settings.wait = true
	var game: Control = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	for n in game.judge.notes:
		game.judge.press(n.m, n.t)
	game._finish()
	game.queue_free()
	App.settings.wait = false
	check(Scores.runs(App.scores) == before, "waiting runs are not kept")
	var bar := RankBar.new(4000)
	add_child(bar)
	var ranks := [0]
	bar.reached.connect(func(): ranks[0] += 1)
	bar._move(4900.0)
	bar._move(5100.0)
	bar._move(16000.0)
	check(ranks[0] == 1, "one celebration, however many ranks a run brings")
	bar.queue_free()
	await get_tree().process_frame


func test_chord_sheets() -> void:
	var text := "Some Song Chords by Somebody\nC  G  Am\n\n[Intro]\nC  G/B  Am7 x2\n\n[Verse 1]\nF#m           Bb\nA line of words about a day\n| Dsus4 | N.C. |\nTempo 110 bpm\n"
	var s = ChordSheet.read(text)
	check(s is Dictionary, "reads chords over words")
	if s is Dictionary:
		check(s.chords.map(func(c): return c[3]) == ["C", "G/B", "Am7", "C", "G/B", "Am7", "F♯m", "B♭", "Dsus4"], "chords, repeats and sections")
		check(s.title == "Some Song" and s.tempos[0][1] == 110.0, "title and tempo")
		var a := App.arrange(s, "Easy", 2)
		check(a.notes.size() == 36, "chord sheets play on Easy")
		check(App.arrange(s, "Easy", 2, "Arcade").notes.size() == 9, "and one root at a time in Arcade")
		var broken: Array = App.arrange(s, "Medium", 2, "Arcade").notes
		check(broken.size() == 36 and range(1, 36).all(func(i): return broken[i].t > broken[i - 1].t) and names(broken.slice(0, 4)) == "C4 E4 G4 E4", "one key of the chord after the other on Medium there: %d, %s" % [broken.size(), names(broken.slice(0, 4))])
		check(App.arrange(s, "Hard", 2, "Arcade").notes.size() == 27 and App.arrange(s, "Expert", 2, "Arcade").notes.is_empty(), "plain chords on Hard, and nothing for Expert")
		check(App.arrange(s, "Hard", 2).notes.is_empty(), "and hold nothing for Hard")
	var pro = ChordSheet.read("[G]Words and [Em7]more words here\n[D]again")
	check(pro is Dictionary and pro.chords.size() == 3, "chords in brackets")
	check(ChordSheet.read("Dear diary, a day.\nAm I late? Add a note.") is String, "plain text is not music")
	check(ChordSheet.read("e|---0---3---|\nB|---1---0---|\nG|---0---0---|\nD|---2---0---|\nA|---3---2---|\nE|-------3---|") is String, "guitar tab is refused")


func test_recording() -> void:
	var taps := []
	for i in 12:
		taps.append([i, 3.0 + i * 2.0 + (0.03 if i % 2 else -0.03)])
	var chart := {"bars": range(40).map(func(i): return {"t": i * 1.9, "n": i + 1})}
	var s := Recording.sync({"taps": taps}, chart)
	check(absf(Recording.to_audio(s, 0) - 3.0) < 0.05, "bar one lands on its tap")
	check(absf(Recording.to_audio(s, 1.9 * 30) - 63.0) < 0.6, "the tempo carries on after the last tap")
	taps[0][1] -= 0.35
	check(absf(Recording.to_audio(Recording.sync({"taps": taps}, chart), 0) - 3.0) < 0.06, "a hasty first tap has no say")
	check(range(60).all(func(t): return absf(Recording.to_score(s, Recording.to_audio(s, t)) - t) < 0.001), "the two clocks agree both ways")


## Plays a chart with plain tones, unevenly, and says when each second of it comes.
func _play_to_file(chart: Dictionary, path: String, up: int, extra: Array = []) -> Callable:
	var when := func(t: float): return 0.7 + t * 1.1 + 0.25 * sin(t / 5.0)
	var rate := 16000
	var x := PackedFloat32Array()
	x.resize(int((when.call(chart.length) + 1.0) * rate))
	for n in chart.notes + extra:
		var from := int(when.call(n.t) * rate)
		var f := TAU * 440.0 * pow(2.0, (n.m + up - 69) / 12.0) / rate
		for i in int(minf(n.d + 0.1, 0.8) * rate):
			x[from + i] += (sin(f * i) + 0.4 * sin(2.0 * f * i)) * exp(-3.0 * i / rate) * minf(1.0, i / 40.0)
	var d := PackedByteArray()
	d.resize(x.size() * 2)
	for i in x.size():
		d.encode_s16(i * 2, int(clampf(x[i] * 0.12, -1.0, 1.0) * 32767))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.data = d
	s.save_to_wav(path)
	return when


func _wait_for(page: Control) -> void:
	for i in 600:
		page._process(0.0)
		if page._state != page.FIND:
			return
		OS.delay_msec(50)


func test_matcher() -> void:
	var chart := App.arrange(song("Twinkle"), "Hard", 2)
	var places := Recording.places(chart, 1)
	var look := func(up: int, c: Dictionary) -> Array:
		var when := _play_to_file(chart, "user://played.wav", up)
		var m := Matcher.new()
		m.start(Recording.load_file("user://played.wav"), c, Recording.places(c, 1))
		while not m.result:
			OS.delay_msec(20)
		m.stop()
		return [m.result, when]
	var r: Array = look.call(0, chart)
	var off: Array = r[0].taps.map(func(p): return absf(p[1] - r[1].call(Recording.time_of(chart, p[0]))))
	check(r[0].sure and r[0].key == 0 and r[0].taps.size() == places.size(), "finds the song in the recording: %s" % [r[0].fit])
	check(off.max() < 0.05, "and every bar to within %d ms" % (off.max() * 1000))
	check(absf(r[0].end - chart.length) < 0.01 and r[0].doubt.is_empty(), "all of it")
	r = look.call(-3, chart)
	off = r[0].taps.map(func(p): return absf(p[1] - r[1].call(Recording.time_of(chart, p[0]))))
	check(r[0].sure and r[0].key == -3 and off.max() < 0.05, "also in another key: %s, %d ms" % [r[0].key, off.max() * 1000])
	# The recording leaves out the first eight bars.
	var part := Section.begin_at(chart, 8)
	var later: Array = part.notes.map(func(n): var c: Dictionary = n.duplicate(); c.t -= chart.bars[8].t; return c)
	var from_eight := _play_to_file({"notes": later, "length": chart.length - chart.bars[8].t}, "user://played.wav", 0)
	var m2 := Matcher.new()._find(Recording.load_file("user://played.wav"), chart.notes.map(func(n): return [n.t, n.d, n.m]), chart.length, PackedFloat64Array(chart.bars.map(func(b): return b.t)))
	off = range(8, chart.bars.size()).map(func(i): return absf(m2.seconds[i] - from_eight.call(chart.bars[i].t - chart.bars[8].t)))
	check(m2.sure and absf(m2.begin - chart.bars[8].t) < 3.0 and off.max() < 0.08, "notices that the recording begins later: at %.1f of %.1f, %d ms %s" % [m2.begin, chart.bars[8].t, off.max() * 1000, m2.fit])
	r = look.call(0, App.arrange(song("Greensleeves"), "Hard", 2))
	check(not r[0].sure, "says so if it is another song: %s" % [r[0].get("fit")])
	# A guitar that stays on a chord for bars and strikes far more often than
	# the sheet says, under a loud singer. Only the tempo leads through it.
	var strums := {"notes": [], "length": 28 * 2.4, "bars": range(28).map(func(i): return {"t": i * 2.4})}
	var more := []
	seed(3)
	for bar in 28:
		var chord: Array = [[57, 64, 69], [57, 62, 66], [57, 64, 69], [52, 59, 64]][bar / 4 % 4]
		for eighth in 6:
			var t := (bar * 6 + eighth) * 0.4
			var written: bool = eighth in [0, 1, 3, 4] if bar % 2 else eighth in [0, 2, 3, 5]
			for m in chord:
				if written:
					strums.notes.append({"t": t, "d": 0.4, "m": m})
				elif randf() < 0.7:
					more.append({"t": t, "d": 0.4, "m": m})
			if randf() < 0.7:
				more.append({"t": t + randfn(0.0, 0.08) + 0.1, "d": 0.5, "m": [69, 71, 73, 74, 76].pick_random()})
	var played := _play_to_file(strums, "user://played.wav", 0, more)
	var hands := range(6).map(func(i): return Vector2(i * 2.4, played.call(i * 2.4) + 0.05))
	for tapped in [[], hands]:
		var heard := Matcher.new()._find(Recording.load_file("user://played.wav"), strums.notes.map(func(n): return [n.t, n.d, n.m]), strums.length, PackedFloat64Array(strums.bars.map(func(b): return b.t)), tapped)
		off = range(28).map(func(i): return absf(heard.seconds[i] - played.call(i * 2.4)))
		check(heard.sure and off.max() < 0.08 and heard.doubt.is_empty(), "a tempo leads through strums that the sheet leaves out%s: %d ms %s %s" % [", with some taps" if tapped else "", off.max() * 1000, heard.fit, heard.doubt])
	# On the screen, and kept with the song.
	var keep := App.songs_dir
	App.songs_dir = "user://test_songs"
	DirAccess.make_dir_recursive_absolute(App.songs_dir)
	var s: Dictionary = App.import_sheet("res://songs/04_twinkle_twinkle.musicxml")
	var when := _play_to_file(chart, "user://played.wav", 0)
	Recording.attach(s, "user://played.wav")
	App.song = s
	var page: Control = load("res://scenes/line_up.tscn").instantiate()
	add_child(page)
	_wait_for(page)
	check(page._state == page.CHECK and page._found and page._news.begins_with("Found it") and not page._ways.visible, "ready to listen: " + page._hint.text)
	var at := func(p): return Recording.to_audio(page._sync, Recording.time_of(chart, p)) - when.call(Recording.time_of(chart, p))
	check(range(places.size()).all(func(p): return absf(at.call(float(p))) < 0.05), "the piano goes with it")
	page.correct(when.call(Recording.time_of(chart, 5.0)) + 0.03)
	check(absf(at.call(5.0)) < 0.05, "a tap that agrees changes nothing")
	page.correct(when.call(Recording.time_of(chart, 5.0)) + 0.2)
	check(absf(at.call(5.0) - 0.2) < 0.05 and absf(at.call(7.0) - 0.1) < 0.05 and absf(at.call(10.0)) < 0.05, "one that does not moves the bars around it")
	App.song["taps"] = page._taps
	App.song["found"] = true
	page.free()
	App.save_song(App.song)
	check(Recording.sync(App.read_json(s.dir.path_join("song.json")), chart).size() == s.taps.size(), "kept as found")
	# What an older version found is looked for again, beside the menu.
	s = App.song.duplicate(true)
	s["ear"] = Matcher.FINE_EAR
	check(not Recording.is_unheard(s), "a song it found well stays as it is")
	s["ear"] = Matcher.FINE_EAR - 1
	for p in s.taps:
		p[1] += sin(p[0])
	App.save_song(s)
	App.intake.renew([s])
	while App.intake._ear:
		await get_tree().process_frame
	s = App.read_json(s.dir.path_join("song.json")).merged({"dir": s.dir})
	var again := Recording.sync(s, chart)
	check(s.ear == Matcher.EAR and s.found and range(places.size()).all(func(p): return absf(Recording.to_audio(again, Recording.time_of(chart, p)) - when.call(Recording.time_of(chart, p))) < 0.05), "found again by a version that hears better")
	# Also a song that nobody has lined up yet. Its recording leaves out the first eight bars.
	_play_to_file({"notes": later, "length": chart.length - chart.bars[8].t}, "user://played.wav", 0)
	Recording.attach(s, "user://played.wav")
	check(Recording.is_unheard(s), "a new recording has not been listened to")
	App.intake.renew([s])
	while App.intake._ear:
		await get_tree().process_frame
	s = App.read_json(s.dir.path_join("song.json")).merged({"dir": s.dir})
	check(s.found and not Recording.is_unheard(s) and Recording.first_bar(s, chart) == 8, "lined up without a word, from bar %d on" % (Recording.first_bar(s, chart) + 1))
	App.settings.recording = true
	check(Recording.begins(s, chart, false) == 8 and Recording.begins(s, chart, true) == 0, "a run begins there too, but not when the game waits")
	App.settings.recording = false
	check(Recording.begins(s, chart, false) == 0, "or plays without the recording")
	App.song = s
	App.demo = false
	App.settings.merge({"mode": "Virtuoso", "diff": "Hard", "hand": 2, "tempo": 1.0, "wait": false, "recording": true}, true)
	var game: Control = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	check(is_equal_approx(game.now, chart.bars[8].t - 3.0) and game.judge.notes.size() == part.notes.size() and game._done() < 0.0, "the song starts where the recording does: at %.1f, %d notes" % [game.now, game.judge.notes.size()])
	game.now = chart.bars[8].t
	game._follow_recording()
	check(game._recording.playing and game._recording.get_playback_position() < 1.2, "and they play together: %.2f" % game._recording.get_playback_position())
	game.free()
	get_tree().paused = false
	App.section = {"from": 0, "to": 1, "speed": 1.0, "wait": false}
	game = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	check(game._from == 0.0 and game.judge.notes[0].t < 1.0, "bars before that can still be practiced")
	game.free()
	App.section = {}
	get_tree().paused = false
	Music.set_process(false)
	Music.stop()
	Music.play(s)
	for i in 120:
		Music._process(1.0 / 60)
	check(Music._recording.playing and Music.now > chart.bars[8].t - 1.5, "the menu plays the recording as well: %.1f" % Music.now)
	Music._recording.stop()
	Music._process(1.0 / 60)
	check(Music.now >= chart.length, "and goes on to the end when it stops early")
	Music.stop()
	Music.set_process(true)
	Synth.silence()
	for x in DirAccess.get_files_at(s.dir):
		DirAccess.remove_absolute(s.dir.path_join(x))
	DirAccess.remove_absolute(s.dir)
	DirAccess.remove_absolute(App.songs_dir)
	DirAccess.remove_absolute("user://played.wav")
	App.songs_dir = keep
	App.song = {}


func test_name_match() -> void:
	for f in [["Some Band - Broken Bells (Official Video) [aB3-x_9Qk]", "Broken Bells", "Some Band"], ["07 broken_bells", "Broken Bells", ""], ["BrokenBells", "Broken bells", ""], ["Fur Elise - Piano", "Für Elise", "Beethoven"],
			["Someone - Don’t Go (Lyrics)", "Don't Go", ""], ["さくら", "さくら", ""]]:
		check(NameMatch.fit(f[0], f[1], f[2]) >= NameMatch.SURE, "%s is %s" % [f[0], f[1]])
	for f in [["Some Band - Another One", "Broken Bells", "Some Band"], ["Bells", "Broken Down Old Bells", ""], ["recording (3)", "Broken Bells", ""], ["Homeward Bound", "Home", ""], ["x", "", ""], ["[k3Jd8]", "Broken Bells", ""]]:
		check(NameMatch.fit(f[0], f[1], f[2]) == 0.0, "%s is not %s" % [f[0], f[1]])
	var fit := func(title: String, artist: String): return NameMatch.fit("The Others - Home Sweet Home (Live)", title, artist)
	check(fit.call("Home Sweet Home", "") > fit.call("Home", "") and fit.call("Home Sweet Home", "The Others") > fit.call("Home Sweet Home", "Some Band"), "the longer title and the right artist win")
	var less := NameMatch.fit("greensleeves", "Greensleeves easy piano", "")
	check(less > 0.0 and less < NameMatch.SURE, "a name that says less may be it")


## Sheets and recordings that come in together, one after the other, by name and without one.
func test_intake() -> void:
	var keep := App.songs_dir
	var known: Dictionary = App.settings.known
	App.songs_dir = "user://test_intake"
	App.settings.known = {}
	DirAccess.make_dir_recursive_absolute(App.songs_dir)
	App.song = {}
	var intake := App.intake
	var say := func(): return " / ".join(intake.news.values().map(func(n): return n[0]))
	var mine := func(title: String): return App.own_songs().filter(func(s): return s.title.begins_with(title))[0]
	var box := "user://test_box"
	DirAccess.make_dir_recursive_absolute(box)
	var starters := {}
	for s in [["Twinkle", "04_twinkle_twinkle"], ["When", "05_when_the_saints"]]:
		starters[s[0]] = App.arrange(song(s[0]), "Hard", 2)
		DirAccess.copy_absolute("res://songs/%s.musicxml" % s[1], "user://%s.musicxml" % s[0])
		_play_to_file(starters[s[0]], "user://%s.wav" % s[0], 0)
	# A folder with a sheet, its recording and other things in it, dropped on the window.
	DirAccess.copy_absolute("user://Twinkle.musicxml", box.path_join("sheet.musicxml"))
	DirAccess.copy_absolute("user://Twinkle.wav", box.path_join("track 1.wav"))
	FileAccess.open(box.path_join("cover.jpg"), FileAccess.WRITE).store_string("no picture")
	intake.add([ProjectSettings.globalize_path(box)])
	check(intake.doing().begins_with("Reading sheet.musicxml"), "says what it reads")
	await _settle()
	var s: Dictionary = mine.call("Twinkle")
	check(s.found and s.taps.size() > 8 and say.call().begins_with(s.title + " is ready, and your recording plays along."), "one sheet and one recording belong together: " + say.call())
	# A recording whose name says nothing, put into the songs folder. No song fits it, until its sheet comes.
	App.screen = "menu"
	DirAccess.copy_absolute("user://When.wav", App.songs_dir.path_join("Unknown 7.wav"))
	for i in 2:
		intake.look()
	await _settle()
	check(say.call().begins_with("No song fits Unknown 7.wav yet.") and not mine.call("Twinkle").has("none") and App.are_same(Recording.path(mine.call("Twinkle")), "user://Twinkle.wav"), "a song keeps the recording it has: " + say.call())
	intake.look()
	check(not intake.is_busy(), "it is listened to once")
	DirAccess.copy_absolute("user://When.musicxml", App.songs_dir.path_join("When.musicxml"))
	for i in 2:
		intake.look()
	await _settle()
	s = mine.call("When")
	check(s.found and App.are_same(Recording.path(s), "user://When.wav") and "is ready" in say.call(), "found by listening when its sheet has come: " + say.call())
	check(App.settings.known.values() == [true], "and remembered: %s" % [App.settings.known])
	# Files are seen as well while the game asks who plays, and a name that is typed there meanwhile is kept.
	DirAccess.copy_absolute("user://Twinkle.wav", App.songs_dir.path_join("Else.wav"))
	var who: Control = load("res://scenes/players.tscn").instantiate()
	add_child(who)
	var typed: Dictionary = who._all[who._who]
	var before: String = typed.name
	typed.name = "Typed"
	Roster.save(App.players_dir, typed)
	await get_tree().create_timer(2.0).timeout
	check(App.settings.known.size() == 2 and App.read_json(App.settings_path).known.size() == 2, "looks for files while it asks who plays: %s" % [App.settings.known])
	check(on_disk().name == "Typed", "and leaves the players alone")
	typed.name = before
	Roster.save(App.players_dir, typed)
	who.free()
	DirAccess.remove_absolute(App.songs_dir.path_join("Else.wav"))
	App.settings.known.erase(App.settings.known.keys().filter(func(k): return k.begins_with("Else"))[0])
	# The next start of the program looks at none of them again.
	intake._tried.clear()
	intake._lonely.clear()
	for i in 2:
		intake.look()
	check(not intake.is_busy(), "nothing to do at the next start")
	App.settings.known = {}
	intake._tried.clear()
	intake.look()
	check(not intake.is_busy() and App.settings.known.size() == 1, "also for one that was added by hand before")
	# Another one for a song that has one.
	DirAccess.copy_absolute("user://Twinkle.wav", "user://%s (Official Video) [a-b].wav" % s.title)
	intake.add(["user://%s (Official Video) [a-b].wav" % s.title])
	await _settle()
	check("has a recording already" in say.call() and App.are_same(Recording.path(mine.call("When")), "user://When.wav"), "never swaps a recording by itself: " + say.call())
	# The player says so. It is the wrong one, and the right one may take its place then.
	intake.news.clear()
	intake.give(s, "user://Twinkle.wav")
	await _settle()
	s = mine.call("When")
	check(not s.found and s.taps.is_empty() and "could not find" in say.call() and not intake.news.values()[0][1], "says when a recording is of another song: " + say.call())
	DirAccess.rename_absolute("user://When.wav", "user://%s.wav" % s.title)
	intake.add(["user://%s.wav" % s.title])
	await _settle()
	check(mine.call("When").found, "the right one comes after a wrong one: " + say.call())
	# A folder made by hand in the library, with files of any name.
	_erase(s.dir)
	DirAccess.remove_absolute(App.songs_dir.path_join("When.musicxml"))
	var dir := App.songs_dir.path_join("My folder")
	DirAccess.make_dir_absolute(dir)
	DirAccess.copy_absolute("user://When.musicxml", dir.path_join("a.musicxml"))
	DirAccess.copy_absolute("user://%s.wav" % s.title, dir.path_join("b.wav"))
	for i in 2:
		intake.look()
	await _settle()
	s = mine.call("When")
	check(s.dir == dir and s.found and App.own_songs().size() == 2, "a folder becomes a song: " + say.call())
	# What can't be used is named.
	FileAccess.open("user://x.m4a", FileAccess.WRITE).store_string("apple")
	FileAccess.open("user://y.docx", FileAccess.WRITE).store_string("word")
	intake.add(["user://x.m4a", "user://y.docx"])
	await _settle()
	check("x.m4a was not added. Songs from Apple" in say.call() and "y.docx was not added. Use a" in say.call(), say.call())
	for f in ["x.m4a", "y.docx", "Twinkle.wav", "Twinkle.musicxml", "When.musicxml", s.title + ".wav", s.title + " (Official Video) [a-b].wav"]:
		DirAccess.remove_absolute("user://" + f)
	_erase(box)
	_erase(App.songs_dir)
	App.songs_dir = keep
	App.settings.known = known
	App.song = {}
	intake.news.clear()


func test_library() -> void:
	var keep := App.songs_dir
	App.songs_dir = "user://test_songs"
	DirAccess.make_dir_recursive_absolute(App.songs_dir)
	var f := FileAccess.open("user://my_tune.txt", FileAccess.WRITE)
	f.store_string("[Verse]\nC G Am F")
	f.close()
	var s = App.import_sheet("user://my_tune.txt")
	check(s is Dictionary and s.title == "my tune", "imports into the library")
	var tone := AudioStreamWAV.new()
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = 22050
	var d := PackedByteArray()
	d.resize(44100)
	tone.data = d
	tone.save_to_wav("user://tone.wav")
	check(Recording.attach(s, "user://tone.wav") == "" and Recording.stream(s) != null, "attaches a recording")
	check(Recording.attach(s, "user://my_tune.txt") != "", "refuses a recording that is not audio")
	check(Recording.attach(s, "user://song.m4a").contains("MP3"), "says what to do with a song from Apple")
	s["taps"] = [[0, 0.5], [1, 1.5]]
	App.save_song(s)
	var again := song("my tune")
	check(again.get("taps", []).size() == 2 and App.arrange(again, "Easy", 2).notes.size() == 16, "comes back the same from disk")
	# A file put straight into the folder is found once, and what went wrong with it stays to be read.
	for name_ in ["my_tune.txt", "Loose.pdf", "notes.doc"]:
		f = FileAccess.open(App.songs_dir.path_join(name_), FileAccess.WRITE)
		f.store_string("[Verse]\nC G Am F" if name_ == "my_tune.txt" else "%PDF-1.4 nothing")
		f.close()
	var intake := App.intake
	intake._tried.clear()
	intake._sizes.clear()
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	check(intake.reading.is_empty(), "a file is left alone until it is seen twice with the same size")
	f = FileAccess.open(App.songs_dir.path_join("Loose.pdf"), FileAccess.WRITE)
	f.store_string("%PDF-1.4 nothing at all")
	f.close()
	intake.look()
	check(intake.reading.is_empty(), "or while it grows")
	intake.look()
	check(intake.reading == PackedStringArray([App.songs_dir.path_join("Loose.pdf")]) and menu._added.get_parsed_text().begins_with("Reading Loose.pdf"), "finds a loose file, but not one it has already: %s" % [intake.reading])
	await _settle()
	check(menu._added.visible and menu._added.get_parsed_text().begins_with("Loose.pdf was not added. "), "says why a file could not be added: %s" % menu._added.get_parsed_text())
	intake.look()
	check(intake.reading.is_empty(), "and does not try again until the next start")
	# A name too long for a folder, and signs that a folder can't have: known by what is in the file.
	var long := App.songs_dir.path_join("(1) OFFICIAL SONG CHORDS & TABS by The Band of Somebody @ Some-Site.Com.txt")
	DirAccess.copy_absolute("user://my_tune.txt", long)
	check(App.song_of(long).dir == s.dir, "a loose file is in the library if a song was made from the very same one")
	f = FileAccess.open(long, FileAccess.WRITE)
	f.store_string("[Verse]\nG D Em C")
	f.close()
	check(App.song_of(long) == null, "another one is not")
	var twin = App.import_sheet(long)
	check(twin is Dictionary and App.song_of(long).dir == twin.dir and App.parts_of(twin) == PackedStringArray([twin.dir, long]) and App.parts_of(s).size() == 2, "and it is added once, and goes when its song goes")
	var third = App.import_sheet(long)
	check(third.dir != twin.dir and App.parts_of(twin).size() == 1, "but stays while another song holds it")
	for t in [twin, third]:
		_erase(t.dir)
	# Leaving the menu does not stop the reading, and the next menu says what came of it.
	DirAccess.rename_absolute(long, "user://other tune.txt")
	intake.add(["user://other tune.txt"])
	menu.free()
	await _settle()
	menu = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	check(menu._added.get_parsed_text() == "Added other tune." and App.song.title == "other tune", "goes on reading when the menu is left: %s" % menu._added.get_parsed_text())
	intake.add(["user://other tune.txt"])
	await _settle()
	check(menu._added.get_parsed_text() == "other tune is in your songs already." and App.own_songs().size() == 2, "and adds nothing twice")
	_erase(App.song.dir)
	DirAccess.remove_absolute("user://other tune.txt")
	# A song that an older version read, with a bar too few, is read again beside the menu.
	s["title"] = "My own name"
	s["format"] = App.FORMAT - 1
	s["bars"].pop_back()
	App.save_song(s)
	App.song = s
	menu._refresh()
	check(App.is_old(App.song) and menu._note.text.contains("once more") and menu._tools.get_children().any(func(b): return b.disabled), "says that it reads an old song again")
	while App.intake._renewal:
		await get_tree().process_frame
	await get_tree().process_frame
	check(App.song.bars.size() == 4 and App.song.title == "My own name" and App.song.taps.size() == 2 and not App.is_old(App.song), "read again, with its name and its taps")
	check(not menu._note.text.contains("once more") and menu._tools.get_children().all(func(b): return not b.disabled), "and ready to line up")
	s = App.read_json(s.dir.path_join("song.json"))
	s["format"] = App.FORMAT - 1
	s["found"] = true
	s["bars"].pop_back()
	App.save_song(s)
	App.intake.renew([s])
	while App.intake._renewal:
		await get_tree().process_frame
	check(App.read_json(s.dir.path_join("song.json")).taps.is_empty(), "what the game found goes when the bars change")
	menu.free()
	for name_ in ["my_tune.txt", "Loose.pdf", "notes.doc"]:
		DirAccess.remove_absolute(App.songs_dir.path_join(name_))
	for x in DirAccess.get_files_at(s.dir):
		DirAccess.remove_absolute(s.dir.path_join(x))
	DirAccess.remove_absolute(s.dir)
	DirAccess.remove_absolute(App.songs_dir)
	DirAccess.remove_absolute("user://my_tune.txt")
	DirAccess.remove_absolute("user://tone.wav")
	App.songs_dir = keep


## The real playing screen in Arcade: any octave counts, the player's own key
## stays silent, and a miss plays one soft note off its pitch.
func test_arcade_play() -> void:
	App.song = song("Ode")
	App.settings.merge({"mode": "Arcade", "diff": "Easy", "hand": 0, "wait": false, "tempo": 1.0, "recording": false, "mute": "In Arcade", "own_sound": true}, true)
	App.demo = false
	App.training = {}
	var game: Control = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	check(App.muted, "own playing is muted in Arcade")
	game.now = 0.0
	Synth.silence()
	App.play_key(76, 0.8)
	check(game.judge.hits() == 1, "E5 counts for E4")
	var mine: Array = Synth._voices.filter(func(v): return v.down)
	check(mine.size() == 1 and mine[0].who == "song" and mine[0].m == game.judge.notes[0].o, "the hit is heard as the song's own note, once")
	App.release_key(76)
	for t in [1.0, 1.6, 2.2]:
		game.judge.update(game.judge.notes[1].t + t)
	check(game.judge.misses >= 2, "the next notes are missed")
	var sour: Array = Synth._voices.filter(func(v): return v.who == "sour")
	check(sour.size() >= 1 and sour[-1].db < sour[0].db - 2.0, "misses sound off pitch, each softer than the last")
	App.release_key(76)
	game.queue_free()
	App.settings.mode = "Virtuoso"
	var hard: Control = load("res://scenes/game.tscn").instantiate()
	add_child(hard)
	check(not App.muted, "own playing is heard in Virtuoso")
	hard.queue_free()
	await get_tree().process_frame


## Where a point of the stage lands on screen, from -1 to 1 both ways.
func on_screen(eye: Transform3D, fov: float, at: Vector3) -> Vector2:
	var p := eye.affine_inverse() * at
	var screen := get_viewport().get_visible_rect().size
	var t := tan(deg_to_rad(fov) / 2)
	return Vector2(p.x / (-p.z * t * screen.x / screen.y), p.y / (-p.z * t))


## Whatever is still outside the tree when the program closes can take it down.
func test_leftovers() -> void:
	App.song = song("Ode")
	for view in ["Practice", "Concert"]:
		App.settings.view = view
		var hall: Node = load("res://scripts/stage.gd").new()
		add_child(hall)
		check((hall.get("_set") != null) == (view == "Concert"), "only the concert view loads the hall")
		check(Node.get_orphan_node_ids().is_empty(), "nothing is left outside the stage in %s view" % view)
		hall.queue_free()
		await get_tree().process_frame
	for file in DirAccess.get_files_at("res://scenes"):
		if file == "start.tscn":
			continue  # it is gone at once, and would take the tests along
		var screen: Node = load("res://scenes/" + file).instantiate()
		add_child(screen)
		await get_tree().process_frame
		check(Node.get_orphan_node_ids().is_empty(), "%s keeps nothing outside the tree" % file)
		screen.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
		check(Node.get_orphan_node_ids().is_empty(), "and leaves nothing behind")


func test_views() -> void:
	check(App.pace_for(59.94) == 60 and App.pace_for(144.0) == 144, "frames keep to the rate of the screen")
	check(App.pace_for(-1.0) == 0, "no limit when the screen does not say its rate")
	var press := func(code: int) -> void:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.keycode = code
			e.physical_keycode = code
			e.pressed = down
			Input.parse_input_event(e)
	App.set_view("Concert")
	check(Stage.fire.visible and Stage._band.visible and Stage._set != null, "the concert view shows the hall and the fire")
	App.settings.merge({"mode": "Arcade", "diff": "Easy", "sheet": true}, true)
	App.song = song("Ode")
	for mode in ["Arcade", "Virtuoso"]:
		App.settings.mode = mode
		App.settings.all_keys = mode == "Virtuoso"
		var game: Control = load("res://scenes/game.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		if mode == "Arcade":
			var before: float = game.now
			press.call(KEY_V)
			await get_tree().process_frame
			await get_tree().process_frame
			check(App.settings.view == "Practice" and Stage.practice, "V switches to the practice view during a song")
			check(not Stage.fire.visible and not Stage._band.visible and not Stage._world.glow_enabled, "and leaves only the lane")
			check(game.now == before and game.judge.wrong == 0 and game.judge.misses == 0, "without touching the song")
		var eye: Transform3D = Stage._wanted()
		var half := Stage.lane.width / 2
		var front := on_screen(eye, Stage.NARROW, Vector3(-half, 0, Stage.lane.key_length()))
		var far := on_screen(eye, Stage.NARROW, Vector3(half, 0, -Lane.REACH))
		var top := 1.0 - 2.0 * Stage.clear_top
		check(front.x > -0.98 and front.x < -0.5 and front.y > -1.0 and front.y < -0.85, "%s: all keys are on screen in the practice view" % mode)
		check(absf(far.y - top) < 0.08 and far.x < 0.9, "%s: the lane reaches up to the sheet music" % mode)
		game.queue_free()
		await get_tree().process_frame
	App.settings.all_keys = false
	press.call(KEY_V)
	await get_tree().process_frame
	await get_tree().process_frame
	check(App.settings.view == "Concert" and Stage.fire.visible and Stage._band.visible, "V brings the hall back")


func test_midi_input() -> void:
	var heard := []
	App.key_down.connect(func(m, v): heard.append(["down", m, snappedf(v, 0.01)]))
	App.key_up.connect(func(m): heard.append(["up", m]))
	for step in [[MIDI_MESSAGE_NOTE_ON, 60, 127], [MIDI_MESSAGE_NOTE_ON, 60, 0], [MIDI_MESSAGE_NOTE_ON, 64, 64], [MIDI_MESSAGE_NOTE_OFF, 64, 0]]:
		var e := InputEventMIDI.new()
		e.message = step[0]
		e.pitch = step[1]
		e.velocity = step[2]
		Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame
	check(heard == [["down", 60, 1.0], ["up", 60], ["down", 64, 0.5], ["up", 64]], "piano keys reach the game")


func test_mood() -> void:
	var notes := range(80).map(func(i): return {"t": float(i), "m": 60})
	var m := Mood.new(notes)
	for i in 30:
		m.hit(notes[i], 1.0)
		m.update(0.5)
	check(m.heat > 0.9 and m.strain < 0.01, "clean playing builds a full fire")
	m.miss(notes[30])
	m.update(5.0)
	check(m.heat > 0.8 and m.strain < 0.01, "one slip only cools it a little")
	for i in range(31, 41):
		m.miss(notes[i])
	m.update(5.0)
	check(m.strain > 0.8 and m.heat < 0.3, "a rough patch breaks the fire up")
	for i in range(41, 51):
		m.hit(notes[i], 1.0)
	m.update(5.0)
	check(m.strain < 0.1, "ten good notes calm it down again")
	var chord := [0, 4, 7].map(func(k): return {"t": 1.0, "m": 60 + k})
	var a := Mood.new(chord)
	chord.map(func(n): a.hit(n, 1.0))
	var b := Mood.new([notes[0]])
	b.hit(notes[0], 1.0)
	a.update(9.0)
	b.update(9.0)
	check(absf(a.heat - b.heat) < 0.01, "a chord counts once")


## Keys as their notes for one hand, a chord joined by a plus, and the fingers that come out.
func _fingers_for(text: String, hand := 0, each := 0.4) -> String:
	var list := []
	var t := 0.0
	for moment in text.split(" "):
		for key in moment.split("+"):
			var n := note(t, Theory.STEPS[key[0]] + (1 if "#" in key else 0) + 12 * (int(key.right(1)) + 1), each * 0.95)
			n.h = hand
			list.append(n)
		t += each
	Fingering.add(list)
	var out := ""
	for i in list.size():
		out += ("" if i == 0 else "+" if list[i].t == list[i - 1].t else " ") + str(list[i].get("f", "-"))
	return out


func test_fingering() -> void:
	# As they stand in the books.
	for want in [["C4 D4 E4 F4 G4 A4 B4 C5 B4 A4 G4 F4 E4 D4 C4", "1 2 3 1 2 3 4 5 4 3 2 1 3 2 1", 0, "C major, right"],
			["C3 D3 E3 F3 G3 A3 B3 C4 B3 A3 G3 F3 E3 D3 C3", "5 4 3 2 1 3 2 1 2 3 1 2 3 4 5", 1, "C major, left"],
			["D4 E4 F#4 G4 A4 B4 C#5 D5", "1 2 3 1 2 3 4 5", 0, "D major, right"],
			["E4 E4 F4 G4 G4 F4 E4 D4 C4 C4 D4 E4 E4 D4 D4", "3 3 4 5 5 4 3 2 1 1 2 3 3 2 2", 0, "Ode to Joy"],
			["G4 E4 E4 F4 D4 D4 C4 D4 E4 F4 G4 G4 G4", "5 3 3 4 2 2 1 2 3 4 5 5 5", 0, "Lightly Row"],
			["C4 E4 F4 G4 A4 G4 F4 E4 D4 F4 G4 A4 B4 A4 G4 F4", "1 2 3 4 5 4 3 2 1 2 3 4 5 4 3 2", 0, "Hanon 1"],
			["C4 E4 G4 C5 E5 G5 C6", "1 2 3 1 2 3 5", 0, "an arpeggio"],
			["C4+E4+G4 B3+F4+G4 C4+E4+G4 C4+F4+A4", "1+3+5 1+4+5 1+3+5 1+3+5", 0, "C G7 C F, right"],
			["C3+E3+G3 C3+F3+A3 B2+F3+G3 C3+E3+G3", "5+3+1 5+2+1 5+2+1 5+3+1", 1, "C F G7 C, left"],
			["C4+C5 D4+D5 E4+E5", "1+5 1+5 1+5", 0, "octaves"],
			["G3+G4 C4+E4 G3+G4 C4+E4 G3+G4", "1+5 2+4 1+5 2+4 1+5", 0, "an octave and the third inside it: the hand lies still"],
			["A3+A4 C4+E4 A3+A4 C4+E4 A3+A4", "1+5 2+4 1+5 2+4 1+5", 0, "the same in A minor"]]:
		var got := _fingers_for(want[0], want[2], 1.6 if "+" in want[0] else 0.3)
		check(got == want[1], "%s: %s" % [want[3], got])
	for s in App.list_songs().filter(func(x): return x.dir == ""):
		for mode in App.DIFFS:
			for d in App.DIFFS[mode]:
				var c := App.arrange(s, d, 2, mode)
				Fingering.add(c.notes)
				var what := "%s, %s %s" % [s.title, mode, d]
				check(c.notes.all(func(n): return n.has("f") and n.f >= 1 and n.f <= 5), what + ": every note has a finger")
				var sound := true
				var slides := 0
				for h in 2:
					var side := 1 if h == 0 else -1
					var mine: Array = c.notes.filter(func(n): return n.h == h)
					for i in range(1, mine.size()):
						var a: Dictionary = mine[i - 1]
						var b: Dictionary = mine[i]
						if b.t == a.t:
							sound = sound and (b.f - a.f) * side > 0
						elif b.f == a.f and b.m != a.m and b.t - a.t < 0.5:
							slides += 1
				check(sound, what + ": the fingers of a chord are in order")
				check(slides <= c.notes.size() / 25, what + ": a finger hardly ever jumps: %d of %d" % [slides, c.notes.size()])
	# What the keys show: the hand as it lies, up to where the thumb passes under.
	var run := [60, 62, 64, 65, 67].map(func(m): return note((m - 60) * 0.2, m, 0.3))
	for i in 5:
		run[i].merge({"f": [1, 2, 3, 1, 2][i], "state": Judge.PENDING})
	var tips := Fingering.ahead(run, 0, 0.0, 4.0, {})
	check(tips.keys() == [60, 62, 64] and tips[60] == {"f": 1, "h": 0, "next": true} and not tips[62].next, "three fingers on three keys: %s" % tips)
	run[0].state = Judge.HIT
	tips = Fingering.ahead(run, 0, 0.1, 4.0, {60: true})
	check(tips.keys() == [62, 64, 65] and tips[62].next and tips[65].f == 1, "then the thumb is on its way to F")
	run[3].f = 4
	run[4].f = 5
	check(Fingering.ahead(run, 0, 0.1, 4.0, {60: true}).keys() == [62, 64, 65, 67, 60] and Fingering.ahead(run, 0, 0.1, 0.5, {}).keys() == [62], "a held key keeps its number, and the lane is the limit")
	# A sheet that prints fingers knows better.
	var xml := "<score-partwise><part id='P1'><measure number='1'><attributes><divisions>1</divisions></attributes>"
	for k in ["C", "D", "E", "F"]:
		xml += "<note><pitch><step>%s</step><octave>4</octave></pitch><duration>1</duration>%s</note>" % [k, "<notations><technical><fingering>2</fingering></technical></notations>" if k == "C" else ""]
	var printed: Dictionary = MusicXml.read((xml + "</measure></part></score-partwise>").to_utf8_buffer())
	var with := App.arrange(printed, "Hard", 2)
	Fingering.add(with.notes)
	check(with.notes[0].f == 2 and with.notes[1].f > 2, "a printed finger wins, and the others follow it: %s" % [with.notes.map(func(n): return n.f)])
	# In the game.
	App.song = song("Ode")
	App.demo = false
	App.training = {}
	App.settings.merge({"mode": "Arcade", "diff": "Easy", "hand": 2, "wait": false, "tempo": 1.0, "recording": false}, true)
	for on in [true, false]:
		App.settings.fingers = on
		var game: Control = load("res://scenes/game.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		game.now = 0.0
		game._guide_stage(0.1)
		var shown: Array = Stage.lane._keys.keys().filter(func(m): return Stage.lane._keys[m].finger and Stage.lane._keys[m].finger.node.visible)
		var said := " ".join(shown.map(func(m): return Theory.note_name(m) + Stage.lane._keys[m].finger.number.text))
		check(said == ("E3 F4 G5" if on else ""), "the keys say which finger plays them: " + said)
		game.queue_free()
		await get_tree().process_frame
	App.settings.fingers = true
	Synth.silence()


func test_scales() -> void:
	var thumbs := true
	var folds := true
	var spelled := true
	for type in Scales.TYPES:
		for root in 12:
			for h in 2:
				var c := Scales.chart(root, type, 0, h, 21, 108)
				var count: int = Scales.TYPES[type].up.size()
				var letters := {}
				for i in count + 1:
					var n: Dictionary = c.notes[i]
					letters[n.s] = true
					if Theory.spell(n.m, 0) != posmod(Theory.position(n.s[0], n.s.count("♯") - n.s.count("♭") + 2 * n.s.count("×")) + 3, 12) - 3:
						spelled = spelled and posmod(n.m, 12) == posmod(Theory.position(n.s[0], 0) * 7 + n.s.count("♯") - n.s.count("♭") + 2 * n.s.count("×"), 12)
					if n.has("f"):
						thumbs = thumbs and not (n.f == 1 and Theory.is_black(n.m))
						if i > 0:
							var move: int = (n.f - c.notes[i - 1].f) * (1 if h == 0 else -1)
							folds = folds and (move == 1 or n.f == 1 or c.notes[i - 1].f == 1)
				if count == 7:
					spelled = spelled and range(8).map(func(i): return c.notes[i].s[0]).reduce(func(a, b): return a + ("" if b in a else b), "").length() == 7
	check(thumbs, "the thumb never lands on a black key")
	check(folds, "fingers go in order except where the thumb passes")
	check(spelled, "every scale uses each letter once and spells the right key")
	var thirds := Scales.steps(1, 7)
	check(thirds.slice(0, 4) == [0, 2, 1, 3] and thirds[-1] == 0 and thirds.max() == 7, "thirds")
	check(Scales.steps(2, 7).slice(0, 8) == [0, 1, 2, 3, 1, 2, 3, 4], "groups of four")
	check(Scales.steps(3, 7).slice(-5) == [0, 2, 4, 2, 0], "broken chords come home")
	var a := Scales.record({}, [false, true, true], 1.0)
	check(a.row == 2 and a.learned == 0.0, "two clean runs are not enough")
	check(Scales.record(a, [true], 1.0).learned == 1.0, "the third one counts across goes")
	check(Scales.record(a, [true], 0.5).learned == 0.0, "a new speed starts over")
	var c := Scales.chart(0, "Major", 0, 0, 21, 108)
	for n in c.notes:
		n["state"] = Judge.HIT
	c.notes[20].state = Judge.MISSED
	check(Scales.clean_runs(c.notes, [c.run * 3.5], c.run, 4) == [true, false, true, false], "a miss or a wrong key spoils only its own run")


func test_engraver() -> void:
	for s in App.list_songs():
		for d in App.DIFFS.Virtuoso:
			var a := App.arrange(s, d, 2)
			var w := Engraver.write(a.notes, a.sheet)
			var seen := {}
			var fits := true
			for c in w.chords:
				for h in c.heads:
					seen[h.i] = true
				var bar: Array = a.sheet.bars[w.bars.find_custom(func(b): return b.t > c.t + 0.001) - 1]
				fits = fits and c.at + c.d < bar[1] + 0.02
			check(seen.size() == a.notes.size(), "%s %s: every note is on the staff" % [s.title, d])
			check(fits, "%s %s: no note runs over its bar line" % [s.title, d])
	var sheet := {"bars": [[0.0, 4.0, 4.0, 1.0, 1], [4.0, 4.0, 4.0, 1.0, 2]], "keys": [[0.0, 1]], "tempo": [[0.0, 0.0, 60.0]], "swing": false}
	var note := func(b: float, v: float, m: int, name: String) -> Dictionary: return {"b": b, "v": v, "m": m, "s": name, "h": 0}
	var w := Engraver.write([note.call(0, 1, 66, "F♯"), note.call(1, 1, 65, "F"), note.call(2, 1, 65, "F"), note.call(3, 1, 66, "F♯"), note.call(4, 1, 66, "F♯")], sheet)
	check(w.chords.map(func(c): return c.heads[0].mark) == [9, 0, 9, 1, 9], "accidentals last to the bar line and follow the key")
	w = Engraver.write([note.call(3, 2, 60, "C")], sheet)
	check(w.chords.size() == 2 and w.chords[0].heads[0].tie and w.chords[1].t == 4.0, "a note over the bar line is tied")
	check(Engraver.place(60, "B♯") == [-1, 1] and Engraver.place(59, "C♭") == [0, -1], "B♯ and C♭ keep their octave")
	sheet.swing = true
	w = Engraver.write([note.call(0, 0.667, 67, "G"), note.call(0.667, 0.333, 69, "A")], sheet)
	check(w.chords.map(func(c): return c.d) == [0.5, 0.5] and w.beams.size() == 1, "swung quavers are written even")
	sheet.swing = false
	w = Engraver.write(range(3).map(func(i): return note.call(i / 3.0, 1.0 / 3, 67, "G")), sheet)
	check(w.chords.all(func(c): return c.three and c.flags == 1) and w.beams.size() == 1, "a triplet")


func test_goods() -> void:
	var names_ := []
	for slot in Goods.SLOTS:
		var rack := Goods.by_price(slot)
		names_ += rack
		check(rack.size() == Goods.STOCK[slot].size() and Goods.STOCK[slot][rack[0]].price <= Goods.STOCK[slot][rack[-1]].price, "%s hang from cheap to dear" % slot)
		check(slot == "Hat" or Goods.STOCK[slot][rack[0]].price == 0, "everybody has something for %s" % slot)
		for name_ in rack:
			var it := Goods.find(name_)
			check(not it.has("color") or Goods.COLORS.has(it.color), "%s has a known color" % name_)
			check(slot not in Goods.WORN or it.has("color") != it.has("gems"), "%s has one color to choose, or gems" % name_)
	var once := {}
	for name_ in names_:
		once[name_] = true
	check(once.size() == names_.size(), "no two things share a name")
	check(Goods.find("Kazoo").is_empty() and not Goods.owns({}, "Kazoo"), "what isn't sold isn't owned")
	check(Goods.by_price("Instrument") == ["Plastio", "Yomomma", "Chickenwing", "Fusilli", "Steinerbach", "Balding"], "the instruments go up in order")
	for slot in Goods.VIRTUOSO:
		check(Goods.STOCK[slot][Goods.VIRTUOSO[slot]].has("gems") and Goods.by_price(slot)[-1] == Goods.VIRTUOSO[slot], "nothing beats the Virtuoso outfit on %s" % slot)


func test_purse() -> void:
	var new := {}
	Purse.open(new)
	check(Purse.money(new) == 0 and Purse.owned(new).is_empty(), "a new player starts with nothing")
	var data := {"total": 45670, "money": 90, "owned": {"Yomomma": true}}
	Purse.open(data)
	check(Purse.money(data) == 90 and Goods.owns(Purse.owned(data), "Yomomma"), "money and things from an earlier version stay")
	Purse.pay(data, 80)
	check(Purse.hurdle(data, "Fedora") == "$20 more to go" and not Purse.buy(data, "Fedora"), "too dear: " + Purse.hurdle(data, "Fedora"))
	check(Purse.buy(data, "Dress shirt") and Purse.money(data) == 10 and Goods.owns(Purse.owned(data), "Dress shirt"), "bought")
	check(not Purse.buy(data, "Dress shirt") and Purse.money(data) == 10 and not Purse.buy(data, "Jeans") and not Purse.buy(data, "Kazoo"), "nothing is paid for twice, or for nothing")
	check(Scores.total(data) == 45670, "spending leaves the rank alone")
	data.money = 199999
	check(Purse.hurdle(data, "Virtuoso tailcoat") == "For the rank of Maestro I and up" and not Purse.buy(data, "Virtuoso tailcoat"), "money alone does not buy the last outfit")
	data.total = 1000000
	check(Purse.buy(data, "Virtuoso tailcoat"), "a Maestro can")
	# As it comes back from the file.
	data = JSON.parse_string(JSON.stringify(data))
	Purse.open(data)
	check(Purse.money(data) == 79999 and Goods.owns(Purse.owned(data), "Virtuoso tailcoat") and Purse.buy(data, "Cap"), "the same after saving")
	check(Purse.dollars(1240) == "$1,240", "prices are easy to read")


func test_career() -> void:
	var data := {}
	Career.open(data)
	check(Career.at(data) == 0 and Career.is_open(data, 0) and not Career.is_open(data, 1), "it starts in the bedroom")
	Career.choose(data, 3)
	check(Career.at(data) == 0, "nobody walks into a concert hall")
	check(Career.quality(0.3) == 0.0 and Career.quality(0.97) == 1.0 and absf(Career.quality(0.725) - 0.5) < 0.01, "from half of the notes to nearly all")
	# What they asked for: about $10 for a poor stream and $100 for a great one,
	# and a first one that buys one cheap t-shirt and nothing else.
	var racks := []
	for slot in Goods.SLOTS:
		racks += Goods.STOCK[slot].values().map(func(it): return it.price).filter(func(p): return p > 0)
	racks.sort()
	var first := Career.perform(data.duplicate(true), "Ode", 1.0, 100, 60.0, 1.0, 24, true)
	check(first.pay >= racks[0] and first.pay < racks[0] + racks[1], "a great first stream pays $%d, and the two cheapest things cost $%d and $%d" % [first.pay, racks[0], racks[1]])
	check(Goods.STOCK.Top["Striped t-shirt"].price == racks[0], "the cheapest is a t-shirt")
	check(Career.perform(data.duplicate(true), "Ode", 1.0, 100, 60.0, 0.4, 5, true).pay == 10, "a bad stream pays $10 of sympathy")
	data.career.fame[0] = 6.0
	check(Career.perform(data.duplicate(true), "Ode", 1.0, 100, 60.0, 0.96, 200, true).pay == 100, "a great one with some fame pays $100")
	var again := data.duplicate(true)
	Career.perform(again, "Ode", 1.0, 100, 60.0, 1.0, 24, true)
	var second := Career.perform(again, "Ode", 1.0, 100, 60.0, 1.0, 24, false)
	check(second.pay == 50 and second.why == ["a song they just heard"], "the same song right after pays half")
	Career.perform(again, "Saints", 1.0, 100, 60.0, 1.0, 24, false)
	Career.perform(again, "Minuet", 1.0, 100, 60.0, 1.0, 24, false)
	check(Career.perform(again, "Ode", 1.0, 100, 60.0, 1.0, 24, false).pay == 100, "and after others in full")
	var short := Career.perform(data.duplicate(true), "Buns", 1.0, 80, 11.0, 1.0, 24, true)
	check(short.pay == 48 and short.why.size() == 2, "a short and slow one pays less: $%d for %s" % [short.pay, short.why])
	# Fame grows with every good performance, and only viewers open the way out.
	data = {}
	Career.open(data)
	var before := 0
	var shows := 0
	while not Career.is_open(data, 1) and shows < 60:
		var come := Career.draw(data, 0)
		check(come > before * 0.95, "more come every time: %d" % come)
		before = come
		shows += 1
		var night := Career.perform(data, "Song %d" % shows, 1.0, 100, 60.0, 0.93, come, true)
		check((night.offer == 1) == (come >= 1000), "the bar calls with 1,000 viewers")
	check(shows > 6 and shows < 16, "out of the bedroom after %d great streams" % shows)
	check(Career.at(data) == 0, "moving on is the player's choice")
	for i in range(1, Career.VENUES.size()):
		var v: Dictionary = Career.VENUES[i]
		Career.choose(data, i)
		check(Career.at(data) == i and v.pay[0] < v.pay[1] and v.pay[1] > 2 * Career.VENUES[i - 1].pay[1], "%s pays much more" % v.name)
		shows = 0
		var offer := -1
		while offer < 0 and shows < 40 and i + 1 < Career.VENUES.size():
			shows += 1
			var come := Career.draw(data, i)
			check(come <= v.crowd[1], "no more people than fit")
			offer = Career.perform(data, "Song %d" % shows, 1.0, 100, 90.0, 0.95, come, true).offer
		check(offer == (i + 1 if i + 1 < Career.VENUES.size() else -1), "the next one after %d shows" % shows)
	var poor := {}
	Career.open(poor)
	poor.career.open = 2
	Career.choose(poor, 2)
	check(Career.perform(poor, "Ode", 1.0, 100, 60.0, 0.6, 200, true).offer == -1, "a full room is not enough when it goes badly")
	data = JSON.parse_string(JSON.stringify(data))
	Career.open(data)
	check(Career.at(data) == 4 and Career.is_open(data, 4) and Career.goal(data, 4) == "", "the same after saving")
	# The counter while playing.
	var live := Audience.new(Career.VENUES[0], 200)
	check(live.here() == 3, "a stream starts with three viewers")
	for i in 600:
		live.update(0.98, 0.9, i / 600.0, 0.1, 0.2)
	check(live.most > 190 and live.most <= 200 and live.hush > 0.95, "playing well keeps them all: %d" % live.most)
	for i in 300:
		live.update(0.2, 0.1, 1.0, 0.1, 0.2)
	check(live.here() < 10 and live.most > 190 and live.hush < 0.1, "and slips lose them, but the peak counts")
	live = Audience.new(Career.VENUES[3], 500)
	for i in 100:
		live.update(0.2, 0.1, 0.5, 0.1, 0.2)
	check(live.here() == 500 and live.most == 500, "a sold ticket stays sold")
	# A slow song: a few notes, two of them missed, and then a long wait.
	live = Audience.new(Career.VENUES[0], 400)
	var mood := Mood.new([])
	var seen := []
	for i in 1200:
		if i < 600 and i % 10 == 0:
			if i < 580:
				mood.hit({"t": i * 0.1}, 1.0)
			else:
				mood.miss({"t": i * 0.1})
		live.update(mood.form, mood.heat, 0.7, 0.1, mood.judged())
		seen.append(live.here())
	var wait := seen.slice(610)
	check(seen[579] > 380 and wait.max() - wait.min() <= 4 and seen[610] > 330, "nobody comes or goes while there is nothing to play: %d, then %d to %d" % [seen[579], wait.min(), wait.max()])


## They talk while it goes badly, listen while it goes well, and clap at the end.
func test_crowd() -> void:
	var people := PackedFloat32Array()
	for i in 20:
		people.append_array([i % 3, -5.0 - i, 0.0, i * 0.5, i % 8, 0, 1.0, i / 20.0])
	var crowd := Crowd.new()
	add_child(crowd)
	crowd.sound_like("few")
	var light := {"front": Vector3.ONE, "behind": Vector3.ONE}
	crowd.fill(people, 0.5, light)
	var seen := func() -> int: return crowd._groups.slice(0, 3).reduce(func(sum, g): return sum + g.multimesh.instance_count, 0)
	check(seen.call() == 11, "a half full place shows half of them: %d" % seen.call())
	crowd.fill(people, 1.0, light)
	check(seen.call() == 20 and crowd._groups.size() == 4 and crowd._groups[3].multimesh.instance_count == 6 * Crowd.SPOTS, "a full one everybody, and lights on the far hillside")
	var live := Audience.new(Career.VENUES[1], 40)
	crowd.listen(live)
	var after := func(form: float, practice: bool) -> float:
		for i in 80:
			live.update(form, form, 0.5, 0.1, 0.2)
			crowd.hear(practice, 0.1)
			crowd.live(Vector3.ZERO, form, 0.1)
		return crowd._talk.volume_db if crowd._talk.playing else -99.0
	var bad: float = after.call(0.2, false)
	var good: float = after.call(1.0, false)
	check(bad > -20.0 and good < bad - 20.0, "talk dies down when it goes well: %.0f dB, then %.0f dB" % [bad, good])
	check(after.call(0.2, true) == -99.0, "and is never heard in practice view")
	check(not crowd._hands.playing, "nobody claps while the song goes on")
	live.finish(0.97)
	crowd.respond()
	check(crowd._voices.playing, "a great performance is cheered")
	for i in 20:
		crowd.hear(true, 0.1)
	check(crowd._hands.playing and crowd.claps > 0.9, "then they do, in both views")
	for i in 200:
		crowd.hear(false, 0.1)
	check(not crowd._hands.playing and crowd._talk.playing, "until they turn to each other again")
	App.settings.crowd_volume = 0.0
	crowd.hear(false, 0.1)
	check(not crowd._talk.playing, "or not at all, if the setting says so")
	App.settings.crowd_volume = 0.7
	crowd.sound_like("")
	crowd.fill(PackedFloat32Array(), 1.0, light)
	crowd.hear(false, 0.1)
	check(crowd._groups.is_empty() and not crowd._talk.playing, "in the bedroom there is only the chat")
	crowd.free()


## What each place does after a poor performance and a great one.
func test_verdicts() -> void:
	var says := func(share: float) -> int:
		var a := Audience.new(Career.VENUES[0], 6)
		a.finish(share)
		return a.verdict
	check([1.0, 0.8, 0.796, 0.794, 0.5, 0.495, 0.494, 0.0].map(says) == [0, 0, 0, 1, 1, 1, 2, 2], "80 percent is great and less than 50 is poor, as the report rounds them")
	var crowd := Crowd.new()
	add_child(crowd)
	var sounds := ["", "few", "many", "hall", "far"]
	var heard := func(place: int, share: float) -> Array:
		crowd.sound_like(sounds[place])
		var a := Audience.new(Career.VENUES[place], 40)
		crowd.listen(a)
		a.finish(share)
		crowd.respond()
		var said: String = crowd._voices.stream.resource_path.get_file().get_basename() if crowd._voices.playing else ""
		var due := crowd._due.map(func(d): return d[1])
		for i in 20:
			crowd.hear(false, 0.1)
		return [said, due, crowd._hands.playing, crowd._talk.playing]
	check(heard.call(1, 0.9).slice(0, 3) == ["cheer_few", [], true], "the bar cheers")
	check(heard.call(1, 0.3).slice(0, 3) == ["boo_few", [], false] and heard.call(2, 0.3).slice(0, 3) == ["boo_many", [], false], "the bar and the club boo")
	check(heard.call(1, 0.6).slice(0, 3) == ["", [], true], "between the two they only clap")
	check(heard.call(3, 0.9).slice(0, 3) == ["", [], true], "the hall applauds and does not shout")
	check(heard.call(3, 0.3) == ["", ["cough_1", "creak", "cough_2"], false, false], "or stays silent, but for a cough and a chair")
	check(crowd._due.size() == 2, "which come one after the other")
	check(heard.call(4, 0.3) == ["crickets", [], false, false], "at the bowl it is so quiet that the crickets are heard")
	for i in 90:
		crowd.hear(false, 0.1)
	check(crowd._talk.playing, "until somebody speaks")
	check(heard.call(4, 0.9)[0] == "cheer_far", "the bowl cheers")
	check(heard.call(0, 0.9) == ["", [], false, false] and heard.call(0, 0.1) == ["", [], false, false], "the bedroom hears nobody")
	crowd.say("chat_heart", 1.2)
	crowd.say("boom_1")
	check(crowd._small.playing, "small sounds do not cut each other off")
	crowd.free()
	var sky := Fireworks.new()
	add_child(sky)
	sky.build("Low")
	# How many shells there are, how many are in the air at once, whether there is a heart, and how long it takes.
	var sent := func(how: float, budget: float) -> Array:
		seed(3)
		var takes: float = sky.start(how, budget, AABB(Vector3(-50, 40, -90), Vector3(90, 40, 40)), Vector3.ZERO)
		var out := [sky._plan.filter(func(p): return p[1] != "cheer").size(), 0, sky._plan.any(func(p): return p[1] == "heart"), takes]
		for i in 130:
			sky.live(0.1)
			out[1] = maxi(out[1], sky._shells.filter(func(s): return s.life > 0.0).size())
		return out
	var little: Array = sent.call(0.0, 1.0)
	var full: Array = sent.call(1.0, 1.0)
	check(little[1] >= 3 and full[1] >= little[1] + 5 and full[1] <= Fireworks.SHELLS, "the better it was, the more goes up: %s, then %s" % [little, full])
	var first: Array = sent.call(1.0, 0.0)
	var half: Array = sent.call(1.0, 0.35)
	check(first[0] in [4, 5, 6] and half[0] >= first[0] * 2 and full[0] >= half[0] * 2, "and the more people paid for it: %s, %s, %s" % [first, half, full])
	check(full[2] and not half[2] and not little[2], "the heart is for a perfect night in front of a full house")
	check(first[3] < half[3] and half[3] < full[3] and sent.call(0.0, 0.0)[0] == 3, "a small show is over sooner, and even the smallest has three shells")
	sky.stop()
	check(sky._shells.all(func(s): return not s.node.visible) and sky.flash == Vector3.ZERO, "and the sky is dark again")
	sky.free()
	check(Career.VENUES.filter(func(v): return v.has("fireworks")).size() == 1 and Career.VENUES[-1].has("fireworks"), "only the bowl has fireworks")


## The stream answers with as many pictures as there are viewers.
func test_reactions() -> void:
	check([1, 3, 6, 40, 150].map(Reactions.farewells) == [1, 3, 6, 40, 150], "one last word from everybody")
	check(Reactions.farewells(1000) > 200 and Reactions.farewells(20000) < 1000, "until the screen is full")
	check(Reactions.often(6) < 0.25 and Reactions.often(5000) > 7.0, "a few now and then, thousands without a pause")
	var after := func(viewers: int, hits: int, misses: int, share: float) -> Reactions:
		var song: Array = range(hits + misses).map(func(i): return note(1 + i * 0.5, 60 + i % 12))
		var j := Judge.new(song)
		var a := Audience.new(Career.VENUES[0], viewers)
		a._here = viewers
		var r := Reactions.new(j, a)
		add_child(r)
		for i in hits:
			j.press(song[i].m, song[i].t)
		j.update(song[-1].t + 1.0)
		if share >= 0.0:
			a.finish(share)
			r.finish()
		return r
	var kinds := func(r: Reactions) -> Array:
		for i in 90:
			r._process(0.1)
			for one in r._up:
				one.life = 99.0
		var seen := {}
		for one in r._up:
			seen[one.kind] = true
		return [r._up.size(), seen.keys()]
	var only := func(seen: Array, allowed: Array) -> bool: return seen.all(func(k): return k in allowed)
	for viewers in [1, 6, 90]:
		var r: Reactions = after.call(viewers, 4, 0, 1.0)
		r._up = []
		var out: Array = kinds.call(r)
		check(out[0] == viewers and only.call(out[1], Reactions.LAST[0]), "%d viewers, %d last words" % [viewers, out[0]])
		r.free()
	var middling: Reactions = after.call(30, 3, 2, 0.6)
	middling._up = []
	check(kinds.call(middling)[1] == [Reactions.CLAP], "between 50 and 80 percent they just clap")
	middling.free()
	var poor: Reactions = after.call(60, 1, 5, 0.2)
	poor._up = []
	var angry: Array = kinds.call(poor)
	check(angry[0] == 60 and only.call(angry[1], [Reactions.MAD, Reactions.DOWN]) and angry[1].size() == 2, "under 50 they are angry")
	poor.free()
	for kind in Reactions.LAST[0] + Reactions.LAST[1] + Reactions.LAST[2]:
		check(Reactions.SOUNDS[kind].all(func(n): return ResourceLoader.exists("res://sounds/crowd/chat_%s.wav" % n)), "every last word has a sound")
	var tuned := Reactions.new(Judge.new([]), Audience.new(Career.VENUES[0], 1))
	var tonics := [0, 1, 2, -1, -3, 6].map(func(f): tuned.in_key(f); return roundi(12.0 * log(tuned.tonic) / log(2.0)))
	check(tonics == [0, -5, 2, 5, 3, -6], "in the key of the song, at most half an octave away: %s" % [tonics])
	tuned.free()
	var good: Reactions = after.call(2000, 12, 0, -1.0)
	check(not good._worried and only.call(kinds.call(good)[1], Reactions.GOOD), "hearts and thumbs while it goes well")
	good.free()
	var one: Reactions = after.call(2000, 12, 1, -1.0)
	check(not one._worried, "one missed note is forgiven")
	one.free()
	var two: Reactions = after.call(2000, 12, 2, -1.0)
	two._owed = two._owed.filter(func(k): return k in Reactions.SAD)
	check(two._worried and only.call(kinds.call(two)[1], Reactions.SAD), "two in a row bring tears")
	two.free()


## Every place can be looked at, with the performer in it, and played when open.
func test_places() -> void:
	App.scores = {}
	Career.open(App.scores)
	App.scores.career.open = 2
	App.set_view("Practice")
	var screen: Control = load("res://scenes/venues.tscn").instantiate()
	add_child(screen)
	check(not Stage.practice and Stage._band.visible, "the places show with the practice view on")
	for i in Career.VENUES.size():
		screen._look_at(i)
		await get_tree().process_frame
		await get_tree().process_frame
		check(Stage.place == i and Stage._set.has_node("Bench") and Stage._set.has_node("FloorNear"), "%s is there" % Career.VENUES[i].name)
		check(Stage._set.scene_file_path.ends_with(Career.VENUES[i].art + ".scn") and (i == 0) == Stage._set.get_meta("people", []).is_empty(), "with its own walls and listeners")
		check(screen._go.disabled == (i > 2), "it can be played only when it is open")
		var r: Rect2 = screen.find_children("*", "PanelContainer", true, false)[0].get_global_rect()
		check(r.position.y >= 0.0 and r.end.y <= get_viewport().get_visible_rect().size.y, "the panel fits on the screen")
	screen.free()
	check(Stage.place == 0 and Stage.practice, "only looking changes nothing")
	Career.choose(App.scores, 2)
	Stage.move_to(2)
	check(Stage.place == 2, "moving on")
	App.scores = {}
	Stage.move_to(0)
	App.set_view("Concert")


func test_wardrobe() -> void:
	check(Wardrobe.tidy({}, {}) == Wardrobe.DEFAULT, "nothing saved gives the first look")
	var saved := {"who": "Man", "skin": 7, "Finish": "Plaid", "hair": {"Man": "Bob", "Woman": "Bob"}, "color": {"Jeans": "Red", "Cap": "Beige", "Kazoo": "Red"}, "clothes": "Concert suit",
		"Hat": "Cap", "Top": "Suit jacket", "Bottom": "Gym shorts", "Shoes": "", "Instrument": "Fusilli"}
	var odd := Wardrobe.tidy(saved, {"Cap": true})
	check(odd.who == "Man" and odd.Hat == "Cap" and odd.Bottom == "Gym shorts" and odd.hair.Woman == "Bob" and odd.color == {"Jeans": "Red"}, "keeps what it knows")
	check(odd.skin == "Tan" and odd.Finish == "Black" and odd.hair.Man == "Short" and odd.Shoes == "Sneakers" and not odd.has("clothes"), "and replaces what it doesn't")
	check(odd.Top == "Plain t-shirt" and odd.Instrument == "Plastio", "what isn't owned stays in the shop")
	var there := func(body: Skeleton3D) -> bool:
		var whole := true
		for part in body.get_children():
			whole = whole and part.mesh and part.mesh.get_faces().size() > 0
			var pictures: Array = {"Body": ["base", "light"], "Hair": ["strands"]}.get(str(part.name), ["light"])
			for picture in pictures:
				whole = whole and part.material_override.get_shader_parameter(picture) is Texture2D
		return whole
	for who in Wardrobe.PEOPLE:
		var look := Wardrobe.tidy({"who": who}, {})
		for hair in Wardrobe.HAIR[who]:
			look.hair[who] = hair
			var body := Wardrobe.dress(look)
			check(body.get_child_count() == 5 and there.call(body), "%s, %s is all there" % [who, hair])
			body.free()
		for slot in Goods.WORN:
			var usual: String = look[slot]
			for name_ in Goods.STOCK[slot]:
				look[slot] = name_
				var body := Wardrobe.dress(look)
				var it := Goods.find(name_)
				var material: ShaderMaterial = body.get_node(slot).material_override
				check(there.call(body) and (not it.has("print") or material.get_shader_parameter("print") is Texture2D) and (not it.has("gems") or material.get_shader_parameter("gems") is Texture2D), "%s, %s is all there" % [who, name_])
				body.free()
			look[slot] = usual
		for hat in Goods.STOCK.Hat:
			look.Hat = hat
			for hair in Wardrobe.HAIR[who]:
				look.hair[who] = hair
				var body := Wardrobe.dress(look)
				var shown_hair: Mesh = body.get_node("Hair").mesh
				var on_head := body.get_node_or_null("Hat")
				if on_head and on_head.mesh and on_head.mesh.has_meta("shape"):
					var out := HatShape.new(on_head.mesh).outside(shown_hair)
					check(out == 0, "%s, %s: no hair comes through the %s (%d)" % [who, hair, hat, out])
				var tail: bool = Array(shown_hair.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]).any(func(k): return k.x > 0.5)
				check(tail == (hair == "Ponytail"), "%s, %s, %s: a tail only with a ponytail" % [who, hair, hat])
				body.free()
		look = Wardrobe.tidy({"who": who}, {})
		var cap: Array = load(Wardrobe.ART + Wardrobe.PEOPLE[who] + "_cap.res").surface_get_arrays(0)
		var mixed := 0
		for i in range(0, cap[Mesh.ARRAY_INDEX].size(), 3):
			var c: Array = range(3).map(func(k): return cap[Mesh.ARRAY_COLOR][cap[Mesh.ARRAY_INDEX][i + k]].r)
			mixed += int(c.max() - c.min() > 0.01)
		check(mixed == 0, "%s: no patches on the bill of the cap (%d)" % [who, mixed])
		var skin_seen := func(bottom: String) -> int:
			look.Bottom = bottom
			var body := Wardrobe.dress(look)
			var n: int = body.get_node("Body").mesh.get_faces().size()
			body.free()
			return n
		var bare: int = skin_seen.call("Gym shorts")
		check(skin_seen.call("Jeans") < bare and skin_seen.call("Gym shorts") == bare, "%s: long trousers hide the legs, and only while they are worn" % who)
		# Both ends of the reach, with bent arms and the hands over their keys.
		var player := Pianist.new()
		add_child(player)
		player.seat(Wardrobe.dress(look))
		var over := func(low: int, high: int) -> void:
			player.follow([{"t": 1.0, "d": 0.5, "m": 36, "h": 1}, {"t": 1.0, "d": 0.5, "m": 84, "h": 0}])
			for i in 40:
				player.move(i * 0.025, 0.4, 0.025)
			for h in 2:
				var hand: Dictionary = player._hands[h]
				var joint := func(bone: String) -> Vector3: return player.body.get_bone_global_pose(player._bones[bone + hand.s]).origin
				var bend: float = joint.call("upperarm01").distance_to(joint.call("wrist")) / (hand.upper.length() + hand.lower.length())
				check(bend < 0.96, "%s: the arm stays bent" % who)
				check(absf(joint.call("finger3-3").x - Pianist.key_x([low, high][h])) < 0.05, "%s: the hand is over key %d" % [who, [low, high][h]])
		over.call(36, 84)
		player.keys = Vector2i(48, 72)
		over.call(48, 72)
		player.free()


func test_instruments() -> void:
	for name_ in Goods.STOCK.Instrument:
		var it := Goods.find(name_)
		for finish in ["Black", "Walnut"]:
			var one := Instrument.new(name_, finish)
			var whole: bool = one.materials.size() >= it.parts.size()
			for part in one.get_children():
				if part is MeshInstance3D:
					whole = whole and part.mesh is ArrayMesh
			for m in one.materials:
				whole = whole and (m.shader.resource_path.ends_with("points.gdshader") or m.get_shader_parameter("play") is Texture2D and m.get_shader_parameter("menu") is Texture2D)
			check(whole and one._plate.text == name_, "the %s is all there" % name_)
			check((one.materials[0].get_shader_parameter("coat") is Texture2D) == (it.lacquer and finish == "Walnut"), "only a grand comes in walnut: %s, %s" % [name_, finish])
			one.free()
		for place in ["play", "menu"]:
			check(Instrument.picture(it.parts[0] + "_floor_" + place).get_width() == 1024, "the %s throws its shadow" % name_)
	var bus := AudioServer.get_bus_index("Piano")
	Synth.stand_in("bedroom")
	for step in 6:
		Synth.sound_like(step)
		check(AudioServer.get_bus_effect(bus, 1).wet < 0.09 and AudioServer.get_bus_effect(bus, 1).dry == 1.0 and AudioServer.get_bus_effect(bus, 0).gain <= 1.21, "step %d is only a hair warmer" % step)
	Synth.sound_like(0)


## The sound of the piano: soft and hard are different recordings, strings that
## have a damper stop with the key, and each place gives its own answer.
func test_piano() -> void:
	Synth.silence()
	var whole := Synth._samples.size() == 5
	for touch in Synth._samples:
		for m in range(Synth.FIRST, Synth.LAST + 1, 3):
			whole = whole and touch[m] is AudioStreamWAV and touch[m].stereo and touch[m].get_length() > 1.4 and Synth._rings[m] is AudioStreamWAV
	check(whole, "every third key has five touches, in stereo, and what rings on")
	Synth._voices.clear()
	Synth.note_on(60, 0.5, "game", 0.5)
	Synth.note_on(96, 0.5, "game", 0.5)
	Synth.note_on(62, 0.32, "sour", 0.5)
	for m in [60, 96]:
		Synth.note_off(m, "game")
	Synth.note_off(62, "sour")
	for i in 30:
		Synth._process(0.02)
	check(Synth._voices.map(func(v): return v.m) == [96], "the highest strings have no damper and ring on")
	Synth.silence()
	for i in 30:
		Synth._process(0.02)
	check(Synth._voices.is_empty(), "silence is for all of them")
	for v in Career.VENUES:
		check(Synth.ROOMS.has(v.art), "%s has a room" % v.name)
	Synth.stand_in("hall")
	var hall: float = Synth._room.wet
	Synth.stand_in("bedroom")
	check(hall > 3.0 * Synth._room.wet, "the hall answers more than the bedroom")
	var chart := App.arrange(song("Silent"), "Hard", 2)
	var force := func(side: int) -> float:
		var them: Array = chart.notes.filter(func(n): return n.side == side)
		return them.reduce(func(sum, n): return sum + n.force, 0.0) / them.size()
	check(force.call(0) > force.call(1) + 0.12 and chart.notes.all(func(n): return n.force > 0.3 and n.force < 0.8), "the melody sings over the left hand")
	# Für Elise is broken chords: they ring together, and the melody over them stays clear.
	chart = App.arrange(song("Für"), "Hard", 2)
	var ringing := 0
	var short := 0
	var blurred := 0
	for i in chart.notes.size():
		var n: Dictionary = chart.notes[i]
		var again := false
		for next in chart.notes.slice(i + 1):
			if next.t > n.t + 0.02 and next.t < n.t + n.hold - Arranger.JOIN - 0.001 and next.t > n.t + n.d - 0.02:
				ringing += 1
				blurred += int(absi(next.o - n.o) in [1, 2])
			again = again or (next.o == n.o and next.t < n.t + n.d + 0.02)
		short += int(n.hold < n.d - 0.001 and not again)
	check(ringing > chart.notes.size() / 2 and blurred == 0 and short == 0, "%d of %d notes ring under others, %d blur a step, %d are cut short" % [ringing, chart.notes.size(), blurred, short])
	Synth._voices.clear()
	Synth.note_on(64, 0.5, "game", 0.5)
	Synth.note_on(64, 0.5, "game", 0.5, 0.0, 0.06)
	Synth._process(0.03)
	check(Synth._voices.map(func(v): return v.down) == [true, true], "a string is not damped before its key comes down again")
	Synth._process(0.04)
	check(Synth._voices.map(func(v): return v.down) == [false, true], "but then")
	Synth.silence()
	for kind in Fireworks.BANGS.values() + [Fireworks.LIFTS]:
		for name_ in kind:
			check(ResourceLoader.exists("res://sounds/crowd/%s.wav" % name_), "there is a sound %s" % name_)


func test_performer() -> void:
	App.settings.look = Wardrobe.tidy({}, {})
	App.scores = {"total": 0, "money": 1000, "owned": {}}
	App.set_view("Practice")
	App.song = song("Ode")
	var screen: Control = load("res://scenes/performer.tscn").instantiate()
	add_child(screen)
	check(not Stage.practice and Stage._band.visible, "choosing a look shows the hall, also with the practice view on")
	check(screen._rows.get_child_count() == 4, "who plays comes first")
	var before: Skeleton3D = Stage.pianist.body
	screen._pick(screen._tried, "who", "Man", false, [screen._rows, 0, 1])
	await get_tree().process_frame
	check(Stage.pianist.body != before and not is_instance_valid(before), "another performer takes the seat")
	var panel: Control = screen.find_children("*", "PanelContainer", true, false)[0]
	var fits := func() -> bool:
		var r := panel.get_global_rect()
		return r.position.y >= 0.0 and r.end.y <= get_viewport().get_visible_rect().size.y
	for rack in screen.RACKS:
		screen._enter(rack)
		for name_ in Goods.STOCK[rack]:
			screen._try(name_, 0)
			await get_tree().process_frame
			await get_tree().process_frame
			check(fits.call(), "the panel fits on the screen with %s" % name_)
		check(screen._rows.get_child_count() == Goods.STOCK[rack].size() + (1 if rack == "Hat" else 0), "every one of %s hangs there" % rack)
	check(screen._tried.Top == "Virtuoso tailcoat" and Stage.pianist.body.get_node("Top").material_override.get_shader_parameter("gems") and Stage._playing == "Balding", "anything can be tried on")
	check(App.settings.look.Top == "A-shirt" and App.settings.look.Instrument == "Plastio" and Purse.money(App.scores) == 1000, "for free, but it isn't kept")
	screen._enter("Instrument")
	screen._try("Balding", 0)
	screen._enter("Finish")
	screen._try("Walnut", 0)
	var body: ShaderMaterial = Stage._instrument.materials[0]
	check(body.get_shader_parameter("coat") is Texture2D and body.get_shader_parameter("pale") == Goods.find("Walnut").fibres[1], "the piano is walnut")
	screen._enter("Top")
	screen._try("Hibiscus shirt", 0)
	before = Stage.pianist.body
	screen._pick(screen._tried.color, "Hibiscus shirt", "Green", true, [screen._tag, 0, 5])
	await get_tree().process_frame
	check(Stage.pianist.body == before and before.get_node("Top").material_override.get_shader_parameter("cloth") == Goods.COLORS.Green, "a new color keeps the performer")
	screen._buy("Hibiscus shirt")
	screen._buy("Hibiscus shirt")
	screen._buy("Suit jacket")
	check(Purse.money(App.scores) == 890 and App.settings.look.Top == "Hibiscus shirt", "bought and worn, and the rest is too dear")
	var clear := 2.0 * panel.get_global_rect().end.x / get_viewport().get_visible_rect().size.x - 1.0
	for i in 8:
		Stage.turn = lerpf(-0.35, 1.4, i / 7.0)
		for bone in ["head", "wrist_R", "root"]:
			var player: Pianist = Stage.pianist
			var spot := on_screen(Stage._wanted(), 50.0, player.global_transform * player.body.get_bone_global_pose(player._bones[bone]).origin)
			check(spot.x > clear and spot.x < 0.95 and absf(spot.y) < 0.9, "the %s is beside the panel from side %d" % [bone, i])
	screen.free()
	check(Stage.practice and not Stage._band.visible, "leaving goes back to the practice view")
	check(Stage._playing == "Plastio" and Stage.pianist.keys == Vector2i(36, 96) and not Stage.pianist.body.has_node("Hat"), "what was only tried on goes back")
	var saved := Wardrobe.tidy(on_disk().settings.look, Purse.owned(on_disk().scores))
	check(saved.who == "Man" and saved.color == {"Hibiscus shirt": "Green"} and saved.Top == "Hibiscus shirt" and saved.Finish == "Black", "the look is saved")
	App.settings.look = Wardrobe.tidy({}, {})
	App.scores = {}
	App.set_view("Concert")
	Stage.dress()
	check(Stage._instrument.materials[0].get_shader_parameter("coat") == null, "back to the first instrument")


func words(screen: Node) -> String:
	return "\n".join(screen.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))


func buttons(screen: Node) -> Array:
	return screen.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree()).map(func(b): return b.text)


## Outside the bedroom there is one speed, and nobody waits.
func test_live() -> void:
	App.scores = {}
	Career.open(App.scores)
	App.scores.career.open = 4
	App.song = song("Ode")
	App.demo = false
	App.settings.merge({"mode": "Arcade", "diff": "Easy", "tempo": 0.5, "wait": true, "recording": false}, true)
	for place in 5:
		Career.choose(App.scores, place)
		var game: Control = load("res://scenes/game.tscn").instantiate()
		add_child(game)
		game.set_process(false)
		check(game.rate == (0.5 if place == 0 else 1.0) and game.judge.wait == (place == 0), "%s: speed %.1f, waits: %s" % [Career.VENUES[place].name, game.rate, game.judge.wait])
		game.free()
		var menu: Control = load("res://scenes/menu.tscn").instantiate()
		add_child(menu)
		await get_tree().process_frame
		check(menu._tempo.is_visible_in_tree() == (place == 0) and menu._wait.is_visible_in_tree() == (place == 0), "the choice is there only at home")
		check(("Practice at home" in buttons(menu)) == (place > 0) and words(menu).contains("Full speed") == (place > 0), "and elsewhere the way back to it")
		menu.free()
	check(App.settings.tempo == 0.5 and App.settings.wait, "what was chosen for home stays")
	var two := [note(1, 60), note(2, 62)]
	for n in two:
		n.s = "C"
	var j := Judge.new(two)
	j.press(60, 1.0)
	j.update(9)
	check(Report.read(j, [{"t": 0.0, "n": 1}], [], Theory.key_names([]), true).live and not Report.read(j, [{"t": 0.0, "n": 1}], []).get("live"), "the report knows the difference")
	Synth.silence()
	App.settings.merge({"tempo": 1.0, "wait": false}, true)
	App.scores = {}


## Everything is open and nothing is kept.
func test_dev_mode() -> void:
	App.scores = {"total": 1234, "money": 77, "owned": {"Hibiscus shirt": true}}
	Career.open(App.scores)
	App.settings.learned = {"C Major": 1}
	App.settings.look = Wardrobe.tidy({"Top": "Hibiscus shirt"}, App.scores.owned)
	App.settings.view = "Concert"
	App.save_settings()
	var before := on_disk()
	var real: Dictionary = App.scores
	App.set_dev(true)
	check(App.dev != null and App.dev.is_open() and App.scores != real and range(5).all(func(i): return Career.is_open(App.scores, i)), "every place is open")
	var come := func(many: String) -> Array:
		App.dev._many = many
		App.dev._gather()
		return range(5).map(func(i): return Career.draw(App.scores, i))
	check(App.dev._many == "Sold out" and range(5).map(func(i): return Career.draw(App.scores, i)) == Career.VENUES.map(func(v): return v.crowd[1]), "and sold out to the last seat")
	var half: Array = come.call("Half full")
	check(range(5).all(func(i): return absf(half[i] / float(Career.VENUES[i].crowd[1]) - 0.5) < 0.05), "or half full: %s" % [half])
	var first: Array = come.call("First night")
	check(range(5).all(func(i): return absf(first[i] / float(Career.VENUES[i].crowd[0]) - 1.0) < 0.07), "or as on the first night: %s" % [first])
	Purse.pay(App.scores, 5000)
	Purse.buy(App.scores, "Suit jacket")
	App.scores.total = 999999
	App.settings.look.Top = "Suit jacket"
	App.settings.learned["D Major"] = 1
	App.settings.keyboard = 61
	App.save_scores()
	App.save_settings()
	check(on_disk() == before, "nothing of it reaches the player's file")
	check(int(App.read_json(App.settings_path).keyboard) == 61, "but the computer's settings are kept")
	App.set_dev(false)
	check(App.dev == null and App.scores == real and App.scores.total == 1234 and Purse.money(App.scores) == 77 and App.settings.look.Top == "Hibiscus shirt" and App.settings.learned == {"C Major": 1}, "afterwards all is as it was")
	App.save_settings()
	check(on_disk() == before, "on the disk as well")
	App.settings.keyboard = 88
	await get_tree().process_frame


## The clips play themselves, land where they say, and leave no trace.
func test_clips() -> void:
	App.scores = {"total": 1234, "money": 77}
	Career.open(App.scores)
	App.save_settings()
	var before := on_disk()
	App.set_dev(true)
	App.dev.toggle()
	App.song = song(DevMode.SONG)
	var kept_song := App.song
	var verdicts := {"Perfect, 100%": 0, "Good, 82%": 0, "Average, 65%": 1, "Poor, 30%": 2}
	for place in 5:
		Career.choose(App.scores, place)
		Stage.move_to(place)
		for kind in DevMode.CLIPS:
			for name_ in DevMode.CLIPS[kind]:
				App.clip = DevMode.CLIPS[kind][name_]
				var game: Control = load("res://scenes/game.tscn").instantiate()
				add_child(game)
				game.set_process(false)
				var hush: float = game._audience.hush
				check(not game._prompt and game.rate == 1.0 and not game.judge.wait and game.now > 5.0, "a clip starts by itself")
				var until: float = game.chart.length + 2.0 if App.clip.ends else game.now + game.CLIP - 0.2
				while game.now < until:
					game._mood.update(0.05)
					game._process(0.05)
				var where: String = "%s, %s" % [Career.VENUES[place].name, name_]
				if App.clip.ends:
					check(game._audience.verdict == verdicts[name_] and absf(game.judge.hit_rate() * 100 - name_.split(" ")[1].to_int()) < 2.0, "%s: verdict %d at %.2f" % [where, game._audience.verdict, game.judge.hit_rate()])
					check((game._finale > 0.0) == (place == 4 and verdicts[name_] == 0), "%s: fireworks only after a good one" % where)
				else:
					check(game._audience.verdict < 0 and game.now < game.chart.length - 3.0, "%s: stops before the end" % where)
					check(game._audience.hush > hush + 0.3 if App.clip.now else game._audience.hush < hush - 0.3, "%s: %.2f, then %.2f" % [where, hush, game._audience.hush])
				game.free()
				Synth.silence()
	App.clip = {}
	App.set_dev(false)
	check(App.scores.total == 1234 and Purse.money(App.scores) == 77 and on_disk() == before, "nothing is earned")
	check(App.song == kept_song, "the song stays selected")
	check(Stage.place == 0, "and the player is at home again")
	App.scores = {}
	await get_tree().process_frame


## Everybody has a file of their own, and the first one gets what was there.
func test_players() -> void:
	forget_players()
	App.scores = {}
	App.write_json(App.scores_path, {"total": 40000, "money": 640, "owned": {"Hibiscus shirt": true}, "songs": {"Ode|": {"Arcade Easy": {"100": {"score": 9000, "accuracy": 0.9, "streak": 20, "notes": 57, "runs": 3}}}}, "career": {"at": 1, "open": 1, "fame": [9.0, 1.0], "best": [1200, 10], "last": []}})
	App.write_json(App.settings_path, {"keyboard": 61, "mode": "Virtuoso", "diff": "Hard", "hand": 1, "tempo": 0.8, "look": Wardrobe.DEFAULT.merged({"who": "Man", "Top": "Hibiscus shirt"}, true), "learned": {"C Major": 2}, "view": "Concert"})
	var old := FileAccess.get_file_as_string(App.scores_path)
	App._read_players()
	check(Roster.all(App.players_dir).size() == 1 and App.player.name == "" and not App.signed_in, "what was there belongs to the first player, who is asked for a name")
	check(App.scores.total == 40000 and Purse.money(App.scores) == 640 and Career.at(App.scores) == 1 and App.settings.look.who == "Man" and App.settings.look.Top == "Hibiscus shirt" and App.settings.learned == {"C Major": 2.0} and App.settings.mode == "Virtuoso" and App.settings.hand == 1 and App.settings.tempo == 0.8, "with nothing missing")
	check(App.settings.keyboard == 61, "and the computer's settings")
	var screen: Control = load("res://scenes/players.tscn").instantiate()
	add_child(screen)
	check(words(screen).contains("What's your name?") and words(screen).contains("Student I, $640") and buttons(screen) == ["Start"], "the first screen says so: " + words(screen))
	screen._all[0].name = "Ann"
	screen._keep()
	App.sign_in(screen._all[0])
	screen.free()
	App._read_players()
	check(App.signed_in and App.player.name == "Ann" and App.scores.total == 40000, "one player with a name is not asked again")
	check(FileAccess.get_file_as_string(App.scores_path) == old and App.read_json("user://test_settings_before_players.json").look.Top == "Hibiscus shirt", "the old files are still there")
	check(not App.read_json(App.settings_path).has("look") and App.read_json(App.settings_path).player == App.player.id, "the computer's settings are only that")
	# Somebody who played Arcade Hard when it was the last level goes on with the same notes.
	var kept := App.player
	App.load_player(Roster.add(App.players_dir, "Cleo", {"total": 90, "songs": {"Ode|": {"Arcade Hard": {"100": {"score": 90, "accuracy": 0.9, "streak": 20, "notes": 101, "runs": 3}}}}}, {"mode": "Arcade", "diff": "Hard"}))
	check(App.settings.diff == "Expert" and Scores.fastest(App.scores, "Ode|", "Arcade Expert").score == 90 and App.scores.total == 90, "Arcade Hard has become Expert")
	App.settings.diff = "Hard"
	App.save_settings()
	App.load_player(on_disk())
	check(App.settings.diff == "Hard" and Scores.fastest(App.scores, "Ode|", "Arcade Expert").score == 90, "once, and not when they choose the new Hard")
	DirAccess.remove_absolute(App.players_dir.path_join(App.player.id + ".json"))
	App.load_player(Roster.all(App.players_dir).filter(func(p): return p.id == kept.id)[0])
	# Somebody else.
	var ben := Roster.add(App.players_dir, "Ben")
	App.sign_in(ben)
	check(Purse.money(App.scores) == 0 and Scores.total(App.scores) == 0 and Career.at(App.scores) == 0 and not Career.is_open(App.scores, 1) and App.settings.look == Wardrobe.tidy({}, {}) and App.settings.learned == {} and App.settings.mode == "Arcade" and App.settings.tempo == 1.0, "a new player begins from nothing")
	check(App.settings.keyboard == 61, "on the same keyboard")
	Purse.pay(App.scores, 25)
	App.scores.total = 500
	App.settings.look.who = "Woman"
	App.settings.learned["G Major"] = 1
	App.settings.diff = "Medium"
	App.save_settings()
	var all := Roster.all(App.players_dir)
	check(all.map(func(p): return p.name) == ["Ann", "Ben"] and all.map(func(p): return int(p.scores.money)) == [640, 25] and all[0].settings.look.who == "Man" and all[0].settings.learned.keys() == ["C Major"], "both keep to their own")
	App._read_players()
	check(not App.signed_in and App.player.name == "Ben", "two are asked who plays, the last one first")
	App.sign_in(all[0])
	check(Purse.money(App.scores) == 640 and App.settings.look.Top == "Hibiscus shirt" and App.settings.diff == "Hard", "and back")
	# The PIN.
	check(["1234", "0000"].all(Roster.is_pin) and not ["", "123", "12345", "12a4", "+123"].any(Roster.is_pin), "four digits")
	screen = load("res://scenes/players.tscn").instantiate()
	add_child(screen)
	check(screen._who == 0 and buttons(screen).has("Play as Ann") and buttons(screen).has("Remove") and buttons(screen).has("Back to songs"), "the list: %s" % [buttons(screen)])
	screen._ask_pin()
	screen._field.text = "12a4"
	screen._below.find_children("*", "Button", true, false)[0].pressed.emit()
	await get_tree().process_frame
	check(on_disk().pin.is_empty() and words(screen).contains("four digits"), "no letters in a PIN")
	screen._field.text = "4821"
	screen._field.text_submitted.emit("4821")
	await get_tree().process_frame
	check(Roster.opens(on_disk(), "4821") and not Roster.opens(on_disk(), "4822") and not Roster.opens(on_disk(), "") and not JSON.stringify(on_disk()).contains("4821"), "the PIN is kept, but not as it was typed")
	screen._select(1)
	await get_tree().process_frame
	check(screen._field == null and Stage.pianist.body != null, "Ben has none")
	screen._ask_name()
	screen._field.text = " ann "
	screen._field.text_submitted.emit("")
	await get_tree().process_frame
	check(words(screen).contains("already"), "two can't have the same name")
	screen._field.text = "Benny"
	screen._field.text_submitted.emit("")
	await get_tree().process_frame
	check(buttons(screen).has("Play as Benny") and Roster.all(App.players_dir)[1].name == "Benny", "a new name")
	App.sign_in(screen._all[1])
	screen._select(0)
	await get_tree().process_frame
	check(screen._field != null and screen._field.secret, "now Ann's PIN is asked for")
	var done := [0]
	for typed in ["", "1111", "4821"]:
		screen._field.text = typed
		screen._with_pin(func(): done[0] += 1)
		await get_tree().process_frame
		check(done[0] == (1 if typed == "4821" else 0), "with \"%s\": %s" % [typed, screen._say.text])
	# On the way out.
	App.signed_in = false
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.ctrl_pressed = true
	key.shift_pressed = true
	key.pressed = true
	App._input(key)
	check(App.dev == null, "developer mode is no way around the PIN")
	App.signed_in = true
	for i in 9:
		Roster.add(App.players_dir, "Player with a long n%d" % i)
	screen.free()
	screen = load("res://scenes/players.tscn").instantiate()
	add_child(screen)
	await get_tree().process_frame
	var panel: Control = screen.find_children("*", "PanelContainer", true, false)[0]
	check(panel.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y and panel.size.x < 560, "a long list fits: %s" % panel.get_global_rect())
	screen.free()
	# A file that can't be read is left alone.
	forget_players()
	var f := FileAccess.open(App.players_dir.path_join("1.json"), FileAccess.WRITE)
	f.store_string("{\"name\": \"An")
	f.close()
	App._read_players()
	check(App.player.id == "2" and App.scores.total == 40000 and FileAccess.get_file_as_string(App.players_dir.path_join("1.json")) == "{\"name\": \"An", "a broken file is not written over")
	forget_players()
	for p in [App.scores_path, App.settings_path, "user://test_settings_before_players.json"]:
		DirAccess.remove_absolute(p)
	App._read_players()
	check(App.player.name == "" and Scores.total(App.scores) == 0 and not App.signed_in, "a new computer asks for a name")
	screen = load("res://scenes/players.tscn").instantiate()
	add_child(screen)
	check(not words(screen).contains("stays"), "and does not speak of the past")
	check(Node.get_orphan_node_ids().is_empty(), "nothing is left outside the tree")
	screen.free()
	App.signed_in = true
	Stage.move_to(0)
	Stage.dress()


## The highlighted song is heard in the menus, and nowhere else.
func test_music() -> void:
	Music.stop()  # an earlier test may have left it in the middle of the same song
	App.scores = {}
	Career.open(App.scores)
	App.settings.merge({"menu_volume": 0.4, "recording": true, "view": "Concert", "mode": "Arcade", "diff": "Easy"}, true)
	App.song = song("Ode")
	Synth.silence()
	Synth.silence("menu")
	var heard := func() -> Array: return Synth._voices.filter(func(v): return v.who == "menu" and v.down).map(func(v): return v.m)
	var run := func(seconds: float) -> void:
		for i in roundi(seconds * 60):
			Music._process(1.0 / 60)
	Music.set_process(false)
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	var whole: int = App.arrange(App.song, "Hard", 2).notes.size()
	check(Music._on and Music.now == -Music.SETTLE and Music.notes.size() == whole, "the whole song is ready: %d notes, at %.2f" % [Music.notes.size(), Music.now])
	run.call(0.4)
	check(heard.call().is_empty(), "it waits for a moment")
	run.call(0.3)
	check(not heard.call().is_empty(), "then it plays")
	check(Stage.pianist._notes.size() == whole, "and the performer plays the same")
	var at: float = Music.now
	menu._show_song()
	var cut := 0
	for i in 60 * 20:
		Music._process(1.0 / 60)
		var sounding: Array = heard.call()
		cut += Music.notes.filter(func(n): return n.t + 0.03 < Music.now and Music.now < n.t + n.d - 0.03 and not n.m in sounding).size()
	Music._told = false
	var key := InputEventKey.new()
	key.pressed = true
	Music._away = true
	Music.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(Music._away and not Music._told, "a game that has just opened does not take the system's word for being in front")
	Music._input(key)
	check(not Music._away and Music._told, "a key proves it")
	Music.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(Music._away, "another program comes to the front")
	Music.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check(not Music._away, "and goes again")
	check(cut == 0, "every note is held as long as it is written, also the second of two on one key: %d frames without one" % cut)
	at = Music.now
	var place: Control = load("res://scenes/venues.tscn").instantiate()
	add_child(place)
	check(Music.now == at and not heard.call().is_empty(), "other menus go on with it")
	Synth.silence()
	check(not heard.call().is_empty(), "a change of the screen does not cut it off")
	place.free()
	App.play_key(60, 0.5)
	App.release_key(60)
	run.call(2.0)
	check(heard.call().is_empty() and Music.now == at, "it holds its breath for the player's own piano")
	run.call(3.2)
	check(Music.now > at, "and goes on")
	menu._select(menu._songs.find_custom(func(x): return x.title.begins_with("Hot")))
	check(Music.now < 0.0 and Music.notes.size() < whole and heard.call().is_empty(), "another song begins from the start: %d notes, at %.2f" % [Music.notes.size(), Music.now])
	run.call(Music._length + Music.AGAIN + 0.7)
	check(Music.now < 1.0 and Music._at < 6, "and again when it is over: at %.2f, note %d" % [Music.now, Music._at])
	App.settings.menu_volume = 0.0
	run.call(2.0)
	Synth._voices.clear()
	run.call(1.0)
	check(heard.call().is_empty(), "the volume can be all the way down")
	App.settings.menu_volume = 0.4
	menu.free()
	var game: Control = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	run.call(3.0)
	check(not Music._on and heard.call().is_empty(), "no music while somebody plays")
	game.free()
	Synth.silence()
	for s in App.list_songs():
		Music.play(s)
		check(not Music.notes.is_empty(), "%s can be heard" % s.title)
	Music.stop()
	Music.set_process(true)
	App.song = {}
	await get_tree().process_frame


## Some bars of a song over and over, with a count before every time around.
func test_section() -> void:
	App.song = song("Ode")
	var whole := App.arrange(App.song, "Hard", 2)
	var s := Section.cut(whole, 4, 5)
	var inside: Array = whole.notes.filter(func(n): return n.t > whole.bars[4].t - 0.01 and n.t < whole.bars[6].t - 0.01)
	check(s.notes.size() == inside.size() * s.times and s.notes[0].t == 0.0 and s.notes[0].m == inside[0].m, "the same notes every time around, from 0")
	check(absf(s.notes[inside.size()].t - s.period) < 0.001 and absf(s.period - s.span - s.gap) < 0.001 and s.gap >= Section.BREATH, "a count in between")
	check(s.bars[0].n == 5 and s.bars[1].n == 6 and s.bars[2].n == 0 and s.bars[3].n == 5, "bars keep their numbers")
	check(s.ticks.size() == 4 * s.times and s.ticks[0].t == -s.gap and s.ticks[0].left == 4 and s.ticks[3].left == 1 and s.ticks[4].first and not s.ticks[5].first, "four clicks for four beats")
	check(s.notes.all(func(n): return Section.within(s, n.t) + n.d < s.span + 0.001), "no note is held into the count")
	check(s.sheet.bars.size() == s.bars.size() and range(s.bars.size()).all(func(i): return absf(Arranger.seconds(s.sheet.tempo, s.sheet.bars[i][0]) - s.bars[i].t) < 0.002), "the sheet music goes along")
	check(Section.counting(s, -0.5) and not Section.counting(s, 0.0) and not Section.counting(s, s.span - 0.1) and Section.counting(s, s.span + 0.5) and not Section.counting(s, s.span + 0.1, 0.2), "knows when it counts")
	# Every kind of bar and tempo: the bars must lie where they lie in the song.
	for title in ["Für", "Greensleeves", "Minuet", "When"]:
		var w := App.arrange(song(title), "Hard", 2)
		for part in [[0, 0], [0, 3], [2, 2], [w.bars.size() - 1, w.bars.size() - 1]]:
			var c := Section.cut(w, part[0], part[1])
			check(range(c.bars.size()).all(func(i): return absf(Arranger.seconds(c.sheet.tempo, c.sheet.bars[i][0]) - c.bars[i].t) < 0.002) and c.notes.all(func(n): return not Section.counting(c, n.t)), "%s, bars %s" % [title, part])
	# On the playing screen.
	App.settings.merge({"mode": "Virtuoso", "diff": "Hard", "hand": 2, "recording": false}, true)
	App.demo = false
	App.training = {}
	App.section = {"from": 4, "to": 5, "speed": 0.5, "wait": false}
	var paid := Purse.money(App.scores)
	var game: Control = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	game.set_process(false)
	check(game.rate == 0.5 and game._audience == null and game.now == -game.chart.gap, "at its own speed and without an audience")
	App.play_key(60, 0.8)
	App.release_key(60)
	check(game.judge.wrong == 0, "a key during the count is no mistake")
	for n in game.judge.notes.slice(0, inside.size() * 2):
		while game.now < n.t:
			game._advance(minf(0.02, (n.t - game.now) / game.rate + 0.0001))
		if n != game.judge.notes[inside.size()]:
			App.play_key(n.m, 0.8)
			App.release_key(n.m)
	while game._turns.size() < 2:
		game._advance(0.02)
	check(Section.is_clean(game._turns[0]) and game._turns[1] == {"hit": inside.size() - 1, "of": inside.size(), "wrong": 0}, "says how every time around went: %s" % [game._turns])
	game._advance(2.0)
	App.play_key(60, 0.8)
	App.release_key(60)
	check(game.judge.wrong == 0, "nor during the next count")
	game._finish()
	check(Purse.money(App.scores) == paid and game._overlay != null, "practice pays nothing")
	get_tree().paused = false
	game.free()
	App.section = {}


## The page on which the bars are chosen.
func test_bars() -> void:
	App.song = song("Ode")
	App.settings.merge({"mode": "Virtuoso", "diff": "Hard", "hand": 2}, true)
	App.marked = {}
	var page: Control = load("res://scenes/bars.tscn").instantiate()
	add_child(page)
	for i in 4:
		await get_tree().process_frame
	var p: SheetPage = page._page
	check([p.from, p.to] == [0, 3] and page._which.text == "Bars 1 to 4", "four bars to begin with")
	var click := func(bar: int, drag := false):
		var l = p.line_of(bar)
		var at := Vector2(l._left(bar) + 20, l.position.y + 30)
		if drag:
			var m := InputEventMouseMotion.new()
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
			m.position = at
			p._gui_input(m)
			return
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = at
		p._gui_input(e)
	click.call(6)
	check([p.from, p.to] == [6, 6] and page._which.text == "Bar 7", "one click takes one bar")
	click.call(9)
	check([p.from, p.to] == [6, 9], "the next one everything up to there")
	click.call(2)
	click.call(4, true)
	check([p.from, p.to] == [2, 4], "a stretch drawn with the button held")
	click.call(1, true)
	check([p.from, p.to] == [1, 2], "also backwards")
	page._move(1, 1)
	check([p.from, p.to] == [3, 4], "later")
	page._move(0, -1)
	page._move(0, -1)
	check([p.from, p.to] == [3, 3], "never less than a bar")
	for i in 9:
		page._move(1, 1)
	page._move(1, 1)
	check(p.to == 13 and App.marked[page._song()] == [13, 13], "and remembered: %s" % [App.marked])
	page.free()
	App.marked = {}


## Lining a recording up by tapping, listening and correcting.
func test_line_up() -> void:
	# Two taps in every bar of six beats, which the game used to take for bars.
	var six := {"bars": [], "sheet": {"bars": []}, "length": 271.27}
	for i in 107:
		six.bars.append({"t": i * 6 * 60.0 / 142, "n": i + 1})
		six.sheet.bars.append([i * 6.0, 6.0, 6.0, 1.0, i + 1])
	var tapped := [1.60, 2.99, 4.46, 5.78, 7.15, 8.52, 9.84, 11.10]
	check(Recording.ways_to_tap(six) == [1, 2, 3, 6] and Recording.guess_way(tapped, six, 279.9) == 2, "notices two taps in a bar")
	check(Recording.guess_way(range(8).map(func(i): return i * 2.65), six, 279.9) == 1 and Recording.guess_way(range(8).map(func(i): return i * 0.44), six, 279.9) == 6, "one in a bar, and one on every beat")
	check(Recording.places(six, 2).slice(0, 3) == [0.0, 0.5, 1.0] and absf(Recording.time_of(six, 1.5) - 9 * 60.0 / 142) < 0.001, "the places between the bar lines")
	var saints := App.arrange(song("When"), "Hard", 2)
	check(Recording.is_pickup(saints) and Recording.places(saints, 1)[0] == 1.0, "tapping begins after a pickup")
	# The screen itself, with a silent recording as long as the song at 9/10 of its speed.
	var keep := App.songs_dir
	App.songs_dir = "user://test_songs"
	DirAccess.make_dir_recursive_absolute(App.songs_dir)
	var f := FileAccess.open("user://tune.txt", FileAccess.WRITE)
	f.store_string("[Verse]\n" + "C G Am F ".repeat(10))
	f.close()
	var s: Dictionary = App.import_sheet("user://tune.txt")
	var chart := App.arrange(s, "Easy", 2)
	var hush := AudioStreamWAV.new()
	hush.format = AudioStreamWAV.FORMAT_16_BITS
	hush.mix_rate = 8000
	var d := PackedByteArray()
	d.resize(int(chart.length / 0.9 + 1.0) * 16000)
	hush.data = d
	hush.save_to_wav("user://hush.wav")
	check(Recording.attach(s, "user://hush.wav") == "", "a recording to test with")
	App.song = s
	var page: Control = load("res://scenes/line_up.tscn").instantiate()
	add_child(page)
	check(page._state == page.FIND and page._bar.visible and not page._strip.visible, "looks by itself first")
	_wait_for(page)
	check(page._state == page.REST and page._moves.visible == false and page._news.begins_with("The game could not"), "nothing to find in silence")
	page._begin()
	check(page._state == page.COUNT and not page._player.playing, "counts before it starts")
	page._process(3.1)
	check(page._state == page.TAP, "then the taps count")
	var half: float = chart.bars[1].t / 0.9 / 2
	for i in 10:
		page.add_tap(1.0 + i * half + (0.02 if i % 2 else -0.02))
	check(page._in_bar == 2 and page._taps[3][0] == 1.5, "half bars: %s" % [page._taps.slice(0, 4)])
	page._take_back()
	check(page._seconds.size() == 6 and page._taps.size() == 6, "takes taps back")
	page._go(page.CHECK)
	var off := func(p): return Recording.to_audio(page._sync, Recording.time_of(chart, p)) - (1.0 + p * half * 2)
	check(absf(off.call(0.0)) < 0.03 and page._moves.visible, "bar 1 fits")
	page._move(1, true)
	check(absf(off.call(0.0) - half / 2) < 0.04, "moves by a beat: %.3f" % off.call(0.0))
	page._move(-1, true)
	page._move(1, false)
	check(absf(off.call(0.0) - page.NUDGE) < 0.03, "and by a little")
	page._move(-1, false)
	# The tempo is a little off at the end, so tap there again.
	for i in 6:
		page.correct(1.0 + (30 + i * 0.5) * half * 2)
	check(range(0, 36, 3).all(func(p): return absf(off.call(float(p))) < 0.12), "tapped again near the end: %s" % [range(0, 36, 5).map(func(p): return snappedf(off.call(float(p)), 0.01))])
	check(page._hint.text.begins_with("Bar 33: the piano was "), page._hint.text)
	page.choose_way(1)
	check(page._taps[3][0] == 3.0, "the player knows better how they tap")
	page.choose_way(2)
	App.song["taps"] = page._taps
	page.free()
	# What an older version saved: every tap taken for a bar.
	App.song["taps"] = range(8).map(func(i): return [float(i), 1.0 + i * half])
	page = load("res://scenes/line_up.tscn").instantiate()
	add_child(page)
	_wait_for(page)
	check(page._state == page.CHECK and page._in_bar == 2 and page._taps[2][0] == 1.0, "understands old taps: %s" % [page._taps.slice(0, 3)])
	page.free()
	Synth.silence()
	for x in DirAccess.get_files_at(s.dir):
		DirAccess.remove_absolute(s.dir.path_join(x))
	DirAccess.remove_absolute(s.dir)
	DirAccess.remove_absolute(App.songs_dir)
	for x in ["user://tune.txt", "user://hush.wav"]:
		DirAccess.remove_absolute(x)
	App.songs_dir = keep
	App.song = {}


## Playing from the written page: the rules.
func test_reading() -> void:
	var chart := App.arrange(song("Minuet"), "Hard", 2)
	var notes := Judge.new(chart.notes).notes
	var known := []
	var r := Reading.new(chart, notes, 1, 2, true, 1.0, known)
	var play := func(who: Reading, wrong_in := -1):
		while not who.is_over():
			var asked := who.due()
			if who.bar_at(asked[0].t) == wrong_in:
				wrong_in = -1
				who.press(asked[0].m + 1, 0.0)
			for n in asked:
				who.press(n.m, 0.0)
	check(known.size() == chart.bars.size() and r.bar_at(r.due()[0].t) == 1, "begins at the first chosen bar")
	check(notes.filter(func(n): return n.state != Reading.OUT).all(func(n): return r.bar_at(n.t) in [1, 2]), "and asks only for the chosen ones")
	var said := []
	r.wrong.connect(func(m, asked): said.append([m, asked.size()]))
	var first: Dictionary = r.due()[-1]
	r.press(first.m + 1, 0.0)
	check(said == [[first.m + 1, r.due().size()]] and first.has("slip") and not r.is_stuck(), "a wrong key is told at once")
	r.press(first.m + 2, 0.0)
	check(r.is_stuck(), "help after the second one")
	play.call(r)
	var how := r.result()
	check(not r.is_stuck() and how.wrong == 2 and how.right < how.of and how.weak == [1, 1] and known[1] == 0 and known[2] == 1, "the weak bar is named: %s" % how)
	for i in 2:
		r = Reading.new(chart, notes, 1, 2, true, 1.0, known)
		check(not notes.any(func(n): return n.has("slip")), "a new time through begins clean")
		play.call(r)
	check(known[1] == 2 and known[2] == 2 and r.count_known() == 2 and r.result().right == r.result().of, "clean twice in a row is by heart")
	r = Reading.new(chart, notes, 1, 2, true, 1.0, known)
	check(r.is_by_heart(1) and not r.is_by_heart(3), "such a bar can be hidden")
	r.press(r.due()[0].m + 1, 0.0)
	check(not r.is_by_heart(1) and r.is_by_heart(2) and known[1] == 0, "and shows itself after a mistake")
	r = Reading.new(chart, notes, 5, 5, true, 1.0, known)
	r.helped = true
	play.call(r)
	check(known[5] == 0, "with the keys shown nothing is by heart")
	# In time.
	r = Reading.new(chart, notes, 1, 1, false, 1.0, known)
	var t: float = chart.bars[1].t
	r.press(1, t - 1.0)
	check(r.bars[1].wrong == 0, "keys during the count are no mistake")
	for n in r.due():
		r.press(n.m, n.t + 0.16)
	check(r.judge.counts[2] > 0, "late is told apart")
	r.update(chart.bars[2].t + 1.0)
	check(r.is_over() and r.bars[1].wrong > 0 and r.result().weak == [1, 1], "what nobody plays is missed")
	# The left hand while the right one plays.
	var half := App.arrange(song("Ode"), "Hard", 0)
	r = Reading.new(half, Judge.new(half.notes).notes, 0, 3, true)
	var spares := []
	r.spare.connect(func(n): spares.append(n.m))
	r.press(half.rest[0].m, 0.0)
	check(spares == [half.rest[0].m] and r.result().wrong == 0, "a key of the other hand is no mistake, but it is answered")
	r.press(r.due()[0].m, 0.0)
	r.press(r.due()[0].m + 1, 0.0)
	check(spares.size() == 1 and r.result().wrong == 1, "right and wrong keys are not called that")
	# In words.
	var keys := Theory.key_names([], 1)
	var c := {"m": 60, "s": "C"}
	var f := {"m": 66, "s": "F♯"}
	check(Reading.explain(65, [f], keys) == "You played F. The sheet says F♯.", "the note that was meant")
	check(Reading.explain(48, [c], keys) == "C is the right letter. Play it an octave higher." and Reading.explain(84, [c], keys).contains("2 octaves lower"), "the right letter in the wrong place")
	check(Reading.explain(62, [c, f], keys).ends_with("says C F♯."), "a chord")
	for title in ["Minuet", "When", "Für"]:
		var whole := App.arrange(song(title), "Hard", 2)
		for from in [0, 3]:
			var clicks := Reading.clicks(whole, from, whole.bars.size() - 1, 0.5)
			var start: float = whole.bars[from].t
			var counted := clicks.filter(func(k): return k.left > 0)
			var even := range(1, clicks.size()).all(func(i): return clicks[i].t > clicks[i - 1].t + 0.1)
			check(even and counted[-1].left == 1 and start - counted[0].t >= Section.BREATH * 0.5 - 0.01 and clicks.filter(func(k): return k.first and k.t > start + 0.01).all(func(k): return whole.bars.any(func(b): return absf(b.t - k.t) < 0.01)), "%s is counted in from bar %d" % [title, from + 1])


## The screen for it.
func test_read_page() -> void:
	App.song = song("Ode")
	App.marked = {}
	App.settings.by_heart = {}
	App.settings.read = {"diff": "Hard", "hand": 2, "in_time": false, "speed": 1.0, "hide": true, "keys": false}
	var page: Control = load("res://scenes/read.tscn").instantiate()
	add_child(page)
	for i in 4:
		await get_tree().process_frame
	check(page._page.to == 15 and page.reading.due()[0].t == 0.0 and get_viewport().disable_3d, "the whole song, from its first note")
	App.play_key(page.reading.due()[0].m + 1, 0.6)
	check(page._word.text.begins_with("You played") and page._page._at.ghosts.size() == 1, "a wrong key is said and drawn")
	for n in page.reading.due():
		App.play_key(n.m, 0.6)
	App.play_key(page.reading.due()[0].m + 1, 0.6)
	check(page._page._at.ghosts.map(func(g): return g.t) == [page.reading.due()[0].t], "at its own place, also right after the note before")
	var play := func():
		while not page.reading.is_over():
			for n in page.reading.due():
				App.play_key(n.m, 0.6)
				App.release_key(n.m)
	play.call()
	check(page._word.text.contains("right the first time") and page._weak.visible and page._page._at.ghosts.is_empty(), "the end says how it went: " + page._word.text)
	App.play_key(60, 0.6)
	check(page.reading.is_over(), "a late key does not begin anew")
	page._take_weak()
	check([page._page.from, page._page.to] == [0, 0] and page._whole.visible, "only the weak bar")
	for i in 2:
		page.begin()
		play.call()
	page.begin()
	check(page.reading.is_by_heart(0) and on_disk().settings.by_heart.values()[0].values()[0][0] == 2, "what is known is kept")
	page._way.hand = 0
	page.write()
	check(page.reading.count_known() == 0 and page._page._lines[0]._hands == [0], "for every hand by itself")
	page._way.in_time = true
	page.write()
	App.play_key(60, 0.6)
	check(page._running and page.now < 0.0, "in time it counts in first")
	page._process(0.3)
	check(page._word.text.is_valid_int() and page._click_at > 0, "aloud: " + page._word.text)
	page.free()
	check(not get_viewport().disable_3d, "the stage is back")
	App.marked = {}


## The song panel has to fit into a window of 1280 by 720, with everything that
## a song of your own can have to say.
func test_song_panel() -> void:
	var dir := "user://test_panel"
	DirAccess.make_dir_recursive_absolute(dir)
	FileAccess.open(dir.path_join("recording.mp3"), FileAccess.WRITE).store_string("x")
	var before := App.scores
	for venue in Career.VENUES.size():
		App.scores = {}
		Career.open(App.scores)
		App.scores.career.at = venue
		App.settings.merge({"mode": "Virtuoso", "diff": "Hard", "hand": 2}, true)
		var menu: Control = load("res://scenes/menu.tscn").instantiate()
		menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
		add_child(menu)
		menu.size = Vector2(1280, 720)
		for i in 2:
			await get_tree().process_frame  # it chooses a song by itself first
		App.song = song("Minuet").duplicate()
		App.song.merge({"dir": dir, "check": [4, 67, 70, 100], "ear": 99}, true)
		menu._show_song()
		menu._use_recording.text = "Play my recording along with the notes. It comes in at bar 26, so the song starts there."
		for i in 4:
			await get_tree().process_frame
		var tall: float = menu.get_child(0).get_combined_minimum_size().y
		check(menu._note.visible and menu._tools.visible and tall <= 720, "it fits at place %d: %d" % [venue, tall])
		menu.free()
	App.scores = before
	App.song = {}
	_erase(dir)
