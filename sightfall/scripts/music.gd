extends Node
## Plays the selected song in the menus, so that it is never silent there. The
## performer on the stage plays along, see Stage. A song that has its own
## recording lined up is heard as that.

signal changed

const SETTLE := 0.5  # seconds on a song before it begins, so that going through the list stays quiet
const AGAIN := 3.0  # seconds between the end and the next time
const YOURS := 5.0  # how long it holds its breath after somebody plays the piano
const RIGHT := 0.6  # how hard the keys are pressed
const LEFT := 0.42

var notes: Array = []  # what is heard, for the performer
var now := 0.0

var _song := ""
var _length := 0.0
var _on := false
var _at := 0
var _sounding: Array = []
var _quiet := 0.0
var _away := false  # another program is in front
var _told := false  # the system has said at least once which program is in front
var _recording := AudioStreamPlayer.new()
var _sync: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_recording)
	App.key_down.connect(func(_m, _v): rest(YOURS))


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		_told = true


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
	now = -wait


func _process(delta: float) -> void:
	if not _on:
		return
	_quiet = maxf(0.0, _quiet - delta)
	var volume: float = App.settings.menu_volume
	if not _told:  # a window that opens behind another program is never told
		_away = not DisplayServer.window_is_focused()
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
		if n.t + n.d <= now:
			Synth.note_off(n.m, "menu")
			return false
		return true)
	while _at < notes.size() and notes[_at].t <= now:
		var n: Dictionary = notes[_at]
		_at += 1
		if _recording.stream == null and now - n.t < 0.3 and volume > 0.0:
			Synth.note_on(n.m, LEFT if n.h else RIGHT, "menu", volume)
			_sounding = _sounding.filter(func(other): return other.m != n.m)
			_sounding.append(n)
	if now > _length + AGAIN and not _recording.playing:
		_rewind(0.0)


## The recording is the clock, from its first second to its last.
func _follow(volume: float) -> void:
	_recording.volume_db = linear_to_db(maxf(volume, 0.001))
	if not _recording.playing and now >= -0.02 and _at == 0 and now < 0.5:
		_recording.play()
	if _recording.playing:
		now = Recording.to_score(_sync, _recording.get_playback_position())
