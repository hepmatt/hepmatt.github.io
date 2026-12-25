extends Control
## Plays the recording while the player taps the first beat of every bar.

const STALE := 0.12

var _player := AudioStreamPlayer.new()
var _taps: Array = []
var _bar := 0
var _chart := {}
var _count := App.label("", 120, App.IVORY, App.display)
var _hint := App.label("", 19, App.DIM)
var _save: Button
var _pulse := 0.0


func _ready() -> void:
	Stage.show_menu()
	Music.stop()  # the recording is what counts here
	_chart = App.arrange(App.song, "Hard", 2)
	_player.stream = Recording.stream(App.song)
	_player.volume_db = -6
	add_child(_player)
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 720
	col.add_theme_constant_override("separation", 14)
	var panel := PanelContainer.new()
	panel.add_child(col)
	center.add_child(panel)
	col.add_child(App.label("Line up the recording", 40, App.IVORY, App.display))
	var how := App.label("Start the recording, then tap Space or any piano key on the first beat of each bar. The number shows the bar to tap next. Eight bars are enough if the tempo is steady. Tap the whole song if it drifts.", 19)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(how)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_count)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_hint)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var start := App.button("Start the recording", _begin)
	row.add_child(start)
	row.add_child(App.button("Skip 10 seconds", func(): _player.seek(minf(_player.get_playback_position() + 10, _player.stream.get_length() - 1))))
	_save = App.button("Save", _finish)
	App.paint(_save, App.GOLD, App.INK)
	row.add_child(_save)
	row.add_child(App.button("Cancel", App.open_screen.bind("menu")))
	App.key_down.connect(func(_m, _v): _tap())
	_show()
	start.grab_focus()


func _begin() -> void:
	_taps.clear()
	_bar = 0
	_player.play()
	get_viewport().gui_release_focus()
	_show()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_SPACE and _player.playing:
		_tap()
		get_viewport().set_input_as_handled()


func _tap() -> void:
	if not _player.playing or _bar >= _chart.bars.size():
		return
	var at := _player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	if _taps and at - _taps[-1][1] < STALE:
		return  # Two keys of one chord.
	_taps.append([_bar, at])
	_bar += 1
	_pulse = 1.0
	_show()


func _show() -> void:
	_count.text = str(int(_chart.bars[_bar].n)) if _bar < _chart.bars.size() else "End"
	_hint.text = "%d bars tapped" % _taps.size() if _taps else "Bar 1 is the first bar on the sheet."
	_save.disabled = _taps.size() < 2


func _process(delta: float) -> void:
	_pulse = maxf(0, _pulse - delta * 4)
	_count.add_theme_color_override("font_color", App.IVORY.lerp(App.GOLD, _pulse))


func _finish() -> void:
	App.song["taps"] = _taps
	App.save_song(App.song)
	App.settings.recording = true
	App.save_settings()
	App.open_screen("menu")


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")

