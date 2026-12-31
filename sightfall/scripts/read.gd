extends Control
## Playing from the sheet music. The page fills the screen, and every key says
## at once whether it was right. The game either waits at every note or keeps
## the beat with clicks. Reading holds the rules, ReadPage draws the music.

const WIDE := 1248.0
const PACES := ["At my own pace", "In time"]
const AGAIN := 0.6  # seconds after the end in which a key doesn't begin anew yet

var reading: Reading
var chart := {}
var now := 0.0  # the clock in time, and what the other notes go by otherwise

var _way: Dictionary = App.settings.read
var _page := ReadPage.new()
var _scroll := ScrollContainer.new()
var _keys := KeyStrip.new()
var _place := App.label("", 17, App.DIM)
var _word := App.label("", 21, App.IVORY, App.body_bold)
var _hands := HBoxContainer.new()
var _levels := HBoxContainer.new()
var _paces := HBoxContainer.new()
var _speed := HBoxContainer.new()
var _speed_name := App.label("", 17)
var _whole: Button
var _weak: Button
var _hide := CheckButton.new()
var _help := CheckButton.new()
var _names: Array = []
var _clicks: Array = []
var _click_at := 0
var _click := AudioStreamPlayer.new()
var _rest_at := 0
var _rest_offs: Array = []
var _down := {}  # midi -> its color on the keys
var _running := false
var _since := 9.0  # the end
var _glide: Tween


func _ready() -> void:
	Stage.show_menu()
	Music.stop()
	get_viewport().disable_3d = true  # nothing of the stage is seen
	App.demo = false
	App.section = {}
	App.muted = App.settings.mute == "Always"
	var back := ColorRect.new()
	back.color = Color("101815")
	back.set_anchors_preset(PRESET_FULL_RECT)
	add_child(back)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_KEEP_SIZE, 12)
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	col.add_child(_build_head())
	col.add_child(_build_ways())
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_theme_constant_override("separation", 6)
	_page.chosen.connect(func(_a, _b): begin())
	_scroll.add_child(_page)
	col.add_child(_scroll)
	col.add_child(_build_foot())
	_keys.custom_minimum_size.y = 66
	col.add_child(_keys)
	add_child(_click)
	_click.volume_db = linear_to_db(maxf(App.settings.rest_volume, 0.0001))
	App.key_down.connect(_on_key_down)
	App.key_up.connect(func(m): _down.erase(m))
	write()


func _exit_tree() -> void:
	get_viewport().disable_3d = false
	App.save_settings()


func _build_head() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var title := App.label(App.song.title, 28, App.IVORY, App.display)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	row.add_child(_place)
	_whole = _button("Whole song", func():
		_page.choose(0, chart.bars.size() - 1)
		begin())
	row.add_child(_whole)
	row.add_child(_button("Start again", begin))
	row.add_child(_button("Back to songs", App.open_screen.bind("menu")))
	return row


func _build_ways() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	for part in [_hands, _levels, _paces, _speed]:
		part.add_theme_constant_override("separation", 6)
		row.add_child(part)
	_speed_name.custom_minimum_size.x = 104
	_speed.add_child(_speed_name)
	var slider := HSlider.new()
	slider.focus_mode = FOCUS_NONE
	slider.min_value = 0.3
	slider.max_value = 1.2
	slider.step = 0.05
	slider.value = _way.speed
	slider.custom_minimum_size = Vector2(150, 24)
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v):
		_way.speed = v
		begin())
	_speed.add_child(slider)
	return row


func _build_foot() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.custom_minimum_size.y = 42  # with and without the button in it
	_word.size_flags_horizontal = SIZE_EXPAND_FILL
	_word.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_word)
	_weak = App.paint(_button("", _take_weak), App.GOLD, App.INK)
	row.add_child(_weak)
	_hide.button_pressed = _way.hide
	_hide.toggled.connect(func(on):
		_way.hide = on
		begin())
	_help.text = "Show me the keys"
	_help.button_pressed = _way.keys
	_help.toggled.connect(func(on):
		_way.keys = on
		begin())
	for b in [_hide, _help]:
		b.focus_mode = FOCUS_NONE
		row.add_child(b)
	return row


## The keyboard belongs to the music here: Space starts again, letters play.
func _button(text: String, action: Callable) -> Button:
	var b := App.button(text, action)
	b.focus_mode = FOCUS_NONE
	return b


func _choices(row: HBoxContainer, names: Array, chosen: int, usable: Callable, pick: Callable) -> void:
	for c in row.get_children():
		row.remove_child(c)
		c.queue_free()
	for i in names.size():
		var b := _button(names[i], func():
			pick.call(i)
			write.call_deferred())
		b.toggle_mode = true
		b.set_pressed_no_signal(i == chosen)
		b.disabled = not usable.call(i)
		row.add_child(b)


## Writes the page for the hands and the level that are chosen.
func write() -> void:
	var levels: Array = App.DIFFS.Virtuoso
	var asks := func(level: String, hand: int) -> bool: return not App.arrange(App.song, level, hand).notes.is_empty()
	if not asks.call(_way.diff, 2):
		_way.diff = "Easy"
	_way.hand = int(_way.hand)
	if not asks.call(_way.diff, _way.hand):
		_way.hand = 2
	var bars: Array = chart.get("bars", [])
	var kept: Array = [_page.from, _page.to] if bars else App.marked.get(Scores.song_key(App.song), [0, App.song.bars.size() - 1])
	chart = App.arrange(App.song, _way.diff, _way.hand)
	if App.settings.fingers:
		Fingering.add(chart.notes)
	_names = Theory.key_names(chart.notes, int(chart.sheet.keys[0][1]) if chart.sheet.keys else 0)
	_page.chords = []
	if App.settings.chords:
		_page.chords = Harmony.of(App.song, chart.sheet.tempo) if _way.diff == "Hard" else chart.chords
	var notes := Judge.new(chart.notes).notes
	_page.reading = null
	_page.setup(notes, chart.sheet, _way.hand, false, WIDE, 172.0 if _way.hand == 2 else 112.0)
	_page.choose(mini(int(kept[0]), chart.bars.size() - 1), mini(int(kept[1]), chart.bars.size() - 1))
	var size_: Array = App.KEYBOARDS[App.settings.keyboard]
	_keys.setup(size_[0], size_[1], _names)
	_choices(_hands, App.HANDS, _way.hand, func(i): return asks.call(_way.diff, i), func(i): _way.hand = i)
	_choices(_levels, levels, levels.find(_way.diff), func(i): return asks.call(levels[i], 2), func(i): _way.diff = levels[i])
	_choices(_paces, PACES, int(_way.in_time), func(_i): return true, func(i): _way.in_time = i == 1)
	begin()


## What is known of the bars of this song, as the level and the hands ask for it.
func _known() -> Array:
	var song: Dictionary = App.settings.by_heart.get_or_add(Scores.song_key(App.song), {})
	return song.get_or_add("%s, %s" % [_way.diff, App.HANDS[_way.hand].to_lower()], [])


## From the start of the chosen bars, ready for the first key.
func begin() -> void:
	_silence()
	_running = false
	_since = 9.0
	var last: int = chart.bars.size() - 1
	App.marked[Scores.song_key(App.song)] = [_page.from, _page.to]
	reading = Reading.new(chart, _page_notes(), _page.from, _page.to, not _way.in_time, _way.speed, _known())
	reading.helped = _way.keys
	reading.wrong.connect(_on_wrong)
	reading.spare.connect(_on_spare)
	reading.bar_changed.connect(_page.redraw)
	reading.judge.note_hit.connect(_on_hit)
	reading.judge.note_missed.connect(func(n): _say("Missed: %s" % Theory.plain(n.s, _names[n.m % 12]), ReadPage.BAD.lightened(0.35)))
	_page.hide_known = _way.hide
	_page.follow(reading)
	now = chart.bars[_page.from].t
	_rest_at = _rest_from(now)
	_clicks = Reading.clicks(chart, _page.from, _page.to, _way.speed) if _way.in_time else []
	_click_at = 0
	_speed.visible = _way.in_time
	_speed_name.text = "Speed: %d%%" % roundi(_way.speed * 100)
	_whole.visible = _page.from > 0 or _page.to < last
	_weak.visible = false
	_show_known()
	if reading.is_over():
		_say("There is nothing to play in these bars.", App.DIM)
	else:
		_say("Press any key on your piano to be counted in." if _way.in_time else "Play the first note. Click a bar to begin there, drag over a few to loop them.", App.DIM)
	_show_place(true)


func _page_notes() -> Array:
	return _page._lines[0]._notes


func _show_known() -> void:
	_hide.text = "Hide bars I know (%d of %d)" % [reading.count_known(), reading.count_bars()]


func _take_weak() -> void:
	var weak: Array = reading.result().weak
	_page.choose(weak[0], weak[1])
	begin()


# --- Playing ----------------------------------------------------------------

func _on_key_down(midi: int, _velocity: float) -> void:
	_down[midi] = App.SOFT
	if reading.is_over():
		if _since < AGAIN:
			return
		begin()
		if reading.is_over():
			return
	if _way.in_time and not _running:
		_running = true
		now = _clicks[0].t - 0.15 * _way.speed
		_say("", App.DIM)
		return
	_running = true
	reading.press(midi, now - _lag())
	if reading.is_over():
		_finish()


func _on_hit(n: Dictionary, quality: int) -> void:
	_down[n.m] = ReadPage.SLIP if n.has("slip") else ReadPage.RIGHT
	if App.muted:
		Synth.note_on(n.m, n.force, "song", App.settings.own_volume)
		_rest_offs.append(n.merged({"who": "song"}))
	if _way.in_time:
		if quality == 2:
			_say("Late" if n.err > 0 else "Early", App.GOLD)
		else:
			_say("Right", App.IVORY)
		return
	var next := reading.judge.next_time()
	if next > n.t + Judge.TOGETHER:
		_page.clear_wrong()
		_say("", App.IVORY)
		now = maxf(now, n.t)


func _on_wrong(midi: int, asked: Array) -> void:
	_down[midi] = ReadPage.BAD
	_show_place()  # the last right key may have been a moment ago
	_page.show_wrong(midi, _names[midi % 12])
	_say(Reading.explain(midi, asked, _names), ReadPage.BAD.lightened(0.35))


## No mistake, but not what the page asks for either.
func _on_spare(n: Dictionary) -> void:
	_down[n.m] = App.GOLD.darkened(0.3)
	var why := "belongs to the other hand" if _way.hand != 2 and n.side != _way.hand else "is in the song too, but this level leaves it out"
	_say("%s %s." % [_names[n.m % 12], why], App.GOLD)


func _lag() -> float:
	return App.settings.offset_ms / 1000.0 * _way.speed


func _process(delta: float) -> void:
	_since += delta
	if _running and not reading.is_over():
		now += delta * (_way.speed if _way.in_time else 1.0)
		if _way.in_time:
			_count()
			reading.update(now - _lag())
			if reading.is_over():
				_finish()
		else:
			now = minf(now, reading.judge.next_time())
		_play_rest()
	_show_place()
	var asked := {}
	if not reading.is_over() and (_way.keys or reading.is_stuck()):
		for n in reading.due():
			asked[n.m] = n
	_keys.show_keys(_down, asked)
	_rest_offs = _rest_offs.filter(func(n):
		if n.t + n.hold <= now or reading.is_over():
			Synth.note_off(n.m, n.who)
			return false
		return true)


func _count() -> void:
	while _click_at < _clicks.size() and _clicks[_click_at].t <= now:
		var c: Dictionary = _clicks[_click_at]
		_click_at += 1
		_click.stream = Section.click(c.first)
		_click.play()
		if c.left:
			_say(str(c.left), App.GOLD)


func _rest_from(t: float) -> int:
	var i: int = chart.rest.find_custom(func(n): return n.t > t - 0.01)
	return i if i >= 0 else chart.rest.size()


## The computer plays what is not asked for, such as the other hand. Without
## the beat it stays behind the player: what falls on a note waits for it.
func _play_rest() -> void:
	var front := reading.judge.next_time()
	while _rest_at < chart.rest.size() and chart.rest[_rest_at].t <= now:
		var n: Dictionary = chart.rest[_rest_at]
		if not _way.in_time and n.t > front - Judge.TOGETHER:
			return
		_rest_at += 1
		if now - n.t < 0.3 and App.settings.rest_volume > 0.0:
			Synth.note_on(n.m, n.force, "game", App.settings.rest_volume)
			_rest_offs = _rest_offs.filter(func(other): return other.m != n.m or other.who != "game")
			_rest_offs.append(n.merged({"who": "game"}))


func _silence() -> void:
	Synth.silence("game")
	Synth.silence("song")
	_rest_offs.clear()


func _show_place(jump := false) -> void:
	var bar := reading.bar_now(now)
	var t := now
	if not _way.in_time and not reading.is_over():
		t = reading.judge.next_time()
	var line := _page.go_to(maxf(t, chart.bars[_page.from].t), bar)
	var wrong := 0
	for b in reading.bars:
		wrong += b.wrong
	_place.text = "Bar %d of %d, %s" % [chart.bars[bar].n, chart.bars[-1].n, "no mistakes" if wrong == 0 else "1 mistake" if wrong == 1 else "%d mistakes" % wrong]
	if line or jump:
		_scroll_to(_page.line_of(bar), jump)


## The line that is played stands at the top, with the next ones under it.
func _scroll_to(line: Control, jump: bool) -> void:
	if _glide:
		_glide.kill()
	if jump:
		await get_tree().process_frame  # the page may be new
		if is_inside_tree() and is_instance_valid(line):
			_scroll.scroll_vertical = int(line.position.y)
		return
	_glide = create_tween()
	_glide.tween_property(_scroll, "scroll_vertical", int(line.position.y), 0.35).set_trans(Tween.TRANS_SINE)


func _finish() -> void:
	_running = false
	_since = 0.0
	_silence()
	_page.follow_end()
	var r := reading.result()
	var words := "All %d notes right." % r.of
	if r.right < r.of or r.wrong:
		words = "%d of %d notes right%s." % [r.right, r.of, "" if _way.in_time else " the first time"]
	if _way.in_time:
		var off := roundi(reading.judge.mean_error() * 1000)
		if absi(off) >= 30:
			words += " You play about %d ms %s." % [absi(off), "late" if off > 0 else "early"]
	_say(words + " Press a key to go again.", App.IVORY if r.weak else App.GOLD)
	_weak.visible = not r.weak.is_empty() and r.weak != [_page.from, _page.to]
	if _weak.visible:
		_weak.text = "Practice " + Section.title(chart.bars, r.weak[0], r.weak[1]).to_lower()
	_show_known()
	App.save_settings()


func _say(text: String, color: Color) -> void:
	_word.text = text
	_word.add_theme_color_override("font_color", color)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _running:
			begin()
		else:
			App.open_screen("menu")
	elif e is InputEventKey:
		var code: int = e.physical_keycode if e.physical_keycode else e.keycode
		if code in [KEY_SPACE, KEY_ENTER, KEY_V]:  # V would switch a view that isn't there
			get_viewport().set_input_as_handled()
			if e.pressed and not e.echo and code != KEY_V:
				begin()
		else:
			App.read_pc_key(e)
