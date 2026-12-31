class_name Intake
extends Node
## Takes in new songs. Sheets and recordings may come in any order, dropped on
## the window, chosen, or saved into the songs folder. It reads the sheets,
## finds out which recording belongs to which song, by the name and by
## listening, and lines the two up. All of it goes on beside whatever screen is
## shown, only listening waits while somebody plays, because it takes every
## processor for some seconds.

signal changed  # what there is to say
signal added(song: Dictionary)
signal renewed(song: Dictionary)  # it was read again, or has a recording now

const LOOK := 1.5  # seconds between two looks into the songs folder
const BUSY := ["game", "line_up"]  # screens that need the processors for themselves

var reading := PackedStringArray()  # sheets, and folders of songs, to be read. The first one right now
## What became of the files, for the menu to show: song folder or file name ->
## [text, whether it went well]. It stays until new files come.
var news := {}

var latest := {}  # a song that the menu has yet to show

var _doing := ""  # what goes on now
var _recordings: Array = []  # [path, songs to choose from or null for all, whether to say so if none fits]
var _lonely: Array = []  # recordings that no song fits yet
var _new: Array = []  # folders of the songs added since the program started
var _due: Array = []  # songs to look after
var _pair := []  # one sheet and one recording that came together: [path, path]
var _waits := {}  # song folder -> the file name of its recording, to say how it went
var _tending := false
var _reader: Thread
var _renewal: Thread  # reads an old song again
var _ear: Matcher
var _sizes := {}  # files in the songs folder at the last look
var _tried := {}  # those that were read, or tried, since the program started


func _ready() -> void:
	get_window().files_dropped.connect(add)


func _exit_tree() -> void:
	for t in [_reader, _renewal]:
		if t:
			SheetReader.stop = true
			t.wait_to_finish()
	if _ear:
		_ear.stop()


func is_busy() -> bool:
	return reading or _recordings or _waits or _doing


## What goes on right now, in a sentence.
func doing() -> String:
	if reading:
		return "Reading %s. A long PDF can take a minute." % reading[0].get_file()
	if _ear and _doing:
		return "%s %d%%" % [_doing, roundi(_ear.progress * 100)]
	return _doing


# --- Files that come in ------------------------------------------------------

## Files or folders that the player dropped or chose.
func add(paths: PackedStringArray) -> void:
	if not is_busy():
		news.clear()
	var files := PackedStringArray()
	for p in paths:
		files.append_array(_inside(p) if DirAccess.dir_exists_absolute(p) else PackedStringArray([p]))
	var sounds := Array(files).filter(_is_sound)
	var sheets := Array(files).filter(func(f): return not _is_sound(f))
	if sounds.size() == 1 and sheets.size() == 1:
		_pair = [sheets[0], sounds[0]]
	if files.is_empty():
		news[""] = ["There is no sheet music in that folder, and no recording.", false]
	_take(sheets, sounds)


func _take(sheets: Array, sounds: Array) -> void:
	for p in sounds:
		_recordings.append([p, null, true])
	if sheets:
		read_in(PackedStringArray(sheets))
	changed.emit()
	if sounds:
		renew(_due)


static func _is_sound(path: String) -> bool:
	return path.get_extension().to_lower() in Recording.EXT + Recording.APPLE


static func _inside(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.get_extension().to_lower() in App.SHEET_EXT or _is_sound(f):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_inside(dir.path_join(d)))
	return out


## Has it look for new files as long as this screen is open.
func watch(screen: Node) -> void:
	if App.in_browser:
		return
	var again := Timer.new()
	again.timeout.connect(look)
	screen.add_child(again)
	again.start(LOOK)
	look()


## Looks for what somebody saved straight into the songs folder: files, or a
## folder with a sheet in it. One that still grows is left for the next look.
func look() -> void:
	var sizes := {}
	var sheets := []
	var sounds := []
	for f in DirAccess.get_files_at(App.songs_dir):
		var path := App.songs_dir.path_join(f)
		if (f.get_extension().to_lower() in App.SHEET_EXT or _is_sound(f)) and not f.get_basename().ends_with(".temp"):
			sizes[path] = FileAccess.get_size(path)
	for d in DirAccess.get_directories_at(App.songs_dir):
		var dir := App.songs_dir.path_join(d)
		if not FileAccess.file_exists(dir.path_join("song.json")) and App.sheets_in(dir):
			sizes[dir] = Array(DirAccess.get_files_at(dir)).reduce(func(sum, f): return sum + FileAccess.get_size(dir.path_join(f)), 0)
	for path in sizes:
		var size: int = sizes[path]
		if size <= 0 or _sizes.get(path) != size or _tried.get(path) == size:
			continue
		_tried[path] = size
		if not _is_sound(path):
			if App.song_of(path) == null:
				sheets.append(path)
		elif not _is_known(path, size):
			sounds.append(path)
	_sizes = sizes
	if sheets or sounds:
		if not is_busy():
			news.clear()
		_take(sheets, sounds)


## Whether a recording in the songs folder was tried before, or is that of a
## song already. One that no song fitted waits for a new sheet.
func _is_known(path: String, size: int) -> bool:
	var id := _id(path, size)
	if not App.settings.known.has(id):
		if not App.own_songs().any(func(s): return Recording.path(s) and App.are_same(Recording.path(s), path)):
			return false
		_keep(path, true)
	elif not App.settings.known[id] and not path in _lonely:
		_lonely.append(path)
	return true


static func _id(path: String, size: int) -> String:
	return "%s|%d" % [path.get_file(), size]


## Remembers a recording that lies in the songs folder, and whether a song has it.
func _keep(path: String, placed: bool) -> void:
	_lonely.erase(path)
	if not placed:
		_lonely.append(path)
	if path.get_base_dir() == App.songs_dir:
		App.settings.known[_id(path, FileAccess.get_size(path))] = placed
		App.save_shared()  # and not the player, who may be changing their name right now


# --- Sheets ------------------------------------------------------------------

## Reads sheets into the library, one after the other.
func read_in(paths: PackedStringArray) -> void:
	reading.append_array(paths)
	if _reader:
		return
	var fresh := []
	while reading:
		var path := reading[0]
		var got: Variant = App.song_of(path)
		var had := got is Dictionary
		if not had:
			_reader = Thread.new()
			_reader.start(App.adopt.bind(path) if DirAccess.dir_exists_absolute(path) else App.import_sheet.bind(path))
			await get_tree().process_frame
			while _reader.is_alive():
				await get_tree().process_frame
			got = _reader.wait_to_finish()
			_reader = null
		reading.remove_at(0)
		if got is Dictionary:
			news[got.dir] = ["%s is in your songs already." % got.title if had else "Added %s." % got.title, true]
			if _pair and _pair[0] == path:
				_pair[0] = got.dir
			if not had:
				_new.append(got.dir)
				if Recording.path(got):  # it came in one folder with the sheet
					_waits[got.dir] = Recording.path(got).get_file()
			fresh.append(got.dir)
			latest = got
			added.emit(got)
		else:
			news[path.get_file()] = ["%s was not added. %s" % [path.get_file(), got], false]
		changed.emit()
	# A recording that no song fitted may belong to one of these.
	for path in _lonely:
		if fresh and FileAccess.file_exists(path):
			_recordings.append([path, fresh, false])
	if _recordings or _waits:
		renew(App.own_songs())


# --- Looking after the songs --------------------------------------------------

## Does what there is to do for these songs, one after the other: reads the ones
## again that an older version had read, and looks for songs in their recordings
## that nobody has lined up, or that an older version found, which it did worse.
## New recordings go before all of that, and the song that is selected first.
func renew(songs: Array) -> void:
	_due = songs.filter(func(s): return s.dir != "")
	if _tending:
		return
	_tending = true
	while true:
		if _recordings and not reading:
			var next: Array = _recordings.pop_front()
			if next[2] or next[0] in _lonely:
				await _place(next[0], next[1], next[2])
			_doing = ""
			changed.emit()
			continue
		var at := _next(App.is_old)
		if at >= 0:
			await _read_again(_due.pop_at(at).dir)
			continue
		at = _next(func(s): return _waits.has(s.dir))
		if at < 0:
			at = _next(func(_s): return true)
		if at < 0:
			if not reading or not _recordings:
				break
			await get_tree().process_frame  # they wait for the sheets
			continue
		var dir: String = _due.pop_at(at).dir
		var s = _load(dir)
		if s and not App.is_old(s) and Recording.is_unheard(s):
			await _line_up(s)
		_tell(dir)
	_tending = false
	_waits.clear()


func _next(which: Callable) -> int:
	var at := _due.find_custom(func(s): return s.dir == App.song.get("dir", "") and which.call(s))
	return at if at >= 0 else _due.find_custom(which)


## The song as it is on the disk now, or null if it was removed.
static func _load(dir: String) -> Variant:
	var s = App.read_json(dir.path_join("song.json"))
	if s is Dictionary:
		s["dir"] = dir
		return s
	return null


func _read_again(dir: String) -> void:
	_renewal = Thread.new()
	_renewal.start(App.read_original.bind(dir, App.song.get("dir", "") == dir))
	while _renewal.is_alive():
		await get_tree().process_frame
	var new = _renewal.wait_to_finish()
	_renewal = null
	var had = _load(dir)
	if had == null:
		return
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
	new["format"] = App.FORMAT
	App.save_song(new)
	_due.append(new)  # now for its recording
	renewed.emit(new)


## Listens for a song in a recording. The result is empty if it can't be heard.
func _hear(s: Dictionary, sound: AudioStream) -> Dictionary:
	while App.screen in BUSY:
		await get_tree().process_frame
	var chart := Recording.chart(s)
	var tapped: Array = s.get("tapped", []) if s.get("found", false) else s.get("taps", [])
	_ear = Matcher.new()
	_ear.start(sound, chart, Recording.places(chart, Recording.ways_to_tap(chart)[-1]), tapped)
	while _ear.result.is_empty():
		await get_tree().process_frame
	var r := _ear.result
	_ear.stop()
	_ear = null
	return r


static func _is_sure(r: Dictionary) -> bool:
	return r.get("sure", false) and r.get("taps", []).size() >= 2


func _line_up(s: Dictionary) -> void:
	var sound := Recording.stream(s)
	var r := {}
	if sound:
		if _waits.has(s.dir):
			_doing = "Finding %s in its recording." % s.title
			changed.emit()
		r = await _hear(s, sound)
		_doing = ""
		var now = _load(s.dir)
		if now == null or now.get("taps") != s.get("taps"):
			return  # It was removed or lined up meanwhile.
	_note(s, r)


## Keeps what was heard of a song.
func _note(s: Dictionary, r: Dictionary) -> void:
	if _is_sure(r):
		var tapped: Array = s.get("tapped", []) if s.get("found", false) else s.get("taps", [])
		if tapped:
			s["tapped"] = tapped
		s["taps"] = r.taps
		s["found"] = true
		if _waits.has(s.dir):
			news[s.dir] = [("%s is ready, and your recording plays along. " % s.title + Recording.remarks(Recording.chart(s), r, "choose Line up recording")).strip_edges(), true]
			_waits.erase(s.dir)
	s["ear"] = Matcher.EAR
	App.save_song(s)
	renewed.emit(s)
	changed.emit()


## A song whose recording was not found in the end.
func _tell(dir: String) -> void:
	if not _waits.has(dir):
		return
	var s = _load(dir)
	if s and Recording.path(s):
		news[dir] = ["The game could not find %s in %s. If it is the right recording, choose Line up recording and tap along." % [s.title, _waits[dir]], false]
	_waits.erase(dir)
	changed.emit()


# --- Whose recording is it? ---------------------------------------------------

## Finds the song for a recording. The name says it in most cases. Otherwise the
## game listens for each song that still needs one.
func _place(path: String, only: Variant, loud: bool) -> void:
	var file := path.get_file()
	var problem := Recording.problem(path)
	if problem:
		news[file] = ["%s was not added. %s" % [file, problem], false]
		return
	var songs := App.own_songs().filter(func(s): return only == null or s.dir in only)
	var fits := {}
	for s in songs:
		fits[s.dir] = NameMatch.fit(file.get_basename(), s.title, s.composer)
	# One sheet and one recording that came together belong together, unless the
	# name says something else.
	if _pair and _pair[1] == path and fits.has(_pair[0]) and fits.values().max() < NameMatch.SURE:
		fits[_pair[0]] = NameMatch.SURE
	songs.sort_custom(func(a, b): return _rank(a, fits) > _rank(b, fits))
	var open := songs.filter(func(s): return not _is_set(s))
	var best: float = fits[songs[0].dir] if songs else 0.0
	if loud and best >= NameMatch.SURE and (open.is_empty() or fits[open[0].dir] < best):
		var s: Dictionary = songs[0]
		if App.are_same(Recording.path(s), path):
			news[s.dir] = ["%s has this recording already." % s.title, true]
		else:
			news[file] = ["%s has a recording already, so %s was not used. To use it instead, select the song and choose Change recording." % [s.title, file], true]
		_keep(path, true)
		return
	var named := open.filter(func(s): return fits[s.dir] >= NameMatch.SURE)
	if named.size() == 1:
		give(named[0], path)
		return
	var sound := Recording.load_file(path)
	for s in open:
		_doing = "Listening to %s, to find its song." % file
		changed.emit()
		var r := await _hear(s.merged({"taps": [], "found": false}, true), sound)
		if _is_sure(r):
			give(s, path)
			_due = _due.filter(func(d): return d.dir != s.dir)
			if _waits.has(s.dir):
				_note(s, r)
			return
	if open and fits[open[0].dir] > 0.0:
		give(open[0], path)
	else:
		if loud:
			news[file] = ["No song fits %s yet. Add its sheet, or select its song and choose Add a recording." % file, false]
		_keep(path, false)


## The best name first, then the newest song, then the selected one.
func _rank(s: Dictionary, fits: Dictionary) -> float:
	return fits[s.dir] * 1000.0 + (_new.find(s.dir) + 1) * 0.1 + (0.05 if s.dir == App.song.get("dir", "") else 0.0)


## Whether a song has a recording that plays along, or that waits to be heard.
func _is_set(s: Dictionary) -> bool:
	return Recording.path(s) != "" and (s.get("taps", []).size() >= 2 or Recording.is_unheard(s))


## Puts a recording to a song. Lining up comes next, beside the menu.
func give(s: Dictionary, path: String) -> void:
	var problem := Recording.attach(s, path)
	if problem:
		news[path.get_file()] = ["%s was not added. %s" % [path.get_file(), problem], false]
		changed.emit()
		return
	news.erase(path.get_file())
	_waits[s.dir] = path.get_file()
	_keep(path, true)
	_due = _due.filter(func(d): return d.dir != s.dir)
	_due.append(s)
	renewed.emit(s)
	changed.emit()
	if not _tending:
		renew(_due)
