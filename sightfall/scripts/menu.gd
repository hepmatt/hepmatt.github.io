extends Control
## The song library, and the choices for how to play the selected song.

const NEWS_TALL := 150.0  # the most room for what became of files
const HOW := "Drop a sheet and its MP3 on this window, or save them in the Songs folder. The game puts the two together."
const DEMO := "This is the demo. In the full game you add your own sheet music, dress your performer and play five places."
const HOME := "https://hepmatt.github.io/sightfall/"
const QUIET := Color(1, 1, 1, 0.06)
const MODE_WHAT := {
	"Arcade": "Any song in one octave, a color for every note",
	"Virtuoso": "Learn the real piece, on the keys it is written for",
}
const ARCADE_WHAT := {
	"Easy": "The tune, one note at a time",
	"Medium": "Almost every note, one key at a time",
	"Hard": "Almost every note, with two keys at once on the beat",
	"Expert": "Every note of the song",
}
const VIEW_WHAT := {
	"Concert": "The full stage. V switches at any time.",
	"Practice": "Only the notes, the keys and the sheet music. V switches at any time.",
}
## For the right hand, the left hand and both.
const WHAT := {
	"Easy": ["Plain chords", "The root notes", "Plain chords and the root notes under them"],
	"Medium": ["An easy melody", "The root notes", "An easy melody and the root notes under it"],
	"Hard": ["Everything written for the right hand", "Everything written for the left hand", "The whole song"],
}

var _songs: Array = []
var _buttons: Array = []
var _list := VBoxContainer.new()
var _title := App.label("", 38, App.IVORY, App.display)
var _info := App.label("", 17, App.DIM)
var _what := App.label("", 17, App.DIM)
var _note := App.label("", 16, App.WRONG)
var _added := RichTextLabel.new()  # how it goes with the files being added
var _shown := []
var _midi := App.label("", 16, App.DIM)
var _view_what := App.label("", 16, App.DIM)
var _modes := HBoxContainer.new()
var _mode_what := App.label("", 17, App.DIM)
var _hands := HBoxContainer.new()
var _diffs := HBoxContainer.new()
var _tempo := HSlider.new()
var _tempo_name := App.label("", 17)
var _best := App.label("", 17, App.GOLD)
var _wait := CheckButton.new()
var _live := Career.is_live(App.scores)  # no speed to choose and no waiting
var _use_recording := CheckButton.new()
var _tools := HFlowContainer.new()
var _timing := HBoxContainer.new()
var _play: Button
var _connect: Button  # only in a browser
var _watch: Button
var _bars: Button
var _read: Button
var _files := FileDialog.new()
var _audio := FileDialog.new()
var _counts := {}


func _ready() -> void:
	App.demo = false
	App.training = {}
	App.section = {}
	var cols := HBoxContainer.new()
	cols.set_anchors_preset(PRESET_FULL_RECT)
	cols.add_theme_constant_override("separation", 0)
	add_child(cols)
	cols.add_child(_build_library())
	cols.add_child(_build_song())
	_add_views()
	_dialog(_files, "Add songs: sheets, recordings, or both", ["*.pdf,*.musicxml,*.mxl,*.xml,*.mid,*.midi,*.txt,*.mp3,*.ogg,*.wav,*.m4a;Sheets and recordings"], App.intake.add)
	_dialog(_audio, "Choose your recording", ["*.mp3,*.ogg,*.wav,*.m4a;Audio files"], func(p): _attach(p[0]))
	_files.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	App.intake.changed.connect(_show_news)
	App.intake.added.connect(_show_added)
	App.intake.renewed.connect(_renewed)
	if App.intake.latest:
		App.song = App.intake.latest
	App.intake.latest = {}
	if App.in_browser and App.song.is_empty():
		App.song = App.list_songs().filter(func(s): return s.title == "Ode to Joy")[0]
	_refresh()
	Stage.show_menu()
	_show_news()
	App.intake.watch(self)


func _exit_tree() -> void:
	if not App.intake.is_busy():
		App.intake.news.clear()


## In the corner over the stage, where the change shows at once.
func _add_views() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", App.glass(14))
	panel.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 14)
	panel.grow_horizontal = GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 300
	box.add_theme_constant_override("separation", 8)
	box.add_child(ViewTabs.new())
	_view_what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_view_what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_view_what)
	var look := App.button("Performer and shop: %s" % Purse.dollars(Purse.money(App.scores)), App.open_screen.bind("performer"))
	var place := App.button("Playing at: %s" % Career.venue(App.scores).name, App.open_screen.bind("venues"))
	var who := App.button("Playing as: %s" % App.player.name, App.open_screen.bind("players"))
	for b in [who, place, look] if not App.in_browser else [App.button("About the full game", func(): OS.shell_open(HOME))]:
		b.size_flags_horizontal = SIZE_SHRINK_END
		box.add_child(b)
	panel.add_child(box)
	add_child(panel)
	App.view_changed.connect(_explain_view)
	_explain_view()


func _explain_view() -> void:
	_view_what.text = VIEW_WHAT[App.settings.view]


func _build_library() -> Control:
	var panel := PanelContainer.new()
	var back := App.glass()
	back.set_corner_radius_all(0)
	panel.add_theme_stylebox_override("panel", back)
	panel.custom_minimum_size.x = 388
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	col.add_child(App.label("Sightfall", 46, App.IVORY, App.display))
	col.add_child(RankBar.new(Scores.total(App.scores)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	col.add_child(scroll)
	_added.scroll_following = true
	_added.add_theme_font_size_override("normal_font_size", 16)
	col.add_child(_added)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	if App.in_browser:
		_connect = App.button("Connect a MIDI piano", App.scan_midi)
		row.add_child(App.paint(_connect, App.GOLD, App.INK))
	else:
		row.add_child(App.paint(App.button("Add songs", _choose.bind(_files)), App.GOLD, App.INK))
	var folder := App.button("Songs folder", func(): OS.shell_open(ProjectSettings.globalize_path(App.songs_dir)))
	folder.visible = not App.in_browser
	for b in [App.button("Train scales", App.open_screen.bind("training")), App.button("Scores", App.open_screen.bind("scores")), folder, App.button("Settings", App.open_screen.bind("settings"))]:
		row.add_child(b)
	col.add_child(row)
	_midi.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_midi)
	return panel


func _build_song() -> Control:
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24 if side in ["left", "right"] else 10)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 500
	panel.size_flags_vertical = SIZE_SHRINK_CENTER
	margin.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 9)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(col)
	for l in [_title, _info, _mode_what, _what, _note]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_title)
	col.add_child(_info)
	for row in [_modes, _diffs, _hands]:
		row.add_theme_constant_override("separation", 8)
	for c in [_modes, _mode_what, _diffs, _hands]:
		col.add_child(c)
	col.add_child(_what)
	_tempo.min_value = 0.3
	_tempo.max_value = 1.2
	_tempo.step = 0.05
	_tempo.value = App.settings.tempo
	_tempo.custom_minimum_size.y = 24
	_tempo.value_changed.connect(func(v):
		App.settings.tempo = v
		_show_tempo())
	_show_tempo()
	var line := HBoxContainer.new()
	_tempo_name.size_flags_horizontal = SIZE_EXPAND_FILL
	line.add_child(_tempo_name)
	_best.mouse_filter = MOUSE_FILTER_STOP  # for its tooltip
	line.add_child(_best)
	col.add_child(line)
	col.add_child(_tempo)
	_wait.text = "Wait for me: stop at each note until I play it"
	_wait.button_pressed = App.settings.wait
	_wait.toggled.connect(func(on):
		App.settings.wait = on
		_show_song.call_deferred())
	col.add_child(_wait)
	if _live:
		_tempo.visible = false
		_wait.visible = false
		col.add_child(_build_live())
	_use_recording.button_pressed = App.settings.recording
	_use_recording.toggled.connect(func(on):
		App.settings.recording = on
		_show_song.call_deferred())
	_use_recording.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_use_recording)
	_timing.add_theme_constant_override("separation", 10)
	col.add_child(_timing)
	_tools.add_theme_constant_override("h_separation", 6)
	_tools.add_theme_constant_override("v_separation", 8)
	col.add_child(_tools)
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 10)
	_play = App.paint(App.button("Play", _start.bind(false)), App.GOLD, App.INK)
	_play.add_theme_font_size_override("font_size", 26)
	_play.size_flags_horizontal = SIZE_EXPAND_FILL
	go.add_child(_play)
	_watch = App.button("Watch it first", _start.bind(true))
	go.add_child(_watch)
	_bars = App.button("Practice bars", func():
		App.save_settings()
		App.open_screen("bars"))
	go.add_child(_bars)
	col.add_child(go)
	_read = App.button("Play from the sheet music", func():
		App.save_settings()
		App.open_screen("read"))
	if not App.in_browser:  # there it can show up in the corner, before the mouse has moved
		_read.tooltip_text = "The page fills the screen, and every note tells you at once whether it was right"
	col.add_child(_read)
	col.add_child(_note)
	return margin


## Stands where the speed and the waiting are chosen at home.
func _build_live() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var why := App.label("You play live %s, at full speed and without waiting." % Career.venue(App.scores).where, 17, App.DIM)
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(why)
	var home := App.button("Practice at home", func():
		Career.choose(App.scores, 0)
		App.save_scores()
		Stage.move_to(0)
		App.open_screen("menu"))
	home.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(home)
	return row


func _dialog(d: FileDialog, title: String, filters: Array, done: Callable) -> void:
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.title = title
	d.filters = PackedStringArray(filters)
	d.files_selected.connect(done)
	d.file_selected.connect(func(p): done.call(PackedStringArray([p])))
	for s in [d.files_selected, d.file_selected]:
		s.connect(func(p): App.settings.add_from = (p if p is String else p[0]).get_base_dir())
	add_child(d)


## Begins where the last file came from, and the first time where downloads go.
func _choose(d: FileDialog) -> void:
	var from: String = App.settings.add_from
	d.current_dir = from if DirAccess.dir_exists_absolute(from) else OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	d.popup_centered_ratio(0.7)


func _process(_delta: float) -> void:
	var found := ", ".join(App.midi_names)
	if App.intake.is_busy():
		_show_news()
	_added.custom_minimum_size.y = minf(_added.get_content_height(), NEWS_TALL)
	if _connect:
		_connect.visible = App.midi_names.is_empty() and App.can_have_piano
	if App.in_browser and App.midi_names.is_empty():
		_midi.text = "No piano? Play on the letter keys A to K, or touch the keys on the screen."
		return
	_midi.text = "Piano connected: " + found if found else "No piano found yet. Plug in its USB cable and switch it on. You can also play on the letter keys A to L."


func _refresh() -> void:
	_songs = App.list_songs()
	_show_news()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_buttons.clear()
	var at := 0
	for i in _songs.size():
		var s: Dictionary = _songs[i]
		if i == 0 or (s.dir == "") != (_songs[i - 1].dir == ""):
			_list.add_child(App.label("Starter songs, easiest first" if s.dir == "" else "My songs", 16, App.DIM))
		var b := App.paint(App.button(s.title, func(): _play.grab_focus()), QUIET, App.IVORY)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = false
		b.focus_entered.connect(_select.bind(i))
		_list.add_child(b)
		_buttons.append(b)
		if App.song and s.dir == App.song.dir and s.title == App.song.title:
			at = i
	if _songs:
		_select(at)
		_focus.call_deferred(_buttons[at])
	App.intake.renew(_songs)


func _focus(b: Variant) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()


## A song that an older version had read was read again, or has a recording now.
func _renewed(s: Dictionary) -> void:
	for i in _songs.size():
		if _songs[i].dir == s.dir:
			_songs[i] = s
			if App.song.get("dir", "") == s.dir:
				_select(i)


func _select(i: int) -> void:
	App.song = _songs[i]
	_note.text = ""
	for k in _buttons.size():
		var c: Color = App.GOLD if k == i else QUIET
		App.paint(_buttons[k], c, App.INK if k == i else App.IVORY)
	_show_song()


func _show_song() -> void:
	var s := App.song
	Music.play(s)
	_title.text = s.title
	var arcade: bool = App.settings.mode == "Arcade"
	_counts = {}
	var levels: Array = App.DIFFS[App.settings.mode]
	if App.settings.diff not in levels:
		App.settings.diff = levels[-1]
	for d in levels:
		if arcade:
			var n := _asked(App.arrange(s, d, 2, "Arcade"))
			_counts[d] = [n, n, n]
		else:
			_counts[d] = [0, 1, 2].map(func(h): return _asked(App.arrange(s, d, h)))
	var info := []
	if s.composer:
		info.append(s.composer)
	info.append("%d bars" % s.bars.size())
	if s.has("sheet"):
		info.append("chords only, so there is no melody or whole song to play")
	_info.text = ", ".join(info)
	var unsure: Array = s.get("check", [])
	if unsure:
		_note.text = "The rhythm in bar%s %s may be wrong. Check %s against the sheet." % ["s" if unsure.size() > 1 else "", ", ".join(unsure.slice(0, 12).map(func(b): return str(int(b)))) + (" and more" if unsure.size() > 12 else ""), "them" if unsure.size() > 1 else "it"]
	if App.is_old(s):
		_note.text = "The game reads this sheet once more, because it has learned to read better. One moment."
	if _counts[App.settings.diff][2] == 0:
		App.settings.diff = "Easy"
	if _counts[App.settings.diff][App.settings.hand] == 0:
		App.settings.hand = 2
	_choices(_modes, App.MODES, App.MODES.find(App.settings.mode), func(_i): return true, func(i): App.settings.mode = App.MODES[i])
	_mode_what.text = MODE_WHAT[App.settings.mode]
	_mode_what.visible = s.dir == ""  # a song of your own has more to show, and needs the room
	_note.visible = _note.text != ""
	_hands.visible = not arcade
	_choices(_hands, App.HANDS, App.settings.hand, func(i): return _counts[App.settings.diff][i] > 0, func(i): App.settings.hand = i)
	_choices(_diffs, levels, levels.find(App.settings.diff), func(i): return _counts[levels[i]][2] > 0, func(i): App.settings.diff = levels[i])
	var n: int = _counts[App.settings.diff][App.settings.hand]
	_what.text = "%s, %d notes" % [ARCADE_WHAT[App.settings.diff] if arcade else WHAT[App.settings.diff][App.settings.hand], n]
	_play.disabled = n == 0
	_watch.disabled = n == 0
	_bars.disabled = n == 0
	_read.disabled = _virtuoso_is_empty()
	_show_best()
	_show_timing()
	_show_tools()
	_show_recording()


## Whether there is nothing on the page to play from, on any level.
func _virtuoso_is_empty() -> bool:
	return App.arrange(App.song, "Easy", 2).notes.is_empty() and App.arrange(App.song, "Hard", 2).notes.is_empty()


## How many notes a run asks for.
func _asked(chart: Dictionary) -> int:
	var bar := Recording.begins(App.song, chart, App.settings.wait and not _live)
	return Section.begin_at(chart, bar).notes.size() if bar > 0 else chart.notes.size()


func _choices(row: HBoxContainer, names: Array, chosen: int, usable: Callable, pick: Callable) -> void:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	for i in names.size():
		var b := App.button(names[i], func():
			pick.call(i)
			_show_song.call_deferred())
		b.toggle_mode = true
		b.set_pressed_no_signal(i == chosen)
		b.disabled = not usable.call(i)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(b)


func _show_tempo() -> void:
	_tempo_name.text = "Full speed" if _live else "Speed: %d%%" % roundi(App.settings.tempo * 100)
	_show_best()


## The best for exactly what is chosen, or else the one at the highest speed, or
## else one on other notes than the level has now.
func _show_best() -> void:
	_best.text = ""
	if App.song.is_empty() or _counts.is_empty():
		return
	if App.settings.wait and not _live:
		_best.text = "No score while it waits"
		_best.add_theme_color_override("font_color", App.DIM)
		return
	var speed := 100 if _live else roundi(App.settings.tempo * 100)
	var id := Scores.song_key(App.song)
	var how := Scores.way(App.settings.mode, App.settings.diff, App.settings.hand)
	var notes: int = _counts[App.settings.diff][App.settings.hand]
	var b := Scores.best(App.scores, id, how, speed, notes)
	var at := "Best"
	if b.is_empty():
		b = Scores.fastest(App.scores, id, how, notes)
		if b:
			at = "Best at %d%%" % b.speed
	_best.text = "%s: %s points, %d%%" % [at, Scores.points(int(b.score)), Scores.percent(b)] if b else "No score yet"
	_best.add_theme_color_override("font_color", App.GOLD if b else App.DIM)
	_best.tooltip_text = ""
	if b.is_empty():
		b = Scores.best(App.scores, id, how, speed)
		if b.is_empty():
			b = Scores.fastest(App.scores, id, how)
		if b:
			_best.text = "Best with other notes: %s points" % Scores.points(int(b.score))
			_best.tooltip_text = "This level had %d notes then, and has %d now. Your next run counts as a new one." % [b.notes, notes]


## A chord sheet has no rhythm of its own, so the player sets it here.
func _show_timing() -> void:
	for c in _timing.get_children():
		_timing.remove_child(c)
		c.queue_free()
	_timing.visible = App.song.has("sheet")
	if not _timing.visible:
		return
	for k in [["Beats per chord", "beats", 1, 16], ["Beats per minute", "bpm", 40, 240]]:
		_timing.add_child(App.label(k[0], 17))
		var spin := SpinBox.new()
		spin.min_value = k[2]
		spin.max_value = k[3]
		spin.value = App.song[k[1]]
		spin.value_changed.connect(func(v):
			App.song[k[1]] = v
			ChordSheet.build(App.song)
			App.save_song(App.song)
			Music.play(App.song))
		_timing.add_child(spin)


func _show_tools() -> void:
	for c in _tools.get_children():
		_tools.remove_child(c)
		c.queue_free()
	if App.song.dir == "":
		return
	_tools.add_child(App.button("Change recording" if Recording.path(App.song) else "Add a recording", _choose.bind(_audio)))
	if Recording.path(App.song):
		var line_up := App.button("Line up recording", App.open_screen.bind("line_up"))
		line_up.disabled = App.is_old(App.song)  # its bars may change
		_tools.add_child(line_up)
	if not App.song.has("sheet"):
		_tools.add_child(App.button("Swap hands", func():
			App.song["swap"] = not App.song.get("swap", false)
			App.save_song(App.song)
			_show_song()))
	_tools.add_child(App.button("Remove", _ask_remove))
	for b in _tools.get_children():  # all in one line, the panel is as tall as the window already
		b.add_theme_font_size_override("font_size", 14)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var look: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
			look.content_margin_left = 7
			look.content_margin_right = 7
			b.add_theme_stylebox_override(state, look)


func _show_recording() -> void:
	var has: bool = Recording.path(App.song) != ""
	_use_recording.visible = has
	if not has:
		return
	var ready: bool = App.song.get("taps", []).size() >= 2 and not Recording.is_unheard(App.song)
	var waits: bool = App.settings.wait and not _live
	_use_recording.disabled = not ready or waits
	_use_recording.text = "Play my recording along with the notes"
	if ready:
		var chart := Recording.chart(App.song)
		var bar := Recording.first_bar(App.song, chart)
		if bar > 0:
			_use_recording.text += ". It comes in at bar %s, so the song starts there." % chart.bars[bar].n
	if Recording.is_unheard(App.song):
		_use_recording.text = "The game is finding this song in your recording. One moment."
	elif not ready:
		_use_recording.text = "Your recording needs lining up before it can play"
	elif waits:
		_use_recording.text = "The recording can't play while the game waits for you"


func _ask_remove() -> void:
	var ask := ConfirmationDialog.new()
	ask.title = "Remove song"
	var parts := App.parts_of(App.song)
	ask.dialog_text = "Move \"%s\" to the recycle bin?" % App.song.title
	if parts.size() > 1:
		ask.dialog_text += "\nThe file it was made from goes along: " + parts[1].get_file()
	ask.ok_button_text = "Remove"
	ask.confirmed.connect(func():
		for part in parts:
			OS.move_to_trash(ProjectSettings.globalize_path(part))
		App.song = {}
		_refresh())
	add_child(ask)
	ask.popup_centered()


func _start(watch: bool) -> void:
	App.demo = watch
	App.save_settings()
	App.open_screen("game")


# --- Adding files -----------------------------------------------------------

func _show_added(s: Dictionary) -> void:
	App.intake.latest = {}
	App.song = s
	_refresh()


## What became of the files, and what the game does with them now.
func _show_news() -> void:
	var lines: Array = App.intake.news.values().map(func(n): return [n[0], App.GOLD if n[1] else App.WRONG])
	var doing: String = App.intake.doing()
	if doing:
		lines.append([doing, App.IVORY])
	if lines.is_empty() and _songs and _songs[0].dir == "":
		lines.append([DEMO if App.in_browser else HOW, App.DIM])
	_added.visible = not lines.is_empty()
	if lines == _shown:
		return
	_shown = lines
	_added.clear()
	for i in lines.size():
		_added.push_color(lines[i][1])
		_added.add_text(("\n" if i else "") + lines[i][0])
		_added.pop()


func _attach(p: String) -> void:
	if not App.intake.is_busy():
		App.intake.news.clear()
	App.intake.give(App.song, p)
