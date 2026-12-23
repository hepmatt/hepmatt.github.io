extends Control
## The playing screen: notes fall onto a piano. Judge holds the rules; this
## file does timing, sound and drawing.

const LEAD_IN := 3.0
const HEADER := 58.0
const FELT_H := 9.0
const GUTTER := 72.0
const EMBER := Color("c4441c")
const QUALITY := ["Perfect", "Good", "OK"]

var judge: Judge
var chart := {}
var now := -LEAD_IN
var rate := 1.0
var over := false

var _strip: ScoreStrip
var _roll_top := HEADER  # where the falling notes come in
var _keys_h := 150.0
var _low := 48
var _high := 83
var _low_note := 60
var _top_note := 72
var _view := 3.0  # seconds of music on screen
var _down := {}  # keys held now: midi -> true
var _glow := {}  # midi -> {"a": strength, "c": color}
var _rest_at := 0
var _rest_offs: Array = []
var _demo_at := 0
var _demo_offs: Array = []
var _first := 0
var _word := ""
var _word_color := App.INK
var _word_age := 9.0
var _overlay: Control
var _recording := AudioStreamPlayer.new()
var _sync: Array = []
var _names := {}
var _backdrop: Backdrop
var _bar_at := 0
var _wrong_at: Array = []


func _ready() -> void:
	var t := App.training
	if t:
		var keys: Array = App.KEYBOARDS[App.settings.keyboard]
		chart = Scales.chart(t.root, t.type, t.pattern, App.settings.hand, keys[0], keys[1])
	else:
		chart = App.arrange(App.song, App.settings.diff, App.settings.hand)
	rate = t.speed if t else App.settings.tempo
	var waiting: bool = App.settings.wait and not App.demo
	judge = Judge.new(chart.notes, chart.rest, waiting, rate)
	judge.note_hit.connect(_on_hit)
	_backdrop = Backdrop.new(judge.notes)
	add_child(_backdrop)
	judge.note_missed.connect(func(n):
		_backdrop.mood.miss(n)
		_say("Missed", App.SOFT))
	judge.wrong_key.connect(_on_wrong)
	App.key_down.connect(_on_key_down)
	App.key_up.connect(_on_key_up)
	if App.settings.sheet and chart.notes:
		_strip = ScoreStrip.new()
		add_child(_strip)
		_strip.setup(judge.notes, chart.sheet, App.settings.hand, 172.0 if App.settings.hand == 2 else 112.0)
		_strip.position.y = HEADER
		_strip.set_anchors_and_offsets_preset(PRESET_TOP_WIDE, PRESET_MODE_KEEP_HEIGHT)
		_strip.offset_top = HEADER
		_strip.offset_bottom = HEADER + _strip.custom_minimum_size.y
		_roll_top = _strip.offset_bottom
		_keys_h = 124.0
	_pick_range()
	_pick_view()
	add_child(_recording)
	if App.settings.recording and not waiting and not App.training:
		_recording.stream = Recording.stream(App.song)
		_sync = Recording.sync(App.song, chart)
		if _recording.stream:
			_recording.volume_db = linear_to_db(maxf(App.settings.rest_volume * 1.6, 0.0001))
			_recording.pitch_scale = rate
			_recording.bus = Recording.bus(rate)


## Shows whole octaves around the piece where they fit, three at least.
func _pick_range() -> void:
	var lo := 200
	var hi := 0
	for n in chart.notes:
		lo = mini(lo, n.m)
		hi = maxi(hi, n.m)
	_low_note = lo
	_top_note = hi
	_low = lo - posmod(lo, 12)
	_high = hi - posmod(hi, 12) + 11
	while _high - _low < 35:
		if _low > 48 or _high >= 95:
			_low -= 12
		else:
			_high += 12
	if _high - _low > 60:
		# A wide piece needs every pixel, so stop just past its last keys.
		_low = lo - (2 if Theory.is_black(lo - 1) else 1)
		_high = hi + (2 if Theory.is_black(hi + 1) else 1)
	_low = maxi(_low, 21)
	_high = mini(_high, 108)


## Fits more or less music on screen so that short notes still show a letter.
func _pick_view() -> void:
	var gaps := []
	for i in range(1, chart.notes.size()):
		var gap: float = chart.notes[i].t - chart.notes[i - 1].t
		if gap > 0.03:
			gaps.append(gap)
	gaps.sort()
	var quick: float = gaps[gaps.size() / 5] if gaps else 1.0
	_view = clampf((720.0 - _roll_top - _keys_h) * quick / 30.0, 1.3, 4.0) / App.settings.spacing


func _process(delta: float) -> void:
	if not over and not get_tree().paused:
		_advance(delta)
	_word_age += delta
	_guide_backdrop()
	if _strip:
		_strip.now = now
	for m in _glow.keys():
		_glow[m].a -= delta * 3.0
		if _glow[m].a <= 0:
			_glow.erase(m)
	queue_redraw()


## Tells the background where the notes fall and where the bar stands.
func _guide_backdrop() -> void:
	_backdrop.roll = Rect2(GUTTER, _roll_top, size.x - GUTTER, _keys_top() - FELT_H - _roll_top)
	var high := _key_span(_top_note)
	_backdrop.lane = Vector2(_key_span(_low_note).x, high.x + high.y)
	while _bar_at + 1 < chart.bars.size() and chart.bars[_bar_at + 1].t <= now:
		_bar_at += 1
	if _bar_at + 1 < chart.bars.size():
		var from: float = chart.bars[_bar_at].t
		_backdrop.follow(_bar_at + clampf((now - from) / (chart.bars[_bar_at + 1].t - from), 0, 0.99))


func _advance(delta: float) -> void:
	now += delta * rate
	if _recording.stream:
		_follow_recording()
	var held := judge.update(now - App.settings.offset_ms / 1000.0)
	if judge.wait:
		now = minf(now, held + App.settings.offset_ms / 1000.0)
	_play_rest()
	if App.demo:
		_play_demo()
	if judge.finished() and now > chart.length + 0.8:
		_finish()


## Keeps the notes in step with the recording, which is the true clock.
func _follow_recording() -> void:
	var at := Recording.to_audio(_sync, now)
	if not _recording.playing:
		if at >= 0 and at < _recording.stream.get_length() - 0.1:
			_recording.play(at)
		return
	var heard := _recording.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * rate
	var drift := Recording.to_score(_sync, heard) - now
	now = now + drift if absf(drift) > 0.15 else now + drift * 0.08


## Plays the written notes that are not the player's job.
func _play_rest() -> void:
	var silent: bool = _recording.playing or App.settings.rest_volume <= 0.0
	while _rest_at < chart.rest.size() and chart.rest[_rest_at].t <= now:
		var n: Dictionary = chart.rest[_rest_at]
		_rest_at += 1
		if not silent and now - n.t < 0.3:
			Synth.note_on(n.m, 0.55, "game", App.settings.rest_volume)
			_rest_offs.append(n)
	_rest_offs = _rest_offs.filter(func(n):
		if n.t + n.d <= now:
			Synth.note_off(n.m, "game")
			return false
		return true)


func _play_demo() -> void:
	while _demo_at < judge.notes.size() and judge.notes[_demo_at].t <= now:
		var n: Dictionary = judge.notes[_demo_at]
		_demo_at += 1
		App.play_key(n.m, 0.7)
		_demo_offs.append(n)
	_demo_offs = _demo_offs.filter(func(n):
		if n.t + n.d * 0.96 <= now:
			App.release_key(n.m)
			return false
		return true)


# --- Input ------------------------------------------------------------------

func _on_key_down(midi: int, _velocity: float) -> void:
	_down[midi] = true
	if over or get_tree().paused:
		return
	judge.press(midi, now - App.settings.offset_ms / 1000.0)


func _on_key_up(midi: int) -> void:
	_down.erase(midi)


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and not over:
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and not get_tree().paused and not over and not App.demo:
		App.read_pc_key(e)


func _on_hit(n: Dictionary, quality: int) -> void:
	_glow[n.m] = {"a": 1.0, "c": App.HAND_COLORS[n.h]}
	_backdrop.hit(n, quality, _key_span(n.m))
	if judge.wait:
		return
	if App.demo:
		return
	_say(QUALITY[quality], [App.FELT, App.HAND_COLORS[0], App.SOFT][quality])


func _on_wrong(midi: int) -> void:
	_backdrop.mood.wrong_key()
	_wrong_at.append(now)
	_glow[midi] = {"a": 1.0, "c": App.WRONG}
	_say("Wrong key: " + Theory.note_name(midi), App.WRONG)


func _say(text: String, color: Color) -> void:
	_word = text
	_word_color = color
	_word_age = 0.0


# --- Pause and results ------------------------------------------------------

func _set_paused(on: bool) -> void:
	get_tree().paused = on
	if on:
		Synth.silence()
		_recording.stop()
		_show_overlay("Paused", [], true)
	else:
		_overlay.queue_free()
		_overlay = null


func _finish() -> void:
	over = true
	_recording.stop()
	if App.demo:
		_show_overlay("That's how it goes", ["Your turn when you're ready."], false)
		return
	var acc := judge.accuracy()
	var lines := ["%d%% accuracy" % roundi(acc * 100), "Longest streak: %d notes" % judge.best_streak]
	if judge.wait:
		lines.append("%d notes played, %d wrong keys" % [judge.hits(), judge.wrong])
	else:
		lines[0] += ", %d points" % judge.score
		lines.append("Perfect %d, good %d, OK %d, missed %d, wrong keys %d" % [judge.counts[0], judge.counts[1], judge.counts[2], judge.misses, judge.wrong])
		var ms := roundi(judge.mean_error() * 1000)
		if judge.hits() >= 12 and absi(ms) >= 15:
			lines.append("You play %d ms %s on average." % [absi(ms), "late" if ms > 0 else "early"])
	if App.training:
		lines = _training_result() + lines
	_show_overlay("Finished", lines, false)


## Puts the go on record and says how close the player is to learning it.
func _training_result() -> Array:
	if judge.wait:
		return ["Now try it without the waiting."]
	var t := App.training
	var id := Scales.key(t.root, t.type, t.pattern, App.settings.hand)
	var old: Dictionary = App.settings.learned.get(id, {})
	var clean := Scales.clean_runs(judge.notes, _wrong_at, chart.run, Scales.RUNS[t.pattern])
	var new := Scales.record(old, clean, t.speed)
	App.settings.learned[id] = new
	App.save_settings()
	var out := ["%d of %d runs without a mistake" % [clean.count(true), clean.size()]]
	if new.learned > old.get("learned", 0.0):
		out.append("Learned at %d%% speed!%s" % [roundi(new.learned * 100), " The patterns are open." if t.pattern == 0 and not old.get("learned", 0.0) else ""])
	elif new.learned < t.speed and new.row > 0:
		out.append("%d in a row so far, %d to go." % [new.row, Scales.TO_LEARN - new.row])
	return out


func _show_overlay(title: String, lines: Array, can_resume: bool) -> void:
	_overlay = CenterContainer.new()
	_overlay.set_anchors_preset(PRESET_FULL_RECT)
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 460
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	list.add_child(App.label(title, 34, App.INK, App.display))
	for l in lines:
		list.add_child(App.label(l, 19))
	var first: Button
	if can_resume:
		first = App.button("Resume", func(): _set_paused(false))
		list.add_child(first)
	var again := App.button("Play it now" if App.demo else "Start again", func():
		App.demo = false
		_leave("game"))
	list.add_child(again)
	list.add_child(App.button("Back to scales" if App.training else "Back to songs", _leave.bind("training" if App.training else "menu")))
	panel.add_child(list)
	_overlay.add_child(panel)
	add_child(_overlay)
	(first if first else again).grab_focus()


func _leave(screen: String) -> void:
	get_tree().paused = false
	App.open_screen(screen)


# --- Drawing ----------------------------------------------------------------

func _keys_top() -> float:
	return size.y - _keys_h


func _white_width() -> float:
	return (size.x - GUTTER) / _whites(_high + 1)


## How many white keys lie below a key, counted from the left edge.
func _whites(midi: int) -> int:
	var n := 0
	for m in range(_low, midi):
		if not Theory.is_black(m):
			n += 1
	return n


## Left edge and width of a key.
func _key_span(midi: int) -> Vector2:
	if _names.get("size") != size:
		_names = {"size": size}
	if _names.has(midi):
		return _names[midi]
	var w := _white_width()
	var x := GUTTER + _whites(midi) * w
	_names[midi] = Vector2(x - w * 0.32, w * 0.64) if Theory.is_black(midi) else Vector2(x, w)
	return _names[midi]


func _y_at(t: float) -> float:
	var bottom := _keys_top() - FELT_H
	return bottom - (t - now) / _view * (bottom - _roll_top)


func _draw() -> void:
	_draw_roll()
	_draw_bars()
	_draw_notes()
	_draw_keys()
	_draw_header()
	if _word_age < 0.7:
		var a := clampf(1.6 - _word_age / 0.45, 0, 1)
		_text(Vector2(GUTTER, _keys_top() - 34), _word, 26, Color(_word_color, a), App.display, HORIZONTAL_ALIGNMENT_CENTER, size.x - GUTTER)
	if now < 0 and not over:
		var left := ceili(-now)
		_text(Vector2(GUTTER, size.y * 0.42), str(left), 96, App.INK, App.display, HORIZONTAL_ALIGNMENT_CENTER, size.x - GUTTER)


## Over the background: a faint stripe under each black key, a line between octaves.
func _draw_roll() -> void:
	var bottom := _keys_top()
	for m in range(_low, _high + 1):
		var span := _key_span(m)
		if Theory.is_black(m):
			draw_rect(Rect2(span.x, _roll_top, span.y, bottom - _roll_top), Color(App.INK, 0.05))
		elif m % 12 == 0 or m % 12 == 5:
			draw_line(Vector2(span.x, _roll_top), Vector2(span.x, bottom), Color(App.INK, 0.24 if m % 12 == 0 else 0.12), 1.0)
	draw_rect(Rect2(0, _roll_top, GUTTER, bottom - _roll_top), Color("d9dfd5"))


func _draw_bars() -> void:
	for b in chart.bars:
		var y := _y_at(b.t)
		if y < _roll_top or y > _keys_top():
			continue
		draw_line(Vector2(GUTTER, y), Vector2(size.x, y), Color(App.INK, 0.32), 1.0)
		_text(Vector2(8, y + 14), str(b.n), 13, App.SOFT, App.body, HORIZONTAL_ALIGNMENT_LEFT)
	if App.settings.diff == "Hard":
		return
	for c in chart.chords:
		var y := _y_at(c.t)
		if y > _roll_top + 8 and y < _keys_top():
			_text(Vector2(8, y - 6), c.name, _shrink(c.name, App.body_bold, 20, GUTTER - 12), App.INK, App.body_bold, HORIZONTAL_ALIGNMENT_LEFT)


func _draw_notes() -> void:
	var bottom := _keys_top() - FELT_H
	while _first < judge.notes.size() and judge.notes[_first].t + judge.notes[_first].d < now - 1.0:
		_first += 1
	var black := []
	for i in range(_first, judge.notes.size()):
		var n: Dictionary = judge.notes[i]
		if n.t > now + _view:
			break
		if Theory.is_black(n.m):
			black.append(n)
		else:
			_draw_note(n, bottom)
	for n in black:
		_draw_note(n, bottom)


func _draw_note(n: Dictionary, bottom: float) -> void:
	var span := _key_span(n.m)
	var foot := _y_at(n.t)
	var head := minf(_y_at(n.t + n.d) + 3, foot - 22)
	var color: Color = App.HAND_COLORS[n.h]
	if Theory.is_black(n.m):
		color = color.darkened(0.42)
	if n.state == Judge.MISSED:
		color = Color("98a298")
	if n.state == Judge.HIT:
		# A played note sinks into the felt while it lasts.
		foot = minf(foot, bottom)
		if head >= bottom - 2:
			return
	head = maxf(head, _roll_top)
	foot = minf(foot, bottom)
	if foot - head < 2:
		return
	var rect := Rect2(span.x + 1.5, head, span.y - 3, foot - head)
	var s := StyleBoxFlat.new()
	s.bg_color = color.lightened(0.18) if n.state == Judge.HIT and _down.has(n.m) else color
	s.set_corner_radius_all(int(minf(5, rect.size.x / 4)))
	draw_style_box(s, rect)
	var px := _shrink(n.s, App.body_bold, 22, span.y - 3)
	if rect.size.y >= px * 0.95 and not App.settings.hide_letters:
		_text(Vector2(span.x - 10, foot - 6), n.s, px, Color.WHITE, App.body_bold, HORIZONTAL_ALIGNMENT_CENTER, span.y + 20)
	if n.has("f") and rect.size.y >= px + 24:
		_text(Vector2(span.x - 10, head + 19), n.f, 16, Color(1, 1, 1, 0.85), App.body, HORIZONTAL_ALIGNMENT_CENTER, span.y + 20)


func _draw_keys() -> void:
	var top := _keys_top()
	draw_rect(Rect2(0, top - FELT_H, size.x, FELT_H), App.FELT.lerp(EMBER, _backdrop.mood.heat if App.settings.background else 0.0))
	draw_rect(Rect2(0, top, size.x, _keys_h), App.INK)
	# What to press next, shown as soon as it touches the felt.
	var due := {}
	for i in range(_first, judge.notes.size()):
		var n: Dictionary = judge.notes[i]
		if n.t > now + (0.05 if judge.wait else 0.0):
			break
		if (n.state == Judge.PENDING and judge.wait) or (n.state == Judge.HIT and n.t + n.d > now and _down.has(n.m)):
			due[n.m] = App.HAND_COLORS[n.h]
	for pass_black in [false, true]:
		for m in range(_low, _high + 1):
			if Theory.is_black(m) != pass_black:
				continue
			var span := _key_span(m)
			var color := Color("222b26") if pass_black else App.IVORY
			if _down.has(m):
				color = Color("56635b") if pass_black else Color("d3dad0")
			if due.has(m):
				color = due[m].darkened(0.3) if pass_black else due[m].lightened(0.35)
			if _glow.has(m):
				color = color.lerp(_glow[m].c, clampf(_glow[m].a, 0, 1))
			var tall := _keys_h * 0.62 if pass_black else _keys_h - 4
			draw_rect(Rect2(span.x + (0.0 if pass_black else 0.75), top, span.y - (0.0 if pass_black else 1.5), tall), color)
			if not pass_black:
				var name := Theory.name_at(Theory.spell(m, 0))
				var px := _shrink(name, App.body, 18, span.y - 2)
				var ink := App.INK if m % 12 == 0 or due.has(m) or _glow.has(m) or _down.has(m) else App.SOFT
				if not App.settings.hide_letters:
					_text(Vector2(span.x, size.y - 14), name, px, ink, App.body_bold if m % 12 == 0 else App.body, HORIZONTAL_ALIGNMENT_CENTER, span.y)
				if m == 60:
					draw_circle(Vector2(span.x + span.y / 2, size.y - 38), 3.5, App.FELT)


func _draw_header() -> void:
	draw_rect(Rect2(0, 0, size.x, HEADER), App.FELT)
	var pale := Color("cfdcd2")
	_text(Vector2(20, 37), App.song.title, _shrink(App.song.title, App.display, 25, size.x * 0.42), App.IVORY, App.display)
	var mode := "%s, %s" % [App.HANDS[App.settings.hand], Scales.PATTERNS[App.training.pattern] if App.training else App.settings.diff]
	if rate != 1.0:
		mode += ", %d%% speed" % roundi(rate * 100)
	if App.demo:
		mode += ", demo"
	_text(Vector2(size.x * 0.45, 36), mode, 17, pale)
	if App.demo:
		return
	var right := "%d wrong" % judge.wrong if judge.wait else "%d points" % judge.score
	_text(Vector2(size.x - 420, 36), "Streak %d" % judge.streak + ("  x%d" % judge.multiplier() if judge.multiplier() > 1 and not judge.wait else ""), 17, pale, App.body, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	_text(Vector2(size.x - 210, 37), right, 21, App.IVORY, App.body_bold, HORIZONTAL_ALIGNMENT_RIGHT, 190)


func _shrink(text: String, font: Font, px: int, width: float) -> int:
	var key := "%s%d%d%d" % [text, px, int(width), font.get_instance_id()]
	if not _names.has(key):
		while px > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 1
		_names[key] = px
	return _names[key]


func _text(at: Vector2, text: String, px: int, color: Color, font: Font = App.body, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, at, text, align, width, px, color)
