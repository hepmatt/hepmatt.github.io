extends Control
## The places to perform in, from the bedroom up. The stage behind the panel
## turns into the one that is being looked at. Only an open one can be played.

var _seen: int = Career.at(App.scores)
var _rows := VBoxContainer.new()
var _title := App.label("", 24, App.IVORY, App.display)
var _what := App.label("", 17, App.IVORY)
var _facts := App.label("", 17, App.DIM)
var _go: Button


func _ready() -> void:
	App.demo = false
	Stage.show_place()
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_LEFT_WIDE)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 460
	margin.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	col.add_child(App.label("Where you play", 28, App.IVORY, App.display))
	_rows.add_theme_constant_override("separation", 6)
	col.add_child(_rows)
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(gap)
	for l in [_title, _what, _facts]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l)
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 12)
	_go = App.paint(App.button("Play here", _choose), App.GOLD, App.INK)
	last.add_child(_go)
	last.add_child(App.button("Back to songs", App.open_screen.bind("menu")))
	col.add_child(last)
	App.view_changed.connect(_stay)
	_show()


func _exit_tree() -> void:
	Stage.move_to(Career.at(App.scores))
	Stage.set_practice(App.settings.view == "Practice")


func _stay() -> void:
	if Stage.practice:
		Stage.set_practice(false)


func _show() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for i in Career.VENUES.size():
		var open := Career.is_open(App.scores, i)
		var b := App.button(Career.VENUES[i].name, _look_at.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.set_pressed_no_signal(i == _seen)
		_rows.add_child(b)
		var ink := App.INK if i == _seen else App.GOLD if i == Career.at(App.scores) else App.DIM
		var side := App.label("you play here" if i == Career.at(App.scores) else "open" if open else "not yet", 17, ink)
		side.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		side.offset_right = -14
		side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		side.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		side.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(side)
		if i == _seen:
			b.grab_focus()
	var v: Dictionary = Career.VENUES[_seen]
	_title.text = v.name
	_what.text = v.what
	var facts := ["Pays %s to %s, depending on how well you play." % [Purse.dollars(v.pay[0]), Purse.dollars(v.pay[1])]]
	facts.append("You can slow a song down here, or let it wait for you." if _seen == 0 else "Every song is live: full speed, and nobody waits for you.")
	if not Career.is_open(App.scores, _seen):
		facts.append("They call when they hear how well it went %s." % Career.VENUES[_seen - 1].where)
	elif Career.goal(App.scores, _seen):
		facts.append(Career.goal(App.scores, _seen))
	_facts.text = "\n".join(facts)
	_go.disabled = not Career.is_open(App.scores, _seen)
	Stage.move_to(_seen)


func _look_at(i: int) -> void:
	_seen = i
	_show.call_deferred()


func _choose() -> void:
	Career.choose(App.scores, _seen)
	App.save_scores()
	App.open_screen("menu")


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")
