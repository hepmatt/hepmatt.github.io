extends Control

var _found := App.label("", 17)
var _last := App.label("Press a key on your piano to test it.", 17, App.SOFT)


func _ready() -> void:
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 640
	col.add_theme_constant_override("separation", 12)
	center.add_child(col)
	col.add_child(App.label("Settings", 42, App.INK, App.display))
	_found.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_found)
	col.add_child(_last)
	var scan := App.button("Look for my piano again", App.scan_midi)
	scan.size_flags_horizontal = SIZE_SHRINK_BEGIN
	col.add_child(scan)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(App.label("Number of keys on my piano", 17))
	var keys := OptionButton.new()
	for k in App.KEYBOARDS:
		keys.add_item(str(k), k)
	keys.select(keys.get_item_index(App.settings.keyboard))
	keys.item_selected.connect(func(i):
		App.settings.keyboard = keys.get_item_id(i)
		App.save_settings())
	row.add_child(keys)
	col.add_child(row)

	_switch(col, "Hide the letters, to test yourself", "hide_letters")
	_switch(col, "Show the sheet music above the falling notes", "sheet")
	_switch(col, "Background reacts to my playing", "background")
	_switch(col, "Play my notes through this computer. Turn off if the piano makes its own sound.", "own_sound")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 32)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)
	_slider(grid, "My volume", "own_volume", 0, 1, 0.05)
	_slider(grid, "Volume of the rest of the song", "rest_volume", 0, 1, 0.05)
	_slider(grid, "Space between notes", "spacing", 0.6, 2.0, 0.1)
	_slider(grid, "Timing correction, higher if you read as late", "offset_ms", -200, 200, 5)
	var back := App.button("Back to songs", App.open_screen.bind("menu"))
	back.size_flags_horizontal = SIZE_SHRINK_BEGIN
	col.add_child(back)
	back.grab_focus()
	App.key_down.connect(func(m, v): _last.text = "Heard %s%d, strength %d%%" % [Theory.note_name(m), m / 12 - 1, roundi(v * 100)])


func _process(_delta: float) -> void:
	_found.text = "Piano connected: " + ", ".join(App.midi_names) if App.midi_names else "No piano found. Close any other music program that may be using it."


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


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), App.PAPER)


func _switch(col: Control, text: String, key: String) -> void:
	var b := CheckButton.new()
	b.text = text
	b.button_pressed = App.settings[key]
	b.toggled.connect(func(on):
		App.settings[key] = on
		App.save_settings())
	col.add_child(b)
