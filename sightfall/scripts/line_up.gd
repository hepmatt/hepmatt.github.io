extends Control
## Lines a recording up with the sheet. The game listens to it and finds the
## bars by itself, or the player taps along. Then the piano and the recording
## sound together, and the player can move the piano or tap again from any
## place until they agree.

enum {REST, FIND, COUNT, TAP, CHECK}

const STALE := 0.12
const COUNT_IN := 3.0
const ENOUGH := 8  # taps before it is worth listening
const BACK := 4  # taps taken back at once
const NUDGE := 0.04
const RUN_UP := 1.5  # seconds of the recording heard before the first note
const NEAR := 4.0  # bars that move along when a found one is corrected
const RIGHT := 0.06  # seconds a tap may be off and still agree with what was found
const HOW := {
	FIND: "The game listens to the recording and looks for the notes of the sheet in it. That takes a few seconds, or up to a minute on a slow computer.",
	REST: "After a count of 3 the recording starts. Tap Space or any piano key along with it: once a bar, or on every beat, as you feel it. The first tap is the first note of %s.",
	COUNT: "Get ready. The first tap is the first note of %s.",
	TAP: "Keep tapping, once a bar or on every beat. When you have tapped a good while, listen how it fits.",
	CHECK: "Do the piano and the recording agree? If not, move the piano. If they drift apart later on, go there and tap along again for a few bars.",
}

var _player := AudioStreamPlayer.new()
var _chart := {}
var _notes: Array = []  # what the piano plays while listening
var _taps: Array = []  # as in the song, see Recording
var _seconds: Array = []  # when the taps of this go came
var _in_bar := 1  # taps in a bar
var _chosen := false  # by the player and not by the game
var _places: Array = []
var _sync: Array = []
var _state := REST
var _found := false  # by the game, so the taps are exact
var _hands: Array = []  # what the player tapped before the game looked
var _finder: Matcher
var _news := ""  # what the finder has to say
var _wait := 0.0
var _now := 0.0  # in the written music
var _at := 0
var _sounding: Array = []
var _pulse := 0.0

var _strip := ScoreStrip.new()
var _how := App.label("", 18, App.DIM)
var _count := App.label("", 84, App.IVORY, App.display)
var _hint := App.label("", 18, App.IVORY)
var _ways := HBoxContainer.new()
var _place := HSlider.new()
var _clock := App.label("", 17, App.DIM)
var _moves := HBoxContainer.new()
var _bar := ProgressBar.new()
var _start: Button
var _find: Button
var _back: Button
var _listen: Button
var _save: Button


func _ready() -> void:
	Stage.show_menu()
	Music.stop()  # the recording is what counts here
	_chart = Recording.chart(App.song)
	_notes = _chart.notes
	_player.stream = Recording.stream(App.song)
	_player.volume_db = -7
	add_child(_player)
	_build()
	App.key_down.connect(func(_m, _v): _tap())
	_taps = App.song.get("taps", []).duplicate(true)
	_found = App.song.get("found", false)
	_read_taps()
	_hands = (App.song.get("tapped", []) if _found else _taps).duplicate(true)
	if _player.stream and not _found and _taps.size() < _chart.bars.size() / 4:
		find()
	else:
		_go(CHECK if _taps.size() >= 2 else REST)
	if _state != FIND:
		_focus()


func _exit_tree() -> void:
	_forget()


func _build() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 1000
	col.add_theme_constant_override("separation", 12)
	var panel := PanelContainer.new()
	panel.add_child(col)
	center.add_child(panel)
	col.add_child(App.label("Line up the recording", 36, App.IVORY, App.display))
	_how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_how.custom_minimum_size.y = 50
	col.add_child(_how)
	_strip.setup(Judge.new(_notes).notes, _chart.sheet, 2, 150.0)
	col.add_child(_strip)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_count)
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 14
	col.add_child(_bar)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.y = 48
	col.add_child(_hint)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_place.max_value = _player.stream.get_length() if _player.stream else 1.0
	_place.step = 0.1
	_place.size_flags_horizontal = SIZE_EXPAND_FILL
	_place.size_flags_vertical = SIZE_SHRINK_CENTER
	_place.value_changed.connect(_seek)
	line.add_child(_place)
	_clock.custom_minimum_size.x = 100
	line.add_child(_clock)
	col.add_child(line)
	for row in [_moves, _ways]:
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
	_moves.add_child(App.label("Move the piano", 17))
	for b in [["A beat sooner", -1, true], ["A little sooner", -1, false], ["A little later", 1, false], ["A beat later", 1, true]]:
		_moves.add_child(App.button(b[0], _move.bind(b[1], b[2])))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	_start = App.button("", _begin)
	_find = App.button("Let the game find it", find)
	_back = App.button("Take back %d taps" % BACK, _take_back)
	_listen = App.button("Listen how it fits", _go.bind(CHECK))
	_save = App.paint(App.button("Save", _finish), App.GOLD, App.INK)
	for b in [_find, _start, _back, _listen, _save, App.button("Cancel", App.open_screen.bind("menu"))]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(b)


func _first_bar() -> String:
	return "bar %d%s" % [_chart.bars[int(_places[0])].n, ", the first full one" if Recording.is_pickup(_chart) else ""]


# --- Going from one thing to the next ---------------------------------------

func _go(state: int) -> void:
	_state = state
	_hush()
	match state:
		REST, FIND, COUNT, TAP:
			if state != TAP:
				_player.stop()
				_now = Recording.time_of(_chart, _places[0])
		CHECK:
			_retime()
			_play_from(maxf(0.0, _sync[0][1] - RUN_UP) if _sync else 0.0)
	_show()


func _retime() -> void:
	_sync = Recording.sync({"taps": _taps, "found": _found}, _chart)


func _focus() -> void:
	(_save if _state == CHECK else _start).grab_focus()


## The game looks for the song in the recording by itself.
func find() -> void:
	_forget()
	if not _found:
		_hands = _taps.duplicate(true)
	_finder = Matcher.new()
	_finder.start(_player.stream, _chart, Recording.places(_chart, Recording.ways_to_tap(_chart)[-1]), _hands)
	_go(FIND)
	get_viewport().gui_release_focus()


func _forget() -> void:
	if _finder:
		_finder.stop()
		_finder = null


func _take_result(r: Dictionary) -> void:
	_forget()
	if not r.get("sure", false) or r.get("taps", []).size() < 2:
		_news = "The game could not find this song in the recording. If it is the right one, tap along with it."
		_go(CHECK if _taps.size() >= 2 else REST)
		_focus()
		return
	_found = true
	_taps = r.taps
	_seconds.clear()
	_set_way(Recording.ways_to_tap(_chart)[-1])
	var bar := func(t: float): return _chart.bars[_bar_at(t)].n
	_news = "Found it."
	if r.key:
		_news += " The recording is %d half step%s %s than the sheet, so the piano will clash with it." % [absi(r.key), "" if absi(r.key) == 1 else "s", "higher" if r.key > 0 else "lower"]
	var first := Recording.first_bar({"taps": _taps, "found": true}, _chart)
	if first > 0:
		_news += " The recording comes in at bar %s of the sheet, so the song will start there." % _chart.bars[first].n
	if r.end < _chart.length:
		_news += " The recording ends at bar %s." % bar.call(r.end)
	if r.doubt:
		var list: Array = r.doubt.slice(0, 3).map(func(d): return "%s to %s" % [bar.call(d[0]), bar.call(d[1])])
		_news += " It is not sure of bars %s, so listen there, and tap along if the piano is off." % " and ".join(list)
	_go(CHECK)
	_focus()


func _bar_at(t: float) -> int:
	var bar := 0
	while bar + 1 < _chart.bars.size() and _chart.bars[bar + 1].t <= t + 0.01:
		bar += 1
	return bar


func _begin() -> void:
	_forget()
	_news = ""
	_found = false
	_taps.clear()
	_seconds.clear()
	_chosen = false
	_set_way(1)
	_wait = COUNT_IN
	_go(COUNT)
	get_viewport().gui_release_focus()


## Hears it from here, in either state.
func _play_from(second: float) -> void:
	_hush()
	_player.play(clampf(second, 0.0, maxf(0.0, _player.stream.get_length() - 0.5)))
	if _state == CHECK:
		_now = Recording.to_score(_sync, second)
		_at = 0
		while _at < _notes.size() and _notes[_at].t < _now:
			_at += 1


func _seek(second: float) -> void:
	if _state == CHECK:
		_play_from(second)


func _hush() -> void:
	Synth.silence("line up")
	_sounding.clear()


func _heard() -> float:
	return _player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()


# --- Taps -------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_SPACE and _state in [COUNT, TAP, CHECK]:
		_tap()
		get_viewport().set_input_as_handled()


func _tap() -> void:
	if not _player.playing:
		return
	var at := _heard()
	if _state == TAP:
		add_tap(at)
	elif _state == CHECK:
		correct(at)


func add_tap(at: float) -> void:
	if (_seconds and at - _seconds[-1] < STALE) or _seconds.size() >= _places.size():
		return  # Two keys of one chord.
	_seconds.append(at)
	if not _chosen:
		var way := Recording.guess_way(_seconds, _chart, _player.stream.get_length())
		if way != _in_bar:
			_set_way(way)
	_retake()
	_pulse = 1.0
	_show()


## A tap while listening belongs to the nearest place where one is due.
func correct(at: float) -> void:
	var t := Recording.to_score(_sync, at)
	var best := 0
	for i in _places.size():
		if absf(Recording.time_of(_chart, _places[i]) - t) < absf(Recording.time_of(_chart, _places[best]) - t):
			best = i
	var place: float = _places[best]
	var off := Recording.time_of(_chart, place) - t
	var before := _taps.size()
	if _found:
		# What the game found is even, so the bars around move along.
		var by := at - Recording.to_audio(_sync, Recording.time_of(_chart, place))
		if absf(by) > RIGHT:
			for p in _taps:
				p[1] += by * maxf(0.0, 1.0 - absf(p[0] - place) / NEAR)
			_keep_order()
	else:
		# A tap that is out of order with the others now was a wrong one.
		_taps = _taps.filter(func(p): return absf(p[0] - place) > 0.001 and (p[0] < place) == (p[1] < at))
		_taps.append([place, at])
		_taps.sort_custom(func(a, b): return a[0] < b[0])
	_retime()
	_pulse = 1.0
	_show()
	_hint.text = "Bar %d: the piano was %s." % [_chart.bars[int(place)].n, "right there" if absf(off) < 0.03 else "%d ms %s" % [roundi(absf(off) * 1000), "late" if off > 0 else "early"]]
	if _taps.size() < before:
		_hint.text += " Older taps that did not fit are gone."


func _keep_order() -> void:
	for i in range(1, _taps.size()):
		_taps[i][1] = maxf(_taps[i][1], _taps[i - 1][1] + 0.001)


func _take_back() -> void:
	var keep := maxi(0, _seconds.size() - BACK)
	var from: float = _seconds[keep] if keep < _seconds.size() else 0.0
	_seconds.resize(keep)
	_retake()
	_player.play(maxf(0.0, from - 2.5))
	get_viewport().gui_release_focus()
	_show()


func _set_way(in_bar: int) -> void:
	_in_bar = in_bar
	_places = Recording.places(_chart, in_bar)


## The player says how often they tap in a bar.
func choose_way(in_bar: int) -> void:
	_chosen = true
	if _seconds.is_empty():
		_seconds = _taps.map(func(p): return p[1])
	_set_way(in_bar)
	_retake()
	if _state == CHECK:
		_go(CHECK)
	_show()


func _retake() -> void:
	_taps.clear()
	for i in mini(_seconds.size(), _places.size()):
		_taps.append([_places[i], _seconds[i]])


## Understands what was saved before. Older versions took every tap for a bar.
func _read_taps() -> void:
	_set_way(1)
	if _found:
		_set_way(Recording.ways_to_tap(_chart)[-1])
	if _taps.size() < 2 or _found:
		return
	var step: float = _taps[1][0] - _taps[0][0]
	if step < 0.99:
		_set_way(roundi(1.0 / step))
		return
	var seconds := _taps.map(func(p): return p[1])
	var in_a_row := range(_taps.size()).all(func(i): return _taps[i][0] == i)
	var way := Recording.guess_way(seconds, _chart, _player.stream.get_length() if _player.stream else 0.0)
	if in_a_row and way > 1:
		_seconds = seconds
		_set_way(way)
		_retake()


## Moves the piano against the recording: a little, or by a beat.
func _move(way: int, beat: bool) -> void:
	if _sync.size() < 2:
		return
	var by := NUDGE * way
	if beat:
		var bar: Array = _chart.sheet.bars[int(_taps[0][0])]
		var from: float = _chart.bars[int(_taps[0][0])].t
		var long := Arranger.seconds(_chart.sheet.tempo, bar[0] + bar[3]) - from
		by = (Recording.to_audio(_sync, from + long) - Recording.to_audio(_sync, from)) * way
	for p in _taps:
		p[1] += by
	for i in _seconds.size():
		_seconds[i] += by
	_retime()
	_show()


# --- Showing ----------------------------------------------------------------

func _show() -> void:
	_how.text = HOW[_state] % _first_bar() if HOW[_state].contains("%s") else HOW[_state]
	var tapping := _state == TAP
	var checking := _state == CHECK
	var finding := _state == FIND
	_strip.visible = not finding
	_bar.visible = finding
	_place.get_parent().visible = not finding
	_find.visible = _state == REST or (checking and not _found)
	_start.text = "Tap along" if _state in [REST, FIND] else "Tap it myself" if _found else "Tap all of it again" if checking else "Start over"
	_back.visible = tapping
	_back.disabled = _seconds.is_empty()
	_listen.visible = tapping
	_listen.disabled = _taps.size() < 3
	App.paint(_listen, App.GOLD if _seconds.size() >= ENOUGH else App.FELT, App.INK if _seconds.size() >= ENOUGH else App.IVORY)
	_save.visible = checking
	_save.disabled = _taps.size() < 2
	_place.editable = checking
	_moves.visible = checking
	_ways.visible = (tapping or checking) and not _found
	for c in _ways.get_children():
		_ways.remove_child(c)
		c.queue_free()
	_ways.add_child(App.label("Taps in a bar", 17))
	for k in Recording.ways_to_tap(_chart):
		var b := App.button(str(k), choose_way.bind(k))
		b.toggle_mode = true
		b.set_pressed_no_signal(k == _in_bar)
		b.focus_mode = FOCUS_NONE
		_ways.add_child(b)
	if tapping:
		_hint.text = "%d taps, %s" % [_seconds.size(), "one in every bar" if _in_bar == 1 else "%d in every bar" % _in_bar] if _seconds else ""
	elif checking:
		_hint.text = (_news + " " if _news else "") + _verdict()
	else:
		_hint.text = _news if _state == REST else ""


## Whether the end of the notes and of the recording lie together.
func _verdict() -> String:
	if _sync.size() < 2:
		return "Tap a little more first."
	var end := Recording.to_audio(_sync, _chart.length)
	var all := _player.stream.get_length()
	var text := "The notes end at %s and the recording at %s." % [_minutes(end), _minutes(all)]
	if not _found and (end < all * 0.8 or end > all * 1.1):
		text += " That is far apart, so check how many taps there are in a bar."
	return text


static func _minutes(s: float) -> String:
	return "%d:%02d" % [int(maxf(s, 0)) / 60, int(maxf(s, 0)) % 60]


func _process(delta: float) -> void:
	_pulse = maxf(0, _pulse - delta * 4)
	_count.add_theme_color_override("font_color", App.IVORY.lerp(App.GOLD, _pulse))
	match _state:
		FIND:
			_bar.value = maxf(_bar.value, _finder.progress) if _finder.progress > 0.0 else 0.0
			if _finder.result:
				_take_result(_finder.result)
		COUNT:
			_wait -= delta
			if _wait <= 0:
				_player.play()
				_go(TAP)
		TAP:
			var next := mini(_seconds.size(), _places.size() - 1)
			_now = lerpf(_now, Recording.time_of(_chart, _places[next]), 1.0 - exp(-delta * 14))
		CHECK:
			_play_along()
	_strip.now = _now
	if _state == FIND:
		_count.text = "Listening"
	elif _state == COUNT:
		_count.text = str(ceili(_wait))
	elif _state == TAP and _seconds.size() < _places.size():
		var place: float = _places[_seconds.size()]
		_count.text = "Bar %d" % _chart.bars[int(place)].n
	else:
		_count.text = "Bar %d" % _chart.bars[_bar_at(_now)].n
	if _player.playing:
		_place.set_value_no_signal(_player.get_playback_position())
	_clock.text = "%s of %s" % [_minutes(_player.get_playback_position()), _minutes(_place.max_value)]


func _play_along() -> void:
	if not _player.playing or _sync.size() < 2:
		_hush()
		return
	_now = Recording.to_score(_sync, _heard())
	_sounding = _sounding.filter(func(n):
		if n.t + n.hold <= _now:
			Synth.note_off(n.m, "line up")
			return false
		return true)
	while _at < _notes.size() and _notes[_at].t - Synth.AHEAD <= _now:
		var n: Dictionary = _notes[_at]
		_at += 1
		if _now - n.t < 0.2:
			Synth.note_on(n.m, n.force + 0.1, "line up", 0.9, 0.0, n.t - _now)
			_sounding = _sounding.filter(func(other): return other.m != n.m)
			_sounding.append(n)


func _finish() -> void:
	App.song["taps"] = _taps
	App.song["found"] = _found
	App.song["ear"] = Matcher.EAR
	App.song.erase("tapped")
	if _found and _hands:
		App.song["tapped"] = _hands
	App.save_song(App.song)
	App.settings.recording = true
	App.save_settings()
	App.open_screen("menu")


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")
