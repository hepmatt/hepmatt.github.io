extends Node
## Plays the selected song in the menus, so that it is never silent there. The
## performer on the stage plays along, see Stage. A song that has its own
## recording lined up is heard as that.

signal changed

const SETTLE := 0.5  # seconds on a song before it begins, so that going through the list stays quiet
const AGAIN := 3.0  # seconds between the end and the next time
const YOURS := 5.0  # how long it holds its breath after somebody plays the piano

var notes: Array = []  # what is heard, for the performer
var now := 0.0

var _song := ""
var _length := 0.0
var _on := false
var _at := 0
var _begun := false  # the recording has been started since the song began
var _sounding: Array = []
var _quiet := 0.0
var _away := false  # another program is in front
var _told := false  # it is certain which program is in front
var _recording := AudioStreamPlayer.new()
var _sync: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_recording)
	App.key_down.connect(func(_m, _v): rest(YOURS))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true
		_told = true
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _told:
		_away = false


## Keys and clicks only reach the window in front.
func _input(event: InputEvent) -> void:
	if not _told and event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton):
		_away = false
		_told = true


## Windows also says so to a game that opens behind another window. Until it is
## certain, it has to be on the screen in use and not covered.
func _in_front() -> bool:
	if not DisplayServer.window_is_focused():
		return false
	return OS.get_name() != "Windows" or (DisplayServer.get_keyboard_focus_screen() == DisplayServer.window_get_current_screen() and _seen() > 0.9)


## How much of the window can be seen, from 0 to 1.
func _seen() -> float:
	var from := DisplayServer.window_get_position()
	var size := DisplayServer.window_get_size()
	var screen := DisplayServer.window_get_current_screen()
	var area := Rect2i(DisplayServer.screen_get_position(screen), DisplayServer.screen_get_size(screen))
	var all := 0
	var ours := 0
	for i in 25:
		var at := from + Vector2i(size.x * (2 * (i % 5) + 1) / 10, size.y * (2 * (i / 5) + 1) / 10)
		if area.has_point(at):
			all += 1
			ours += int(DisplayServer.get_window_at_screen_position(at) == DisplayServer.MAIN_WINDOW_ID)
	return ours / maxf(all, 1.0)


## Goes on with the same song, or begins with another one.
func play(song: Dictionary) -> void:
	if song.is_empty():
		song = App.list_songs().back()
	var id := str([song.title, song.dir, song.get("swap"), song.get("beats"), song.get("bpm"), song.get("taps"), App.settings.recording])
	if id != _song:
		_song = id
		var chart := App.arrange(song, "Hard", 2)
		if chart.notes.is_empty():  # only chords are known
			chart = App.arrange(song, "Easy", 2)
		notes = chart.notes
		_length = chart.length
		_sync = Recording.sync(song, chart)
		_recording.stream = Recording.stream(song) if App.settings.recording and _sync.size() >= 2 else null
		_rewind(SETTLE)
		changed.emit()
	_on = true


## Lets something else be heard first.
func rest(seconds: float) -> void:
	_quiet = maxf(_quiet, seconds)


func stop() -> void:
	_on = false
	_quiet = 0.0
	_song = ""
	_hush()


func _hush() -> void:
	Synth.silence("menu")
	_sounding.clear()
	_recording.stop()


func _rewind(wait: float) -> void:
	_hush()
	_at = 0
	_begun = false
	now = -wait


func _process(delta: float) -> void:
	if not _on:
		return
	_quiet = maxf(0.0, _quiet - delta)
	var volume: float = App.settings.menu_volume
	if not _told:
		_away = not _in_front()
	_recording.stream_paused = _away or _quiet > 0.0
	if _away or _quiet > 0.0:
		if _sounding:
			Synth.silence("menu")
			_sounding.clear()
		return
	now += delta
	if _recording.stream:
		_follow(volume)
	# Keys go up first: the next note may be on the same one.
	_sounding = _sounding.filter(func(n):
		if n.t + n.hold <= now:
			Synth.note_off(n.m, "menu")
			return false
		return true)
	while _at < notes.size() and notes[_at].t - Synth.AHEAD <= now:
		var n: Dictionary = notes[_at]
		_at += 1
		if _recording.stream == null and now - n.t < 0.3 and volume > 0.0:
			Synth.note_on(n.m, n.force, "menu", volume, 0.0, n.t - now)
			_sounding = _sounding.filter(func(other): return other.m != n.m)
			_sounding.append(n)
	if now > _length + AGAIN and not _recording.playing:
		_rewind(0.0)


## The recording is the clock, from its first second to its last.
func _follow(volume: float) -> void:
	_recording.volume_db = linear_to_db(maxf(volume, 0.001))
	if not _begun and now >= 0.0:
		_begun = true
		_recording.play()
	if _recording.playing:
		now = Recording.to_score(_sync, _recording.get_playback_position())
	elif _begun:
		now = maxf(now, _length)  # it may end before the sheet does
