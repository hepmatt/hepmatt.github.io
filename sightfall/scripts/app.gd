extends Node
## Global state: settings, MIDI input, the song library, and shared look.

signal key_down(midi: int, velocity: float)
signal key_up(midi: int)
signal view_changed
signal song_renewed(song: Dictionary)
signal sheet_read

const DIFFS := ["Easy", "Medium", "Hard"]
const HANDS := ["Right hand", "Left hand", "Both hands"]
const SHEET_EXT := ["musicxml", "xml", "mxl", "mid", "midi", "pdf", "txt"]
const FORMAT := 4  # raise this to have the library read every original file again

const PAPER := Color("e9ece5")
const INK := Color("1b241f")
const SOFT := Color("5c675f")
const FELT := Color("1d4a38")
const IVORY := Color("fbfbf8")
const WRONG := Color("e8553c")
const DIM := Color("a9b9af")  # quiet text on dark glass
const GOLD := Color("f0b54a")
const HAND_COLORS := [Color("1c5fa6"), Color("b4500f")]  # right, left

const PILL_COLORS := [Color("58a6ff"), Color("ffa22b")]  # the same hands, as lit glass
## In Arcade every letter has a color of its own instead. Sharps and flats take
## the color of their letter, on black glass.
const LETTER_COLORS := {"C": Color("ff2f45"), "D": Color("ffa531"), "E": Color("fff04d"), "F": Color("4fe05c"),
	"G": Color("3dccff"), "A": Color("8f74ff"), "B": Color("ff74d4")}
const MODES := ["Arcade", "Virtuoso"]
const MUTES := ["In Arcade", "Always", "Never"]
const LEVELS := ["Low", "Medium", "High"]
const VIEWS := ["Concert", "Practice"]

## Lowest and highest key for each common keyboard size.
const KEYBOARDS := {88: [21, 108], 76: [28, 103], 61: [36, 96], 49: [36, 84]}
## Two octaves on the computer keyboard, for playing without a piano.
const PC_KEYS := {KEY_A: 0, KEY_W: 1, KEY_S: 2, KEY_E: 3, KEY_D: 4, KEY_F: 5, KEY_T: 6, KEY_G: 7, KEY_Y: 8,
	KEY_H: 9, KEY_U: 10, KEY_J: 11, KEY_K: 12, KEY_O: 13, KEY_L: 14, KEY_P: 15, KEY_SEMICOLON: 16}

var settings := {"keyboard": 88, "own_sound": true, "mute": "In Arcade", "all_keys": false, "own_volume": 0.9, "rest_volume": 0.45, "crowd_volume": 0.7, "menu_volume": 0.4, "spacing": 1.0,
	"offset_ms": 0.0, "hand": 2, "mode": "Arcade", "diff": "Easy", "tempo": 1.0, "wait": false, "recording": true, "hide_letters": false, "background": true, "sheet": true, "chords": true, "graphics": "", "view": "Concert", "player": "",
	"scale": {"root": 0, "type": "Major", "pattern": 0, "speed": 1.0}, "learned": {}, "practice": {"speed": 0.7, "wait": false}, "look": Wardrobe.DEFAULT}
var settings_path := "user://settings.json"
## Best results, the rank, money and what it bought, and the places to perform,
## see Scores, Purse and Career. They stay with the Windows user, so a new
## version of the program finds them again.
var scores := {}
## Who plays: {"id", "name", "pin"}, see Roster. Until somebody has said so, it
## is the one from the last time, and signed_in is false.
var player := {}
var signed_in := false
var players_dir := "user://players"
## From before there were players. It is read once, for the first of them.
var scores_path := "user://scores.json"
var body := FontVariation.new()
var body_bold := FontVariation.new()
var display := FontVariation.new()

var song := {}
## Next to the program when that folder is writable, so that copying the
## program's folder to another computer brings the songs along.
var songs_dir := "user://songs"
var demo := false
## The scale exercise being played, or empty for a song.
var training := {}
## The bars being practiced, as {"from", "to", "speed", "wait"}, or empty.
var section := {}
var marked := {}  # song -> the bars chosen last, until the program closes
var midi_names: PackedStringArray = []
var pc_octave := 60
## The keys make no sound of their own, because the game plays the song.
var muted := false
## The player was asked to turn the piano itself down.
var piano_down := false
## For trying things out, or null. Nothing is kept while it is there.
var dev: DevMode
## The clip of the audience to be shown, see DevMode, or empty for real play.
var clip := {}

var _usual := settings.duplicate(true)  # how a new player begins
var _pc_down := {}
var _last_scan := 0.0
var _midi_open := false
var screen := "menu"
var reading := PackedStringArray()  # sheets to be read into the library, the first one right now
var read := []  # [path, song or error text] of the ones the menu has not shown yet
var _reader: Thread
var _renewal: Thread  # reads an old song again
var _ear: Matcher  # lines one up again
var _tried: Array = []  # loose files in the songs folder that were read already


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.has_feature("windows") and OS.has_feature("template"):
		var beside := OS.get_executable_path().get_base_dir().path_join("Songs")
		if DirAccess.make_dir_recursive_absolute(beside) == OK and _can_write(beside):
			songs_dir = beside
	DirAccess.make_dir_recursive_absolute(songs_dir)
	_setup_font(body, "res://fonts/LibreFranklin.ttf", 500)
	_setup_font(body_bold, "res://fonts/LibreFranklin.ttf", 750)
	_setup_font(display, "res://fonts/Besley.ttf", 800)
	_read_players()
	get_tree().root.theme = _make_theme()
	if _needs_restart() and "--restarted" not in OS.get_cmdline_user_args():
		_restart()
		return
	scan_midi()


func _read_players() -> void:
	var saved = read_json(settings_path)
	if saved is Dictionary:
		_take(saved, settings.keys())
	if not KEYBOARDS.has(int(settings.keyboard)):
		settings.keyboard = 88
	settings.keyboard = int(settings.keyboard)
	if settings.mute not in MUTES:
		settings.mute = "In Arcade"
	var everybody := Roster.all(players_dir)
	if everybody.is_empty():
		everybody = [_first_player(saved)]
	var last := maxi(0, everybody.find_custom(func(p): return p.id == settings.player))
	load_player(everybody[last])
	signed_in = not Roster.must_ask(everybody) or "--player=" + player.id in OS.get_cmdline_user_args()


## Takes over what one person did before there were players. The old scores stay
## where they are, and so does a copy of the old settings.
func _first_player(saved: Variant) -> Dictionary:
	var before = read_json(scores_path)
	if before is Dictionary:
		DirAccess.copy_absolute(settings_path, settings_path.get_basename() + "_before_players.json")
	return Roster.add(players_dir, "", before if before is Dictionary else {}, saved if saved is Dictionary else {})


func load_player(who: Dictionary) -> void:
	player = {"id": who.id, "name": who.name, "pin": who.pin}
	settings.player = who.id
	scores = who.scores
	Purse.open(scores)
	Career.open(scores)
	for k in Roster.MINE:
		settings[k] = _usual[k].duplicate(true) if _usual[k] is Dictionary else _usual[k]
	_take(who.settings, Roster.MINE)
	settings.hand = clampi(int(settings.hand), 0, 2)
	settings.scale.merge(_usual.scale)
	if settings.scale.type not in Scales.TYPES:
		settings.scale.type = "Major"
	if settings.mode not in MODES:
		settings.mode = "Arcade"
	if settings.diff not in DIFFS:
		settings.diff = "Easy"
	settings.look = Wardrobe.tidy(settings.look, Purse.owned(scores))


## Somebody else sits down to play.
func sign_in(who: Dictionary) -> void:
	set_dev(false)
	load_player(who)
	signed_in = true
	save_settings()
	Stage.move_to(Career.at(scores))


func _take(saved: Dictionary, keys: Array) -> void:
	for k in keys:
		if saved.has(k) and (typeof(saved[k]) == typeof(settings[k]) or (saved[k] is float and settings[k] is int)):
			settings[k] = saved[k]


func _can_write(dir: String) -> bool:
	var probe := dir.path_join(".write_test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


## The picture quality in use: the player's choice, or a guess from the chip.
func graphics() -> String:
	if settings.graphics in LEVELS:
		return settings.graphics
	var chip := RenderingServer.get_video_adapter_name().to_lower()
	for strong in ["geforce", "rtx", "radeon rx", "arc", "apple"]:
		if chip.contains(strong):
			return "Medium"
	return "Low"


## High uses effects that only the other renderer has, and that one can only
## be chosen as the program starts. So the change restarts it.
func set_graphics(level: String) -> void:
	settings.graphics = level
	save_settings()
	Stage.set_level(level)
	if _needs_restart():
		_restart()


## The whole hall, or only what is needed to read and play. Works at any time.
func set_view(view: String) -> void:
	settings.view = view
	save_settings()
	Stage.set_practice(view == "Practice")
	view_changed.emit()


func other_view() -> String:
	return "Concert" if settings.view == "Practice" else "Practice"


func _needs_restart() -> bool:
	var rich := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	return OS.has_feature("template") and DisplayServer.get_name() != "headless" and rich != (graphics() == "High")


func _restart() -> void:
	var args := ["--rendering-method", "forward_plus" if graphics() == "High" else "gl_compatibility", "--", "--restarted"]
	if signed_in:
		args.append("--player=" + player.id)
	OS.set_restart_on_exit(true, PackedStringArray(args))
	get_tree().quit()


func save_scores() -> void:
	if not dev:
		_save_player()


## The computer's settings in one file, the player's with all that is theirs.
func save_settings() -> void:
	var shared := settings.duplicate()
	for k in Roster.MINE:
		shared.erase(k)
	write_json(settings_path, shared)
	_save_player()


func _save_player() -> void:
	var mine := {}
	for k in Roster.MINE:
		mine[k] = settings[k]
	var who := player.merged({"scores": scores, "settings": mine})
	if dev:
		who.scores = dev.kept.scores
		mine.merge({"look": dev.kept.look, "learned": dev.kept.learned}, true)
	Roster.save(players_dir, who)


func set_dev(on: bool) -> void:
	if on == (dev != null):
		return
	if on:
		dev = DevMode.new()
		add_child(dev)
		dev.toggle()
	else:
		var old := dev
		dev = null
		old.leave()
		old.queue_free()


# --- Playing input ----------------------------------------------------------

## Windows only lists a keyboard that was there when the ports were opened,
## so opening them again is how a newly plugged-in one is found.
func scan_midi() -> void:
	if OS.get_name() == "Linux" and not DirAccess.dir_exists_absolute("/dev/snd"):
		return  # Godot 4.8 crashes when a Linux machine has no sound devices.
	if _midi_open:
		OS.close_midi_inputs()
	OS.open_midi_inputs()
	_midi_open = true
	midi_names = OS.get_connected_midi_inputs()


func _process(delta: float) -> void:
	_last_scan += delta
	if midi_names.is_empty() and _last_scan > 3.0:
		_last_scan = 0.0
		scan_midi()


func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo and (e.physical_keycode if e.physical_keycode else e.keycode) == KEY_V:
		set_view(other_view())


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_D and e.ctrl_pressed and e.shift_pressed and signed_in:
			if dev:
				dev.turn_off()
			else:
				set_dev(true)
			get_viewport().set_input_as_handled()
		elif dev and (e.keycode == KEY_F1 or (e.keycode == KEY_ESCAPE and dev.is_open())):
			dev.toggle()
			get_viewport().set_input_as_handled()
		elif dev and dev.is_open():
			get_viewport().set_input_as_handled()  # nothing for the screen behind it
	if e is InputEventMIDI:
		match e.message:
			MIDI_MESSAGE_NOTE_ON:
				if e.velocity > 0:
					play_key(e.pitch, e.velocity / 127.0)
				else:
					release_key(e.pitch)
			MIDI_MESSAGE_NOTE_OFF:
				release_key(e.pitch)
			MIDI_MESSAGE_CONTROL_CHANGE:
				if e.controller_number == 64:
					Synth.set_pedal(e.controller_value >= 64)
				elif e.controller_number in [120, 123]:
					Synth.silence("you")


## Called by the game screen only, so typing elsewhere never plays notes.
func read_pc_key(e: InputEventKey) -> void:
	var code: int = e.physical_keycode if e.physical_keycode else e.keycode
	if e.echo:
		return
	if e.pressed and code in [KEY_Z, KEY_X]:
		pc_octave = clampi(pc_octave + (12 if code == KEY_X else -12), 24, 84)
	elif PC_KEYS.has(code):
		if e.pressed:
			_pc_down[code] = pc_octave + PC_KEYS[code]
			play_key(_pc_down[code], 0.7)
		elif _pc_down.has(code):
			release_key(_pc_down[code])
			_pc_down.erase(code)


func play_key(midi: int, velocity: float) -> void:
	if settings.own_sound and not muted:
		Synth.note_on(midi, velocity, "you", settings.own_volume)
	key_down.emit(midi, velocity)


## pedal: the key goes up and its string rings on, until Synth.note_off.
func release_key(midi: int, pedal := false) -> void:
	if not pedal:
		Synth.note_off(midi, "you")
	key_up.emit(midi)


# --- Songs ------------------------------------------------------------------

## The player's own songs by name, then the starter songs from easy to hard.
## A song in the library is a folder with the original file and song.json,
## which holds the score as it was read.
func list_songs() -> Array:
	var songs := []
	var starter := []
	var starters := Array(DirAccess.get_files_at("res://songs"))
	starters.sort()
	for f in starters:
		if f.get_extension() == "musicxml":
			var s = read_sheet("res://songs/" + f)
			if s is Dictionary:
				s["dir"] = ""
				starter.append(s)
	for d in DirAccess.get_directories_at(songs_dir):
		var dir := songs_dir.path_join(d)
		var s = read_json(dir.path_join("song.json"))
		if not s is Dictionary:
			s = _read_original(dir)
			if not s is Dictionary:
				continue
			s["dir"] = dir
			save_song(s)
		s["dir"] = dir
		songs.append(s)
	songs.sort_custom(func(a, b): return a.title.naturalnocasecmp_to(b.title) < 0)
	return songs + starter


## Whether the song was read by an older version, which knew less.
func is_old(s: Dictionary) -> bool:
	return s.dir != "" and s.get("format", 0) != FORMAT


## Reads files into the library, one after the other. It can take a while, so
## it goes on whatever screen is shown.
func read_in(paths: PackedStringArray) -> void:
	reading.append_array(paths)
	if _reader:
		return
	while reading:
		_reader = Thread.new()
		_reader.start(import_sheet.bind(reading[0]))
		await get_tree().process_frame
		while _reader.is_alive():
			await get_tree().process_frame
		read.append([reading[0], _reader.wait_to_finish()])
		reading.remove_at(0)
		_reader = null
		sheet_read.emit()


## Reads the old ones among these songs again, one after the other, beside
## whatever else goes on. The one that is selected goes first and fast.
func renew(songs: Array) -> void:
	if _renewal or _ear:
		return
	var old := songs.filter(is_old)
	while old:
		var at := maxi(0, old.find_custom(func(s): return s.dir == song.get("dir", "")))
		var dir: String = old.pop_at(at).dir
		_renewal = Thread.new()
		_renewal.start(_read_original.bind(dir, song.get("dir", "") == dir))
		while _renewal.is_alive():
			await get_tree().process_frame
		var new = _renewal.wait_to_finish()
		_renewal = null
		var had = read_json(dir.path_join("song.json"))
		if not had is Dictionary:
			continue  # It was removed meanwhile.
		if new is Dictionary:
			for k in ["title", "swap", "beats", "bpm"]:
				if had.has(k):
					new[k] = had[k]
			# What the game found goes by the bars it read, so it has to look
			# again if there are more or fewer now.
			var same: bool = had.get("bars", []).size() == new.get("bars", []).size()
			new["found"] = had.get("found", false) and same
			new["taps"] = had.get("taps", []) if same or not had.get("found", false) else []
			for k in ["ear", "tapped"]:
				if had.has(k) and (same or k != "ear"):
					new[k] = had[k]
		else:
			new = had
		new["dir"] = dir
		new["format"] = FORMAT
		save_song(new)
		song_renewed.emit(new)
	_listen_again(songs)


## Looks for songs in their recordings beside the menu, also again for those
## that an older version found, which it did worse. Not while somebody plays:
## it takes every processor for some seconds.
func _listen_again(songs: Array) -> void:
	for old in songs.duplicate():
		while screen == "game":
			await get_tree().process_frame
		var s = read_json(old.dir.path_join("song.json")) if old.dir else null
		if not s is Dictionary:
			continue
		s["dir"] = old.dir
		if not Recording.is_unheard(s):
			continue
		var sound := Recording.stream(s)
		if sound == null:
			s["ear"] = Matcher.EAR  # nothing there to hear
			save_song(s)
			song_renewed.emit(s)
			continue
		var chart := Recording.chart(s)
		_ear = Matcher.new()
		var tapped: Array = s.get("tapped", []) if s.get("found", false) else s.get("taps", [])
		_ear.start(sound, chart, Recording.places(chart, Recording.ways_to_tap(chart)[-1]), tapped)
		while _ear.result.is_empty():
			await get_tree().process_frame
		var r := _ear.result
		_ear.stop()
		_ear = null
		var now = read_json(old.dir.path_join("song.json"))
		if not now is Dictionary or now.get("taps") != s.get("taps"):
			continue  # It was removed or lined up meanwhile.
		if r.get("sure", false) and r.get("taps", []).size() >= 2:
			s["taps"] = r.taps
			s["found"] = true
			if tapped:
				s["tapped"] = tapped
		s["ear"] = Matcher.EAR
		save_song(s)
		song_renewed.emit(s)


func _read_original(dir: String, fast := true) -> Variant:
	var s: Variant
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in SHEET_EXT:
			s = read_sheet(dir.path_join(f), fast)
	return s


func _exit_tree() -> void:
	for t in [_reader, _renewal]:
		if t:
			SheetReader.stop = true
			t.wait_to_finish()
	if _ear:
		_ear.stop()


func save_song(s: Dictionary) -> Error:
	if s.dir == "":
		return OK
	if not s.has("format"):
		s["format"] = FORMAT
	return write_json(s.dir.path_join("song.json"), s)


## Reads any supported file. Returns a score, or a sentence saying why not.
func read_sheet(path: String, fast := true) -> Variant:
	var ext := path.get_extension().to_lower()
	if ext in ["mscz", "mscx"]:
		return "MuseScore's own files can't be read here. In MuseScore, choose File, Export, then MusicXML."
	if ext in ["png", "jpg", "jpeg", "webp"]:
		return "That is a picture, so it holds no notes to read. Look for a MusicXML or MIDI version of the song."
	if ext not in SHEET_EXT:
		return "Use a MusicXML, MIDI, PDF or text file."
	var bytes := MusicXml.unpack(path) if ext == "mxl" else FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return "The file is empty or could not be opened."
	var score: Variant
	match ext:
		"mid", "midi":
			score = MidiFile.read(bytes)
		"pdf":
			score = _read_pdf(bytes, fast)
		"txt":
			score = ChordSheet.read(bytes.get_string_from_utf8())
		_:
			score = MusicXml.read(bytes)
	if score is Dictionary and score.title == "":
		score.title = path.get_file().get_basename().replace("_", " ")
	return score


## A PDF can hold pictures of a score, or chords over lyrics as text.
func _read_pdf(bytes: PackedByteArray, fast: bool) -> Variant:
	var pdf := PdfText.read(bytes)
	if not pdf.ok:
		return pdf.error
	var score: Variant = "No music could be found in this PDF. A MIDI or MusicXML file of the song always works."
	if pdf.images:
		score = SheetReader.read(pdf.images, fast)
		if score is Dictionary:
			var lines := Array(pdf.text.split("\n", false)).map(func(l): return l.strip_edges()).filter(func(l): return l != "")
			if lines and lines[0].length() < 80:
				score.title = lines[0]
				if lines.size() > 1 and lines[1].length() < 60 and not lines[1].contains(":"):
					score.composer = lines[1]
			return score
	var chords = ChordSheet.read(pdf.text)
	return chords if chords is Dictionary else score


## Sheet music that somebody put straight into the songs folder: every file is
## tried once each time the game runs, unless it is in the library already.
func loose_sheets() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(songs_dir):
		var kept := songs_dir.path_join(f.get_basename()).path_join("original." + f.get_extension().to_lower())
		var path := songs_dir.path_join(f)
		if f.get_extension().to_lower() in SHEET_EXT and not f in _tried and not FileAccess.file_exists(kept) and not _is_added(path):
			_tried.append(f)
			out.append(path)
	return out


## Whether a song in the library holds the very same file. The name doesn't
## tell, because a folder can't have every name that a file has.
func _is_added(path: String, but := "") -> bool:
	for d in DirAccess.get_directories_at(songs_dir):
		var dir := songs_dir.path_join(d)
		if dir != but and _sheets_in(dir).any(_are_same.bind(path)):
			return true
	return false


func _sheets_in(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir)).filter(func(f): return f.get_extension().to_lower() in SHEET_EXT).map(func(f): return dir.path_join(f))


func _are_same(a: String, b: String) -> bool:
	return FileAccess.get_size(a) == FileAccess.get_size(b) and FileAccess.get_md5(a) == FileAccess.get_md5(b)


## What goes when a song goes: its folder, and the file it was made from if that
## still lies straight in the songs folder. It would be added again otherwise.
func parts_of(s: Dictionary) -> PackedStringArray:
	var out := PackedStringArray([s.dir])
	var own := _sheets_in(s.dir)
	for path in _sheets_in(songs_dir):
		if own.any(_are_same.bind(path)) and not _is_added(path, s.dir):
			out.append(path)
	return out


## Copies a file into the library. Returns the new song, or an error text.
func import_sheet(path: String) -> Variant:
	var s = read_sheet(path)
	if not s is Dictionary:
		return s
	var dir := _new_dir(path.get_file().get_basename())
	if DirAccess.copy_absolute(path, dir.path_join("original." + path.get_extension().to_lower())) != OK:
		return "The file could not be copied into the song folder."
	return _store(s, dir)


## Adds a chord sheet copied as text, for example from a web page.
func import_text(text: String) -> Variant:
	var s = ChordSheet.read(text)
	if not s is Dictionary:
		return s
	if s.title == "":
		s.title = "Pasted chords"
	var dir := _new_dir(s.title)
	var f := FileAccess.open(dir.path_join("original.txt"), FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()
	return _store(s, dir)


func _store(s: Dictionary, dir: String) -> Variant:
	s["dir"] = dir
	return s if save_song(s) == OK else "The song could not be saved."


func _new_dir(title: String) -> String:
	var base := title.validate_filename().strip_edges().left(60).rstrip(". ")
	if base == "":
		base = "Song"
	var dir := songs_dir.path_join(base)
	var n := 2
	while DirAccess.dir_exists_absolute(dir):
		dir = songs_dir.path_join("%s (%d)" % [base, n])
		n += 1
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func arrange(s: Dictionary, diff: String, hand: int, mode := "Virtuoso") -> Dictionary:
	var keys: Array = KEYBOARDS[settings.keyboard]
	return Arranger.arrange(s, diff, hand, keys[0], keys[1], mode == "Arcade")


func open_screen(to: String) -> void:
	Synth.silence()
	muted = false
	screen = to
	get_tree().change_scene_to_file("res://scenes/%s.tscn" % to)


# --- Helpers ----------------------------------------------------------------

func read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Writes to a temp file first, so a crash cannot leave half a file behind.
func write_json(path: String, data: Variant) -> Error:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data))
	f.close()
	return DirAccess.rename_absolute(path + ".tmp", path)


func label(text: String, size := 18, color := IVORY, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	return l


func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	return b


## A solid button for the main action.
func paint(b: Button, bg: Color, fg: Color) -> Button:
	b.add_theme_stylebox_override("normal", box(bg))
	b.add_theme_stylebox_override("hover", box(bg.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", box(bg.darkened(0.15)))
	b.add_theme_stylebox_override("disabled", box(Color(bg, 0.25)))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, fg)
	b.add_theme_color_override("font_disabled_color", Color(IVORY, 0.4))
	return b


## A button that shows nothing but a color, framed when it is the chosen one.
func swatch(b: Button, color: Color, chosen: bool) -> void:
	for state in ["normal", "hover", "pressed"]:
		var look := box(color, GOLD if chosen else Color(1, 1, 1, 0.6 if state == "hover" else 0.22), 12, 3 if chosen else 1)
		look.set_corner_radius_all(6)
		b.add_theme_stylebox_override(state, look)


## The dark panes that everything on top of the hall is written on.
func glass(pad := 24) -> StyleBoxFlat:
	var s := box(Color(0.022, 0.034, 0.030, 0.86), Color(1, 1, 1, 0.10), pad, 1)
	s.set_corner_radius_all(8)
	return s


func _disc(color: Color) -> ImageTexture:
	var img := Image.create_empty(22, 22, false, Image.FORMAT_RGBA8)
	for y in 22:
		for x in 22:
			img.set_pixel(x, y, Color(color, clampf(10.5 - Vector2(x - 10.5, y - 10.5).length(), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


func box(bg: Color, border := Color.TRANSPARENT, pad := 12, width := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(3)
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.65
	s.content_margin_bottom = pad * 0.65
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(width)
	return s


func _setup_font(f: FontVariation, path: String, weight: int) -> void:
	f.base_font = load(path)
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	f.fallbacks = [load("res://fonts/Accidentals.ttf")]


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body
	t.default_font_size = 18
	for type in ["Button", "OptionButton", "CheckButton"]:
		t.set_stylebox("normal", type, box(Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.16), 12, 1))
		t.set_stylebox("hover", type, box(Color(1, 1, 1, 0.15), Color(1, 1, 1, 0.35), 12, 1))
		t.set_stylebox("pressed", type, box(GOLD, GOLD, 12, 1))
		t.set_stylebox("hover_pressed", type, box(GOLD.lightened(0.15), GOLD, 12, 1))
		t.set_stylebox("disabled", type, box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.07), 12, 1))
		var focus := box(Color.TRANSPARENT, IVORY)
		focus.set_expand_margin_all(3)
		t.set_stylebox("focus", type, focus)
		for c in ["font_color", "font_hover_color", "font_focus_color"]:
			t.set_color(c, type, IVORY)
		for c in ["font_pressed_color", "font_hover_pressed_color"]:
			t.set_color(c, type, INK)
		t.set_color("font_disabled_color", type, Color(IVORY, 0.38))
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(s, "CheckButton", box(Color.TRANSPARENT, Color.TRANSPARENT, 4))
	t.set_color("font_pressed_color", "CheckButton", IVORY)
	t.set_color("font_hover_pressed_color", "CheckButton", IVORY)
	t.set_stylebox("panel", "PanelContainer", glass())
	t.set_stylebox("slider", "HSlider", box(Color(1, 1, 1, 0.18), Color.TRANSPARENT, 3))
	for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(state, "HSlider", _disc(IVORY if state != "grabber_highlight" else GOLD))
	t.set_stylebox("grabber_area", "HSlider", box(GOLD, Color.TRANSPARENT, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color.TRANSPARENT, 3))
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.4), Color(1, 1, 1, 0.16), 10, 1))
	t.set_color("font_color", "LineEdit", IVORY)
	return t
