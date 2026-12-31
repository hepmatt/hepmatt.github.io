extends Control
## The playing screen. Judge holds the rules and Stage shows the notes in 3D;
## this file does timing, sound and what is written on top.

const LEAD_IN := 3.0
const HEADER := 58.0
const QUALITY := ["Perfect", "Good", "OK"]
const HELD_BREATH := 1.0  # seconds between the last note and the applause
const APPLAUSE := 1.6  # seconds before the report covers it
const SILENCE := 3.6  # the same when nobody claps, so that it can be felt
const WIDE := 880  # the report
const CLIP := 15.0  # seconds that a clip of the playing lasts
const RUN_UP := 6.0  # seconds before the last note where a clip of the ending begins
const CLIP_END := 9.5  # how long it stays after it

var judge: Judge
var chart := {}
var now := -LEAD_IN
var rate := 1.0
var over := false

var _strip: ScoreStrip
var _low := 48
var _high := 83
var _view := 3.0  # seconds of music on screen
var _down := {}  # keys held now: midi -> true
var _glow := {}  # midi -> {"a": strength, "c": color}
var _rest_at := 0
var _rest_offs: Array = []
var _demo_at := 0
var _demo_offs: Array = []
var _demo_rings: Array = []
var _first := 0
var _word := ""
var _word_color := App.IVORY
var _word_age := 9.0
var _word_at := Vector2(20, 520)
var _overlay: Control
var _recording := AudioStreamPlayer.new()
var _sync: Array = []
var _names := {}
var _mood: Mood
var _bar_at := 0
var _band: ChordBand  # the names of the chords, or null
var _tags: ChordTags
var _wrong_at: Array = []
var _wrong_keys: Array = []  # {"t", "m"} for the report
var _key_names: Array = []  # what is written on the twelve keys
var _fold := false  # a key counts in any octave
var _prompt := false
var _clip := {}  # what plays itself, see DevMode
var _clip_at := 0  # the note it has come to
var _clip_from := 0.0
var _misses_in_a_row := 0
var _missed_at := -9.0
var _offer := -1  # the number of a place that wants the player from now on
var _meter: Meter
var _audience: Audience  # only for a performance that counts
var _reactions: Reactions  # only on the stream
var _finale := 0.0  # how many seconds the fireworks take, when there are any
var _switch: Button
var _from := 0.0  # where the song begins, later if its recording does
var _part := {}  # the bars being practiced, see Section
var _turns: Array = []  # how every time around went
var _tick_at := 0
var _click := AudioStreamPlayer.new()
var _turn_list: TurnList
var _touched := {}  # finger -> the key it holds, see _touch
var _heard: Array = []  # song notes sounding because the player hit them


func _ready() -> void:
	var t := App.training
	if t:
		var keys: Array = App.KEYBOARDS[App.settings.keyboard]
		chart = Scales.chart(t.root, t.type, t.pattern, App.settings.hand, keys[0], keys[1])
	elif App.clip:
		_clip = App.clip
		chart = App.arrange(App.song, "Medium", 2, "Arcade")
	else:
		chart = App.arrange(App.song, App.settings.diff, App.settings.hand, App.settings.mode)
	if App.settings.fingers and not _clip and not (t and chart.notes[0].has("f")):
		Fingering.add(chart.notes)
	if t or not App.settings.chords:
		chart.chords = []
	elif App.settings.mode == "Arcade" or App.settings.diff == "Hard":
		chart.chords = Harmony.of(App.song, chart.sheet.tempo)
	var whole := chart
	if App.section and not t and not _clip:
		_part = App.section
		chart = Section.cut(chart, _part.from, _part.to)
		now = -chart.gap
	var live: bool = _clip or (not t and not _part and Career.is_live(App.scores))
	rate = t.speed if t else _part.speed if _part else 1.0 if live else App.settings.tempo
	var waiting: bool = (_part.wait if _part else App.settings.wait) and not App.demo and not live
	if App.settings.recording and not waiting and not t and not _clip:
		_recording.stream = Recording.stream(App.song)
		_sync = Recording.sync(App.song, whole)
		var bar := Recording.first_bar(App.song, whole) if _recording.stream and not _part else 0
		if bar > 0:
			chart = Section.begin_at(chart, bar)
			_from = chart.bars[bar].t
			now = _from - LEAD_IN
	_fold = chart.get("fold", false)
	App.muted = App.settings.mute == "Always" or (App.settings.mute == "In Arcade" and _fold)
	# In Arcade every key is taken as the letter it is, in any octave, so the
	# rest of the song can't excuse a wrong one.
	judge = Judge.new(chart.notes, [] if _fold else chart.rest, waiting, rate)
	judge.note_hit.connect(_on_hit)
	_mood = Mood.new(judge.notes)
	judge.note_missed.connect(_on_miss)
	judge.wrong_key.connect(_on_wrong)
	App.key_down.connect(_on_key_down)
	App.key_up.connect(_on_key_up)
	if App.settings.sheet and chart.notes:
		_strip = ScoreStrip.new()
		add_child(_strip)
		var hand: int = 0 if _fold else App.settings.hand
		_strip.colorful = _fold
		_strip.line_from = ChordBand.LINE if chart.chords else 0.0
		_strip.setup(judge.notes, chart.sheet, hand, (172.0 if hand == 2 else 112.0) - (22.0 if chart.chords else 0.0))
		_strip.position.y = HEADER
		_strip.set_anchors_and_offsets_preset(PRESET_TOP_WIDE, PRESET_MODE_KEEP_HEIGHT)
		_strip.offset_top = HEADER
		_strip.offset_bottom = HEADER + _strip.custom_minimum_size.y
	var top: float = _strip.offset_bottom if _strip else HEADER
	_key_names = Theory.key_names(chart.notes, int(chart.sheet.keys[0][1]) if chart.sheet.keys else 0)
	if chart.chords:
		_tags = ChordTags.new(chart.chords)
		add_child(_tags)
		_band = ChordBand.new(chart.chords, _key_names, _strip, _fold)
		add_child(_band)
		_band.set_anchors_and_offsets_preset(PRESET_TOP_WIDE, PRESET_MODE_KEEP_HEIGHT)
		_band.offset_top = top
		top += ChordBand.TALL
		_band.offset_bottom = top
	_pick_range()
	_pick_view()
	Stage.clear_top = top / size.y
	if not App.demo and not waiting and not t and not _part:
		_audience = Audience.new(Career.venue(App.scores), Career.draw(App.scores, Career.at(App.scores)))
	Stage.show_song(_low, _high, _key_names, _fold, _mood, chart.notes + chart.rest, _audience)
	Stage.lane.numbered = not t.is_empty()
	if not App.demo:
		_meter = Meter.new(judge, _audience)
		_meter.position = Vector2(20, top + (18 if not _band else 10))
		_word_at = Vector2(20, _meter.position.y + _meter.size.y + 34)
		add_child(_meter)
	add_child(_click)
	if _part:
		_click.volume_db = linear_to_db(maxf(App.settings.rest_volume, 0.0001))
		if not App.demo:
			_turn_list = TurnList.new()
			_turn_list.position = _meter.position + Vector2(0, _meter.size.y + 10)
			_word_at = Vector2(20, _turn_list.position.y + _turn_list.size.y + 34)
			add_child(_turn_list)
	if _meter and _word_at.y > size.y - 90:  # there it would be on the keys
		_word_at = _meter.position + Vector2(_meter.size.x + 14, 30)
	if _audience and _audience.venue.has("live"):
		_reactions = Reactions.new(judge, _audience)
		_reactions.in_key(int(chart.sheet.keys[-1][1]) if chart.sheet.keys else 0)
		_reactions.top = top
		add_child(_reactions)
	add_child(_recording)
	if _recording.stream:
		_recording.volume_db = linear_to_db(maxf(App.settings.rest_volume * 1.6, 0.0001))
		_recording.pitch_scale = rate
		_recording.bus = Recording.bus(rate)
	_add_view_switch()
	if _clip:
		_begin_clip()
	else:
		_ask_volume()


## Everything before the clip counts as played, without a sound.
func _begin_clip() -> void:
	_clip_from = maxf(0.0, chart.length - RUN_UP if _clip.ends else chart.length * 0.5 - CLIP / 2)
	now = _clip_from
	judge.set_block_signals(true)
	_play_clip(_clip.before)
	judge.update(now)
	judge.set_block_signals(false)
	for n in judge.notes:
		if n.state == Judge.HIT:
			_mood.hit(n, 1.0)
		elif n.state == Judge.MISSED:
			_mood.miss(n)
	for i in 80:
		_mood.update(0.1)
		_audience.update(_mood.form, _mood.heat, now / chart.length, 0.1, _mood.judged())


## Hits this share of the notes, spread evenly, and leaves out the others.
func _play_clip(share: float) -> void:
	while _clip_at < judge.notes.size() and judge.notes[_clip_at].t <= now:
		var n: Dictionary = judge.notes[_clip_at]
		judge.update(n.t)
		if ceili((_clip_at + 1) * share - 0.001) > ceili(_clip_at * share - 0.001):
			judge.press(n.m, n.t)
		_clip_at += 1


## Small and in the header, for a mouse. The V key does the same.
func _add_view_switch() -> void:
	_switch = App.button("", func(): App.set_view(App.other_view()))
	_switch.focus_mode = FOCUS_NONE
	_switch.add_theme_font_size_override("font_size", 16)
	_switch.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_switch.grow_horizontal = GROW_DIRECTION_BEGIN
	_switch.offset_right = -20.0 if App.demo else -200.0
	_switch.offset_left = _switch.offset_right
	_switch.offset_top = 10
	add_child(_switch)


## Before the first song of an evening: the piano itself has to be quiet, or
## it plays over the song. And the other way round when it is needed again.
func _ask_volume() -> void:
	if App.demo or App.midi_names.is_empty():
		return
	if App.muted and not App.piano_down:
		App.piano_down = true
		_show_prompt("Turn your piano's volume all the way down", "The song comes from this computer. When you hit a note, you hear it as it sounds in the song.")
	elif not App.muted and App.piano_down:
		App.piano_down = false
		_show_prompt("You can turn your piano's volume back up", "In Virtuoso your own playing is meant to be heard.")


func _show_prompt(title: String, text: String) -> void:
	var list := _open_overlay(560)
	var head := App.label(title, 30, App.IVORY, App.display)
	var more := App.label(text, 18, App.DIM)
	for l in [head, more]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(l)
	var go := App.paint(App.button("Ready", _close_prompt), App.GOLD, App.INK)
	list.add_child(go)
	go.grab_focus()
	_prompt = true
	get_tree().paused = true


func _close_prompt() -> void:
	_prompt = false
	get_tree().paused = false
	_overlay.queue_free()
	_overlay = null


## Shows whole octaves around the piece where they fit, three at least.
## Arcade is the one octave from middle C.
func _pick_range() -> void:
	if _fold:
		_low = Arranger.MIDDLE_C
		_high = Arranger.MIDDLE_C + 11
		return
	if App.settings.all_keys and not App.training:
		_low = App.KEYBOARDS[App.settings.keyboard][0]
		_high = App.KEYBOARDS[App.settings.keyboard][1]
		return
	var lo := 200
	var hi := 0
	for n in chart.notes:
		lo = mini(lo, n.m)
		hi = maxi(hi, n.m)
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
	# Middle C is the landmark, so it is always there.
	_low = clampi(_low, 21, Arranger.MIDDLE_C)
	_high = clampi(_high, Arranger.MIDDLE_C + 11, 108)


## Fits more or less music on screen so that short notes still show a letter.
func _pick_view() -> void:
	var gaps := []
	for i in range(1, chart.notes.size()):
		var gap: float = chart.notes[i].t - chart.notes[i - 1].t
		if gap > 0.03:
			gaps.append(gap)
	gaps.sort()
	var quick: float = gaps[gaps.size() / 5] if gaps else 1.0
	_view = clampf(420.0 * quick / 30.0, 1.6, 4.0) / App.settings.spacing


func _process(delta: float) -> void:
	if not over and not get_tree().paused:
		_advance(delta)
	if _audience and not over:
		_audience.update(_mood.form, _mood.heat, _done(), delta, _mood.judged())
	_word_age += delta
	_switch.text = ("Running slowly? " if Stage.slow and not Stage.practice else "") + App.other_view() + " view (V)"
	_guide_stage(delta)
	if _strip:
		_strip.now = now
	if _band:
		_band.now = now
		_tags.show_from(_band.at(), now, _view)
	for m in _glow.keys():
		_glow[m].a -= delta * 3.0
		if _glow[m].a <= 0:
			_glow.erase(m)
	queue_redraw()


## Shows the notes, keys and bars on the stage as they stand now.
func _guide_stage(delta: float) -> void:
	while _bar_at + 1 < chart.bars.size() and chart.bars[_bar_at + 1].t <= now:
		_bar_at += 1
	if _bar_at + 1 < chart.bars.size():
		var from: float = chart.bars[_bar_at].t
		Stage.fire.follow(_bar_at + clampf((now - from) / (chart.bars[_bar_at + 1].t - from), 0, 0.99))
	while _first < judge.notes.size() and judge.notes[_first].t + judge.notes[_first].d < now - 1.0:
		_first += 1
	# What to press next while waiting, and what is being held rightly.
	var due := {}
	for i in range(_first, judge.notes.size()):
		var n: Dictionary = judge.notes[i]
		if n.t > now + (0.05 if judge.wait else 0.0):
			break
		if (n.state == Judge.PENDING and judge.wait) or (n.state == Judge.HIT and n.t + n.d > now and _down.has(n.m)):
			due[n.m] = Stage.lane.color_of(n).srgb_to_linear()
	Stage.now = now
	Stage.lane.show_notes(judge.notes, _first, now, _view, _down)
	Stage.lane.show_bars(chart.bars, _bar_at, now, _view)
	Stage.lane.show_keys(_down, due, _glow, delta)
	var caps := _letter_keys()
	Stage.lane.show_caps(caps)
	Stage.lane.show_fingers(Fingering.ahead(judge.notes, _first, now, now + _view, _down) if App.settings.fingers and not over and not caps and not App.on_phone else {}, delta)


## The timing correction in song time, which runs slower than the clock when
## the speed is turned down.
func _lag() -> float:
	return App.settings.offset_ms / 1000.0 * rate


## The share of the song that has gone by.
func _done() -> float:
	return (now - _from) / maxf(chart.length - _from, 1.0)


func _advance(delta: float) -> void:
	now += delta * rate
	if _recording.stream:
		_follow_recording()
	if _clip:
		_play_clip(_clip.now)
		if not _clip.ends and now > _clip_from + CLIP:
			_finish()
			return
	var held := judge.update(now - _lag())
	if judge.wait:
		now = minf(now, held + _lag())
	_play_rest()
	if _part:
		_count_turns()
	if App.demo:
		_play_demo()
	if judge.finished():
		_end(now - chart.length)


## Clicks before every time around, and says how the last one went.
func _count_turns() -> void:
	while _tick_at < chart.ticks.size() and chart.ticks[_tick_at].t <= now:
		if now - chart.ticks[_tick_at].t < 0.2:
			_click.stream = Section.click(chart.ticks[_tick_at].first)
			_click.play()
		_tick_at += 1
	if App.demo or now < _turns.size() * chart.period + chart.span + Judge.WINDOWS[2] * rate + 0.02 or _turns.size() >= chart.times:
		return
	_turns.append(Section.result(chart, judge.notes, _wrong_at, _turns.size()))
	_turn_list.show_turns(_turns)


## Keeps the notes in step with the recording, which is the true clock.
func _follow_recording() -> void:
	var from := 0.0  # where the song's time and this one's differ
	if _part:
		if Section.counting(chart, now):
			_recording.stop()
			return
		from = chart.from_t - floorf((now + 0.001) / chart.period) * chart.period
	var at := Recording.to_audio(_sync, now + from)
	if not _recording.playing:
		if at >= 0 and at < _recording.stream.get_length() - 0.1:
			_recording.play(at)
		return
	var heard := _recording.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * rate
	var drift := Recording.to_score(_sync, heard) - from - now
	now = now + drift if absf(drift) > 0.15 else now + drift * 0.08


## Plays the written notes that are not the player's job.
func _play_rest() -> void:
	var silent: bool = _recording.playing or (_part and _recording.stream) or App.settings.rest_volume <= 0.0
	var ahead := 0.0 if judge.wait else Synth.AHEAD * rate  # nobody knows when a player who takes their time goes on
	while _rest_at < chart.rest.size() and chart.rest[_rest_at].t - ahead <= now:
		var n: Dictionary = chart.rest[_rest_at]
		_rest_at += 1
		if not silent and now - n.t < 0.3:
			Synth.note_on(n.m, n.force, "game", App.settings.rest_volume, 0.0, (n.t - now) / rate)
			_rest_offs = _rest_offs.filter(func(other): return other.m != n.m)
			_rest_offs.append(n)
	_rest_offs = _rest_offs.filter(func(n):
		if n.t + n.hold <= now:
			Synth.note_off(n.m, "game")
			return false
		return true)
	_heard = _heard.filter(func(n):
		if n.t + n.get("hold", n.d) <= now:
			Synth.note_off(n.o, "song")
			return false
		return true)


func _play_demo() -> void:
	while _demo_at < judge.notes.size() and judge.notes[_demo_at].t <= now:
		var n: Dictionary = judge.notes[_demo_at]
		_demo_at += 1
		App.play_key(n.m, n.get("force", 0.6) + 0.05)
		_demo_offs.append(n)
		_demo_rings = _demo_rings.filter(func(other): return other.m != n.m)
		_demo_rings.append(n)
	_demo_offs = _demo_offs.filter(func(n):
		if n.t + n.d * 0.96 <= now:
			App.release_key(n.m, true)
			return false
		return true)
	_demo_rings = _demo_rings.filter(func(n):
		if n.t + n.get("hold", n.d) <= now:
			Synth.note_off(n.m, "you")
			return false
		return true)


# --- Input ------------------------------------------------------------------

func _on_key_down(midi: int, _velocity: float) -> void:
	if _prompt:
		_close_prompt()
		return
	if _fold:
		midi = Arranger.MIDDLE_C + midi % 12
	_down[midi] = true
	if over or get_tree().paused or (_part and Section.counting(chart, now - _lag(), Judge.WINDOWS[2] * rate)):
		return
	judge.press(midi, now - _lag())


func _on_key_up(midi: int) -> void:
	if _fold:
		midi = Arranger.MIDDLE_C + midi % 12
	_down.erase(midi)


## In the browser most people have no piano, so the keys on the screen say which
## letter of the computer plays them, and can be touched or clicked.
func _letter_keys() -> Dictionary:
	if not App.in_browser or App.midi_names or App.demo or over or App.on_phone:
		return {}
	var caps := {}
	for m in range(_low, _high + 1):
		var cap := App.pc_key_for(m)
		if cap:
			caps[m] = cap
	return caps


func _touch(e: InputEvent) -> void:
	var finger := -1
	if e is InputEventScreenTouch:
		finger = e.index
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.device != InputEvent.DEVICE_ID_EMULATION:
		finger = 99
	if finger < 0:
		return
	if _touched.has(finger):
		App.release_key(_touched[finger])
		_touched.erase(finger)
	if e.pressed and not App.demo and not over and not get_tree().paused:
		var near := Stage.keys_at(e.position)
		if near:
			# A finger covers more than one key, so the one that is due now is meant.
			var due := near.filter(func(k): return judge.is_due(k, now - _lag()))
			var m: int = due[0] if due else near[0]
			_touched[finger] = m
			App.play_key(m, 0.7)


func _gui_input(e: InputEvent) -> void:
	if App.in_browser:
		_touch(e)
	if _finale and not over and e is InputEventMouseButton and e.pressed:
		_finish()


func _unhandled_input(e: InputEvent) -> void:
	if _prompt:
		return
	if _finale and not over:
		if e.is_action_pressed("ui_cancel") or e.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			_finish()
		return
	if _clip:
		if e.is_action_pressed("ui_cancel") and not over:
			get_viewport().set_input_as_handled()
			_finish()
	elif e.is_action_pressed("ui_cancel") and not over:
		_set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and not get_tree().paused and not over and not App.demo:
		App.read_pc_key(e)


func _on_hit(n: Dictionary, quality: int) -> void:
	_glow[n.m] = {"a": 1.0, "c": Stage.lane.color_of(n).srgb_to_linear()}
	_mood.hit(n, Judge.CREDIT[quality])
	Stage.lane.burst(n.m, Stage.lane.color_of(n), quality)
	_misses_in_a_row = 0
	if App.muted and not _recording.playing:
		Synth.note_on(n.o, n.get("force", 0.6) + 0.1, "song", maxf(App.settings.rest_volume * 1.5, 0.3))
		_heard = _heard.filter(func(other): return other.o != n.o)
		_heard.append(n)
	if judge.wait:
		return
	if App.demo:
		return
	_say(QUALITY[quality], [App.GOLD, App.IVORY, App.DIM][quality])


## A chord that is missed counts and sounds once.
func _on_miss(n: Dictionary) -> void:
	_mood.miss(n)
	_say("Missed", App.DIM)
	if absf(n.t - _missed_at) < 0.03:
		return
	_missed_at = n.t
	_misses_in_a_row += 1
	Synth.sour_note(n.get("o", n.m), _misses_in_a_row, App.settings.own_volume * 0.8)


func _on_wrong(midi: int) -> void:
	_mood.wrong_key()
	_wrong_at.append(now)
	_wrong_keys.append({"t": now, "m": midi})
	_glow[midi] = {"a": 1.0, "c": App.WRONG.srgb_to_linear()}
	_say("Wrong key: " + _key_names[midi % 12], App.WRONG)


func _say(text: String, color: Color) -> void:
	_word = text
	_word_color = color
	_word_age = 0.0


# --- Pause and results ------------------------------------------------------

## Something else covers the screen.
func hold() -> void:
	if not (over or _prompt or _finale or _clip or get_tree().paused):
		_set_paused(true)


func _set_paused(on: bool) -> void:
	get_tree().paused = on
	if on:
		Synth.silence()
		_recording.stop()
		_show_overlay("Paused", [], true)
	else:
		_overlay.queue_free()
		_overlay = null


## After the last note nobody moves for a moment. Then the audience says what
## it thinks, and then the report comes up over it.
func _end(since: float) -> void:
	if _audience == null:
		if since > 0.8:
			_finish()
		return
	if _audience.verdict < 0:
		if since > HELD_BREATH * rate:
			_hear_verdict()
		return
	var silent: bool = _audience.verdict == Audience.POOR and _audience.venue.get("poor", "boo") != "boo"
	if since > (HELD_BREATH + (_finale if _finale else CLIP_END if _clip else SILENCE if silent else APPLAUSE)) * rate:
		_finish()


func _hear_verdict() -> void:
	_audience.finish(judge.accuracy())
	Stage.crowd.respond()
	if _reactions:
		_reactions.finish()
	if _audience.verdict == Audience.GREAT and _audience.venue.has("fireworks"):
		_finale = Stage.show_finale(clampf(inverse_lerp(Audience.GREAT_FROM, 100, judge.accuracy() * 100), 0.0, 1.0), _audience.house())
		for part in [_strip, _band, _tags, _meter, _switch]:
			if part:
				part.visible = false


func _exit_tree() -> void:
	if _finale:
		Stage.set_practice(App.settings.view == "Practice")


func _finish() -> void:
	over = true
	_recording.stop()
	if _clip:
		App.dev.clip_over()
		return
	if _part and not App.demo:
		if _turns.size() < chart.times:
			_turns.append(Section.result(chart, judge.notes, _wrong_at, _turns.size()))
		var clean := _turns.filter(Section.is_clean).size()
		_show_overlay("%d times around" % _turns.size(), ["%d of them without a mistake" % clean if clean else "Not one without a mistake yet. Try it slower."], false)
		return
	if App.demo:
		_show_overlay("That's how it goes", ["Your turn when you're ready."], false)
		return
	var report := Report.read(judge, chart.bars, _wrong_keys, _key_names, _audience != null and Career.is_live(App.scores))
	var list := _open_overlay(WIDE)
	if _reactions:
		_reactions.covered = WIDE
	var head := HBoxContainer.new()
	var title := App.label(App.song.title, 32, App.IVORY, App.display)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(title)
	list.add_child(head)
	var shop := ""
	if not App.training and not judge.wait and judge.hits() > 0:
		shop = _keep_score(report, head, list)
	if App.training:
		for l in _training_result():
			list.add_child(App.label(l, 19, App.GOLD))
	var view := ReportView.new(report)
	list.add_child(view)
	var advice := App.label(report.advice, 18, App.IVORY)
	advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if report.weak and not App.training:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		advice.size_flags_horizontal = SIZE_EXPAND_FILL
		advice.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(advice)
		var work := App.button("Practice " + Section.title(chart.bars, report.weak.first, report.weak.last).to_lower(), func():
			App.marked[Scores.song_key(App.song)] = [report.weak.first, report.weak.last]
			_leave("bars"))
		work.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(work)
		list.add_child(row)
	else:
		list.add_child(advice)
	if report.delay:
		list.add_child(_correction(report))
	_add_ways_out(list, null, shop)
	_switch.visible = false
	if _meter:
		_meter.visible = false


## Saves the run, says how it compares, moves the rank on and pays. Returns what
## the way to the shop says.
func _keep_score(report: Dictionary, head: Control, list: Control) -> String:
	var from := Scores.total(App.scores)
	var how := Scores.way("Arcade" if _fold else "Virtuoso", App.settings.diff, App.settings.hand)
	var beat := Scores.add(App.scores, Scores.song_key(App.song), how, roundi(rate * 100), report)
	var night := Career.perform(App.scores, Scores.song_key(App.song), Career.LEVEL["Arcade" if _fold else "Virtuoso"][App.settings.diff], roundi(rate * 100), chart.length - _from, report.accuracy, _audience.most, beat.full)
	Purse.pay(App.scores, night.pay)
	App.save_scores()
	var old: Dictionary = beat.before
	var text := "First score with these notes saved" if beat.changed else "First score saved"
	if beat.score:
		text = "New best score! Before: %s" % Scores.points(int(old.score))
	elif beat.accuracy:
		text = "New best accuracy! Before: %d%%" % Scores.percent(old)
	elif not beat.first:
		text = "Your best: %s points, %d%%" % [Scores.points(int(old.score)), Scores.percent(old)]
	var new: bool = beat.score or beat.accuracy
	if new:
		_celebrate()
	head.add_child(App.label(text, 21 if new else 17, App.GOLD if new else App.DIM, App.body_bold if new else null))
	var bar := RankBar.new(from)
	list.add_child(bar)
	bar.reached.connect(_celebrate)
	bar.gain(beat.worth, beat.full)
	if App.in_browser and night.offer >= 0:  # the demo stays at home
		App.scores.career.open = 0
		night.offer = -1
		App.save_scores()
	list.add_child(VenueBar.new(night))
	if night.offer >= 0:
		_celebrate()
		_offer = night.offer
	if App.in_browser:
		return ""
	return "Shop: you have %s" % Purse.dollars(Purse.money(App.scores))


## The fire shoots up, sparks fly from every key and a chord rolls upwards.
func _celebrate() -> void:
	_mood.celebrate()
	Synth.silence("best")
	var tween := create_tween()
	for wave in 3:
		tween.tween_callback(func():
			for m in range(_low, _high + 1):
				if not Theory.is_black(m):
					Stage.lane.burst(m, App.GOLD, wave))
		tween.tween_interval(0.35)
	var chord := create_tween()
	for m in [60, 64, 67, 72, 76, 79]:
		chord.tween_callback(Synth.note_on.bind(m, 0.5, "best", App.settings.rest_volume))
		chord.tween_interval(0.085)
	chord.tween_interval(1.4)
	chord.tween_callback(Synth.silence.bind("best"))


## Offers to take a steady delay out of the timing from now on.
func _correction(report: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var words := App.label("This run would have scored %d%%." % roundi(report.corrected * 100), 17, App.IVORY)
	var fix := Button.new()
	App.paint(fix, App.GOLD, App.INK)
	fix.text = "Correct it by %d ms" % absi(report.delay)
	fix.pressed.connect(func():
		App.settings.offset_ms = clampf(App.settings.offset_ms + report.delay, -200, 200)
		App.save_settings()
		fix.disabled = true
		fix.text = "Corrected"
		words.text = "Counts from the next song on. You can change it in Settings.")
	row.add_child(fix)
	row.add_child(words)
	return row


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
	var list := _open_overlay(460)
	list.add_child(App.label(title, 34, App.IVORY, App.display))
	for l in lines:
		list.add_child(App.label(l, 19))
	if can_resume:
		list.add_child(ViewTabs.new())
	_add_ways_out(list, App.button("Resume", func(): _set_paused(false)) if can_resume else null)


## An empty pane in the middle of the screen. Returns the list to fill.
func _open_overlay(wide: float) -> VBoxContainer:
	_overlay = CenterContainer.new()
	_overlay.set_anchors_preset(PRESET_FULL_RECT)
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = wide
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 12)
	panel.add_child(list)
	_overlay.add_child(panel)
	add_child(_overlay)
	_overlay.sort_children.connect(_fit.bind(panel))  # sorting undoes the scale
	return list


## A report with everything in it at once is taller than the screen, so it is
## drawn a little smaller.
func _fit(panel: Control) -> void:
	panel.pivot_offset = Vector2(panel.size.x / 2, 0)
	panel.scale = Vector2.ONE * minf(1.0, size.y / panel.size.y)


func _add_ways_out(list: VBoxContainer, first: Button, shop := "") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var again := App.button("Play it now" if App.demo else "Start again", func():
		App.demo = false
		_leave("game"))
	var back := App.button("Back to scales" if App.training else "Other bars" if _part else "Back to songs", _leave.bind("training" if App.training else "bars" if _part else "menu"))
	var home: Button = App.button("Back to songs", _leave.bind("menu")) if _part else null
	var spend: Button = null
	if shop:
		spend = App.button(shop, _leave.bind("performer"))
		for c in ["font_color", "font_hover_color", "font_focus_color"]:
			spend.add_theme_color_override(c, App.GOLD)
	var move: Button = null
	if _offer >= 0:
		move = App.paint(App.button("Go to %s" % Career.VENUES[_offer].name, func():
			Career.choose(App.scores, _offer)
			App.save_scores()
			_leave("venues")), App.GOLD, App.INK)
	for b in [move, first, again, back, home, spend]:
		if b:
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(b)
	list.add_child(row)
	(first if first else again).grab_focus()


func _leave(screen: String) -> void:
	get_tree().paused = false
	App.open_screen(screen)


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	if _finale:
		if not over:
			var seen := smoothstep(3.0, 4.5, (now - chart.length) / rate)
			draw_rect(Rect2(size.x / 2 - 118, size.y - 48, 236, 32), Color(0.016, 0.026, 0.022, 0.62 * seen))
			_text(Vector2(0, size.y - 26), "Enter ends the clip" if _clip else "Enter shows your report", 17, Color(App.IVORY, 0.9 * seen), App.body, HORIZONTAL_ALIGNMENT_CENTER, size.x)
		return
	_draw_header()
	if _word_age < 0.7:
		var a := clampf(1.6 - _word_age / 0.45, 0, 1)
		_text(_word_at, _word, 24, Color(_word_color, a), App.display)
	if _part and not over:
		if Section.counting(chart, now) and _tick_at > 0:
			_text(Vector2(0, size.y * 0.5), str(chart.ticks[_tick_at - 1].left), 110, App.IVORY, App.display, HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.8)
	elif now < 0 and not over:
		var left := ceili(-now)
		_text(Vector2(0, size.y * 0.5), str(left), 110, App.IVORY, App.display, HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.8)


func _draw_header() -> void:
	draw_rect(Rect2(0, 0, size.x, HEADER), Color(0.016, 0.026, 0.022, 0.9))
	draw_rect(Rect2(0, HEADER - 2, size.x * clampf(_done(), 0, 1), 2), App.GOLD)
	_text(Vector2(20, 37), App.song.title, _shrink(App.song.title, App.display, 25, size.x * 0.42), App.IVORY, App.display)
	var mode: String = "Arcade, " + App.settings.diff
	if App.training:
		mode = "%s, %s" % [App.HANDS[App.settings.hand], Scales.PATTERNS[App.training.pattern]]
	elif not _fold:
		mode = "Virtuoso, %s, %s" % [App.settings.diff, App.HANDS[App.settings.hand].to_lower()]
	if _part:
		mode = Section.title(chart.bars, 0, _part.to - _part.from) + ", " + (App.settings.diff if _fold else App.HANDS[App.settings.hand].to_lower())
	if rate != 1.0:
		mode += ", %d%% speed" % roundi(rate * 100)
	if App.demo:
		mode += ", demo"
	if _clip:
		mode = "A clip, Esc ends it"
	_text(Vector2(size.x * 0.45, 36), mode, 17, App.DIM)
	if App.demo or _clip:
		return
	_text(Vector2(size.x - 210, 37), "%d wrong" % judge.wrong if judge.wait else Scores.points(judge.score) + " points", 21, App.IVORY, App.body_bold, HORIZONTAL_ALIGNMENT_RIGHT, 190)


func _shrink(text: String, font: Font, px: int, width: float) -> int:
	var key := "%s%d%d%d" % [text, px, int(width), font.get_instance_id()]
	if not _names.has(key):
		while px > 9 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 1
		_names[key] = px
	return _names[key]


func _text(at: Vector2, text: String, px: int, color: Color, font: Font = App.body, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font, at, text, align, width, px, color)
