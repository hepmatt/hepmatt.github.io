extends Control
## Choosing a scale to train, and a pattern within it once it is learned.

var _roots := GridContainer.new()
var _types := HBoxContainer.new()
var _hands := HBoxContainer.new()
var _patterns := HBoxContainer.new()
var _state := App.label("", 17)
var _tempo_name := App.label("", 17)
var _play: Button
var _s: Dictionary = App.settings.scale


func _ready() -> void:
	Stage.show_menu()
	App.demo = false
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 860
	col.add_theme_constant_override("separation", 13)
	var panel := PanelContainer.new()
	panel.add_child(col)
	center.add_child(panel)
	col.add_child(App.label("Train a scale", 42, App.IVORY, App.display))
	_roots.columns = 12
	_roots.add_theme_constant_override("h_separation", 6)
	col.add_child(_roots)
	for row in [_types, _hands, _patterns]:
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
	_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_state.custom_minimum_size.y = 72
	col.add_child(_state)
	col.add_child(_tempo_name)
	var tempo := HSlider.new()
	tempo.min_value = 0.3
	tempo.max_value = 2.0
	tempo.step = 0.05
	tempo.value = _s.speed
	tempo.custom_minimum_size.y = 24
	tempo.value_changed.connect(func(v):
		_s.speed = v
		_show())
	col.add_child(tempo)
	var wait := CheckButton.new()
	wait.text = "Wait for me while I find the notes. These runs don't count yet."
	wait.button_pressed = App.settings.wait
	wait.toggled.connect(func(on): App.settings.wait = on)
	col.add_child(wait)
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 10)
	_play = App.paint(App.button("Play", _start.bind(false)), App.GOLD, App.INK)
	_play.add_theme_font_size_override("font_size", 26)
	_play.size_flags_horizontal = SIZE_EXPAND_FILL
	go.add_child(_play)
	go.add_child(App.button("Watch it first", _start.bind(true)))
	go.add_child(App.button("Back to songs", App.open_screen.bind("menu")))
	col.add_child(go)
	_show()
	_play.grab_focus()


func _learned(root: int, pattern: int) -> float:
	return App.settings.learned.get(Scales.key(root, _s.type, pattern, App.settings.hand), {}).get("learned", 0.0)


func _show() -> void:
	var root := int(_s.root)
	var hand: int = App.settings.hand
	var usable := Scales.patterns(_s.type)
	var open := _learned(root, 0) > 0
	if int(_s.pattern) not in usable or not open:
		_s.pattern = 0
	var pattern := int(_s.pattern)
	_row(_roots, range(12).map(func(r): return Scales.root_name(r, _s.type)), root, func(_i): return true, func(i): _s.root = i, func(i): return _learned(i, 0) > 0)
	_row(_types, Scales.TYPES.keys(), Scales.TYPES.keys().find(_s.type), func(_i): return true, func(i): _s.type = Scales.TYPES.keys()[i])
	_row(_hands, App.HANDS, hand, func(_i): return true, func(i): App.settings.hand = i)
	_row(_patterns, usable.map(func(p): return Scales.PATTERNS[p]), pattern, func(i): return i == 0 or open, func(i): _s.pattern = i, func(i): return _learned(root, i) > 0)
	_tempo_name.text = "Speed: %d%%" % roundi(_s.speed * 100)
	var lines := [Scales.ABOUT[pattern] + "."]
	var old: Dictionary = App.settings.learned.get(Scales.key(root, _s.type, pattern, hand), {})
	var best: float = old.get("learned", 0.0)
	if best > 0:
		lines.append("Learned at %d%% speed. " % roundi(best * 100) + ("Try a pattern, or a higher speed." if pattern == 0 else "Try a higher speed."))
	else:
		lines.append("Play it %d times in a row with no mistakes to learn it.%s" % [Scales.TO_LEARN, "" if pattern else " That opens the patterns."])
	if Scales.fingers(root, _s.type, 0) and pattern == 0:
		lines.append("The small number on a note is the finger: 1 is the thumb, 5 the little finger. The piano can't tell which one you use.")
	_state.text = "\n".join(lines)


func _row(row: Container, names: Array, chosen: int, usable: Callable, pick: Callable, done := func(_i): return false) -> void:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	for i in names.size():
		var b := App.button(names[i], func():
			pick.call(i)
			App.save_settings()
			_show.call_deferred())
		b.toggle_mode = true
		b.set_pressed_no_signal(i == chosen)
		b.disabled = not usable.call(i)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		if done.call(i) and i != chosen:
			App.paint(b, App.FELT.lightened(0.12), App.IVORY)
		row.add_child(b)


func _start(demo: bool) -> void:
	App.save_settings()
	App.demo = demo
	App.training = {"root": int(_s.root), "type": _s.type, "pattern": int(_s.pattern), "speed": _s.speed}
	App.song = {"title": Scales.title(App.training.root, _s.type), "composer": "", "dir": ""}
	App.open_screen("game")


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")
