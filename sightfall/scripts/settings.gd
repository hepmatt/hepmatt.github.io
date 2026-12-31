extends Control

var _found := App.label("", 17)
var _last := App.label("Press a key on your piano to test it.", 17, App.DIM)


func _ready() -> void:
	Stage.show_menu()
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 900
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(App.label("Settings", 38, App.IVORY, App.display))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	_found.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(_found)
	words.add_child(_last)
	top.add_child(words)
	var scan := App.button("Look for my piano again", App.scan_midi)
	scan.size_flags_vertical = SIZE_SHRINK_CENTER
	top.add_child(scan)
	col.add_child(top)

	var picks := _grid(col)
	var view := App.label("View. V switches at any time", 17)
	view.size_flags_horizontal = SIZE_EXPAND_FILL
	picks.add_child(view)
	picks.add_child(ViewTabs.new())
	_pick(picks, "Detail of the concert view", App.levels(), App.levels().find(App.graphics()), func(i): App.set_graphics(App.levels()[i]))
	_pick(picks, "Mute my own playing, so only the song is heard", App.MUTES, App.MUTES.find(App.settings.mute), func(i): App.settings.mute = App.MUTES[i])
	var sizes := App.KEYBOARDS.keys()
	_pick(picks, "Number of keys on my piano", sizes, sizes.find(App.settings.keyboard), func(i): App.settings.keyboard = sizes[i])

	var switches := _grid(col)
	_switch(switches, "Hide the letters, to test yourself", "hide_letters")
	_switch(switches, "Show the sheet music on top", "sheet")
	_switch(switches, "Name the chords", "chords")
	_switch(switches, "Show fingers on the keys: 1 is the thumb", "fingers")
	_switch(switches, "Fire follows my playing", "background")
	_switch(switches, "Show all my keys in Virtuoso", "all_keys")
	_switch(col, "Play my notes through this computer. Turn off if the piano makes its own sound.", "own_sound")
	var grid := _grid(col)
	_slider(grid, "My volume", "own_volume", 0, 1, 0.05)
	_slider(grid, "Volume of the song", "rest_volume", 0, 1, 0.05)
	_slider(grid, "Volume of the audience", "crowd_volume", 0, 1, 0.05)
	_slider(grid, "Volume of the music in the menus", "menu_volume", 0, 1, 0.05)
	_slider(grid, "Space between notes", "spacing", 0.6, 2.0, 0.1)
	_slider(grid, "Timing correction, higher if you read as late", "offset_ms", -200, 200, 5)
	var back := App.button("Back to songs", App.open_screen.bind("menu"))
	back.size_flags_horizontal = SIZE_SHRINK_BEGIN
	col.add_child(back)
	back.grab_focus()
	App.key_down.connect(func(m, v): _last.text = "Heard %s%d, strength %d%%" % [Theory.note_name(m), m / 12 - 1, roundi(v * 100)])


func _grid(col: Control) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	return grid


func _pick(grid: GridContainer, text: String, names: Array, chosen: int, done: Callable) -> void:
	var l := App.label(text, 17)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in names.size():
		var b := App.button(str(names[i]), func():
			done.call(i)
			App.save_settings())
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.x = 84
		b.set_pressed_no_signal(i == chosen)
		row.add_child(b)
	grid.add_child(row)


func _process(_delta: float) -> void:
	_found.text = "Piano connected: " + ", ".join(App.midi_names) if App.midi_names else "No piano found. Close any other music program that may be using it." if not App.in_browser else "No piano yet. Your browser asks for permission. Chrome, Edge and Firefox can do this, Safari can't."


func _slider(parent: Node, title: String, key: String, lo: float, hi: float, step: float) -> void:
	var l := App.label("", 17)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size.y = 24
	var show := func(v): l.text = "%s: %s" % [title, "%d ms" % v if key == "offset_ms" else "%d%%" % roundi(v * 100)]
	s.value = App.settings[key]
	show.call(s.value)
	s.value_changed.connect(func(v):
		App.settings[key] = v
		show.call(v)
		App.save_settings())
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_child(l)
	box.add_child(s)
	parent.add_child(box)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")



func _switch(col: Control, text: String, key: String) -> void:
	var b := CheckButton.new()
	b.text = text
	b.button_pressed = App.settings[key]
	b.toggled.connect(func(on):
		App.settings[key] = on
		App.save_settings())
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_child(b)
