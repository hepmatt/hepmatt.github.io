extends Control
## Choosing some bars of the selected song to practice, on its sheet music.

const WIDE := 1184.0

var _chart := {}
var _page := SheetPage.new()
var _scroll := ScrollContainer.new()
var _which := App.label("", 24, App.GOLD, App.display)
var _hands := HBoxContainer.new()
var _tempo_name := App.label("", 17)
var _way: Dictionary = App.settings.practice
var _play: Button


func _ready() -> void:
	Stage.show_menu()
	App.demo = false
	App.section = {}
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_KEEP_SIZE, 16)
	add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var head := HBoxContainer.new()
	var title := App.label("Practice bars of " + App.song.title, 32, App.IVORY, App.display)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	head.add_child(_which)
	col.add_child(head)
	col.add_child(App.label("Click the first bar and then the last one. They come around again and again, and every time you see how it went.", 17, App.DIM))
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_theme_constant_override("separation", 6)
	_page.chosen.connect(func(_a, _b): _show())
	_scroll.add_child(_page)
	col.add_child(_scroll)
	col.add_child(_build_choices())
	col.add_child(_build_ways())
	var kept: Array = App.marked.get(_song(), [0, 3])
	_write()
	_page.choose(clampi(int(kept[0]), 0, _chart.bars.size() - 1), clampi(int(kept[1]), 0, _chart.bars.size() - 1))
	_show()
	_play.grab_focus()
	for i in 2:
		await App.get_tree().process_frame  # not its own: it may have been left by then
	if is_inside_tree():
		_look_at_choice()


func _song() -> String:
	return Scores.song_key(App.song)


func _build_choices() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for b in [["Earlier", _move.bind(-1, -1)], ["Later", _move.bind(1, 1)], ["One bar less", _move.bind(0, -1)], ["One bar more", _move.bind(0, 1)]]:
		row.add_child(App.button(b[0], b[1]))
	var space := Control.new()
	space.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(space)
	_hands.add_theme_constant_override("separation", 8)
	_hands.visible = App.settings.mode != "Arcade"
	row.add_child(_hands)
	return row


func _build_ways() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_tempo_name.custom_minimum_size.x = 106
	row.add_child(_tempo_name)
	var tempo := HSlider.new()
	tempo.min_value = 0.3
	tempo.max_value = 1.2
	tempo.step = 0.05
	tempo.value = _way.speed
	tempo.custom_minimum_size = Vector2(190, 24)
	tempo.size_flags_vertical = SIZE_SHRINK_CENTER
	tempo.value_changed.connect(func(v):
		_way.speed = v
		_show())
	row.add_child(tempo)
	var wait := CheckButton.new()
	wait.text = "Wait for me"
	wait.button_pressed = _way.wait
	wait.toggled.connect(func(on): _way.wait = on)
	row.add_child(wait)
	_play = App.paint(App.button("Practice", _start.bind(false)), App.GOLD, App.INK)
	_play.add_theme_font_size_override("font_size", 24)
	_play.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_play)
	row.add_child(App.button("Watch it first", _start.bind(true)))
	row.add_child(App.button("Back to songs", App.open_screen.bind("menu")))
	return row


## Writes the page for the level and the hands that are chosen.
func _write() -> void:
	var arcade: bool = App.settings.mode == "Arcade"
	var hand: int = App.settings.hand
	_chart = App.arrange(App.song, App.settings.diff, hand, App.settings.mode)
	if _chart.notes.is_empty() and hand != 2:
		App.settings.hand = 2
		hand = 2
		_chart = App.arrange(App.song, App.settings.diff, hand, App.settings.mode)
	_page.setup(Judge.new(_chart.notes).notes, _chart.sheet, 0 if arcade else hand, arcade, WIDE, 150.0 if hand == 2 and not arcade else 104.0)
	for c in _hands.get_children():
		_hands.remove_child(c)
		c.queue_free()
	for i in App.HANDS.size():
		var b := App.button(App.HANDS[i], func():
			App.settings.hand = i
			_write.call_deferred()
			_show.call_deferred())
		b.toggle_mode = true
		b.set_pressed_no_signal(i == hand)
		_hands.add_child(b)


## Moves the first and the last bar. Earlier and later go by the whole stretch.
func _move(a: int, b: int) -> void:
	var last: int = _chart.bars.size() - 1
	var size := _page.to - _page.from + 1
	if a:
		var by := clampi(a * size, -_page.from, last - _page.to)
		_page.choose(_page.from + by, _page.to + by)
	else:
		_page.choose(_page.from, clampi(_page.to + b, _page.from, last))
	_show()
	_look_at_choice()


func _look_at_choice() -> void:
	var line := _page.line_of(_page.from)
	if line:
		_scroll.scroll_vertical = int(line.position.y)
		_scroll.ensure_control_visible(line)


func _show() -> void:
	_which.text = Section.title(_chart.bars, _page.from, _page.to)
	_tempo_name.text = "Speed: %d%%" % roundi(_way.speed * 100)
	var from: float = _chart.bars[_page.from].t
	var to: float = _chart.bars[_page.to + 1].t if _page.to + 1 < _chart.bars.size() else INF
	_play.disabled = not _chart.notes.any(func(n): return n.t > from - 0.01 and n.t < to - 0.01)
	App.marked[_song()] = [_page.from, _page.to]


func _start(demo: bool) -> void:
	App.save_settings()
	App.demo = demo
	App.section = {"from": _page.from, "to": _page.to, "speed": _way.speed, "wait": _way.wait}
	App.open_screen("game")


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")
