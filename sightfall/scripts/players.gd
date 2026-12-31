extends Control
## Who plays. The stage shows the performer of the one that is selected. The
## very first time there is only the question for a name.

const PIN_FACE := "0123"  # what a PIN looks like in an empty field

var _all := []
var _who := 0  # the selected one
var _rows := VBoxContainer.new()
var _below := VBoxContainer.new()  # about the selected one, or what is being typed
var _say := App.label("", 17, App.WRONG)
var _field: LineEdit
var _asked := false  # a question stands in place of the choices


func _ready() -> void:
	App.demo = false
	App.save_settings()  # what is in the files is what counts here
	_all = Roster.all(App.players_dir)
	_who = maxi(0, _all.find_custom(func(p): return p.id == App.player.id))
	App.intake.watch(self)
	Stage.show_look()
	Stage.turn = 0.4
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_LEFT_WIDE)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 500
	margin.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	var first: bool = _all.size() == 1 and _all[0].name == ""
	col.add_child(App.label("Welcome to Sightfall" if first else "Who's playing?", 28, App.IVORY, App.display))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows)
	col.add_child(scroll)
	_below.add_theme_constant_override("separation", 12)
	col.add_child(_below)
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_say)
	App.view_changed.connect(_stay)
	if first:
		scroll.visible = false
		_ask_first_name()
	else:
		_show()


func _exit_tree() -> void:
	Stage.dress()
	Stage.set_practice(App.settings.view == "Practice")


func _stay() -> void:
	if Stage.practice:
		Stage.set_practice(false)


func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


# --- The list -----------------------------------------------------------------

func _show() -> void:
	_asked = false
	_say.text = ""
	_clear(_rows)
	for i in _all.size():
		var b := App.button(_all[i].name, _select.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.set_pressed_no_signal(i == _who)
		_rows.add_child(b)
		var side := App.label(_facts(_all[i].scores), 17, App.INK if i == _who else App.DIM)
		side.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		side.offset_right = -14
		side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		side.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		side.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(side)
	Stage.dress(Wardrobe.tidy(_all[_who].settings.get("look", {}), Purse.owned(_all[_who].scores)))
	_show_choices()


func _facts(scores: Dictionary) -> String:
	return "%s, %s" % [Scores.rank(Scores.step(Scores.total(scores))), Purse.dollars(Purse.money(scores))]


func _select(i: int) -> void:
	_who = i
	_show.call_deferred()


func _show_choices() -> void:
	_clear(_below)
	_field = null
	var who: Dictionary = _all[_who]
	Career.open(who.scores)
	_below.add_child(App.label("%s plays %s." % [who.name, Career.venue(who.scores).where], 17, App.DIM))
	if _is_locked(who):
		_below.add_child(_type("%s's PIN" % who.name, PIN_FACE, Roster.DIGITS, true, _play))
	var play := App.paint(App.button("Play as %s" % who.name, _play), App.GOLD, App.INK)
	_below.add_child(play)
	var change := HFlowContainer.new()
	change.add_theme_constant_override("h_separation", 8)
	change.add_theme_constant_override("v_separation", 8)
	change.add_child(App.button("Rename", _with_pin.bind(_ask_name)))
	change.add_child(App.button("Take off the PIN" if who.pin else "Set a PIN", _with_pin.bind(_take_pin_off if who.pin else _ask_pin)))
	if _all.size() > 1:
		change.add_child(App.button("Remove", _with_pin.bind(_ask_remove)))
	_below.add_child(change)
	_below.add_child(HSeparator.new())
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 12)
	last.add_child(App.button("Add a player", _ask_new))
	if App.signed_in:
		last.add_child(App.button("Back to songs", App.open_screen.bind("menu")))
	_below.add_child(last)
	(_field if _field else play).grab_focus()


# --- What can be done -----------------------------------------------------------

## The one who is playing already gave the PIN.
func _is_locked(who: Dictionary) -> bool:
	return not who.pin.is_empty() and not _is_here(who)


func _is_here(who: Dictionary) -> bool:
	return App.signed_in and who.id == App.player.id


func _with_pin(action: Callable) -> void:
	var who: Dictionary = _all[_who]
	if _is_locked(who) and not Roster.opens(who, _field.text):
		_say.text = "Type %s's PIN first." % who.name if _field.text == "" else "That is not %s's PIN." % who.name
		_field.clear()
		_field.grab_focus()
		return
	_say.text = ""
	action.call_deferred()


func _play() -> void:
	_with_pin(func():
		if not _is_here(_all[_who]):
			App.sign_in(_all[_who])
		App.open_screen("menu"))


func _ask_first_name() -> void:
	var began := Scores.runs(_all[0].scores) > 0
	_question("What's your name?", ("All you have done so far is yours and stays: %s." % _facts(_all[0].scores) if began else "") \
		+ (" " if began else "") + "Others can add themselves later, each with their own performer, money and places.",
		"Player 1", Roster.LONGEST, "Start", func():
			_all[0].name = _name_typed() if _name_typed() else "Player 1"
			_keep()
			App.sign_in(_all[0])
			App.open_screen("menu"), false)


func _ask_new() -> void:
	_question("A new player", "Starts at home with their own performer, no money and everything still ahead.", "Name", Roster.LONGEST, "Add", func():
		_say.text = Roster.trouble(_name_typed(), _all)
		if _say.text == "":
			App.sign_in(Roster.add(App.players_dir, _name_typed()))
			App.open_screen("performer"))


func _ask_name() -> void:
	_question("A new name for %s" % _all[_who].name, "", "Name", Roster.LONGEST, "Save", func():
		_say.text = Roster.trouble(_name_typed(), _all.filter(func(p): return p != _all[_who]))
		if _say.text == "":
			_all[_who].name = _name_typed()
			_keep()
			_show())
	_field.text = _all[_who].name
	_field.select_all()


func _ask_pin() -> void:
	_question("A PIN for %s" % _all[_who].name, "Four digits. Whoever wants to play as %s has to type them." % _all[_who].name, PIN_FACE, Roster.DIGITS, "Save", func():
		if not Roster.is_pin(_field.text):
			_say.text = "A PIN has four digits."
			return
		_all[_who].pin = Roster.lock(_field.text)
		_keep()
		_show())


func _take_pin_off() -> void:
	_all[_who].pin = {}
	_keep()
	_show()


func _ask_remove() -> void:
	var who: Dictionary = _all[_who]
	_question("Remove %s?" % who.name, "The scores, the money and everything %s bought go to the recycle bin." % who.name, "", 0, "Remove", func():
		if Roster.remove(App.players_dir, who) != OK:
			_say.text = "That did not work, so %s is still here." % who.name
			return
		_all.erase(who)
		if who.id == App.player.id:
			App.signed_in = false
			App.load_player(_all[0])
		_who = 0
		_show())


## Puts the selected one's name and PIN on the disk, and where they are in use.
func _keep() -> void:
	var who: Dictionary = _all[_who]
	if Roster.save(App.players_dir, who) != OK:
		_say.text = "That could not be saved."
	if who.id == App.player.id:
		App.player.name = who.name
		App.player.pin = who.pin


# --- Typing ---------------------------------------------------------------------

func _name_typed() -> String:
	return _field.text.strip_edges()


## hint is empty when there is nothing to type.
func _question(title: String, text: String, hint: String, longest: int, yes: String, action: Callable, can_go_back := true) -> void:
	_asked = can_go_back
	_say.text = ""
	_clear(_below)
	_field = null
	_below.add_child(App.label(title, 24, App.IVORY, App.display))
	if text:
		var l := App.label(text, 17, App.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_below.add_child(l)
	if hint:
		_below.add_child(_type("", hint, longest, false, action))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var b := App.paint(App.button(yes, func(): action.call_deferred()), App.GOLD, App.INK)
	row.add_child(b)
	if can_go_back:
		row.add_child(App.button("Cancel", func(): _show.call_deferred()))
	_below.add_child(row)
	(_field if _field else row.get_child(-1)).grab_focus()


func _type(title: String, hint: String, longest: int, secret: bool, action: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	if title:
		row.add_child(App.label(title, 17))
	_field = LineEdit.new()
	_field.placeholder_text = hint
	_field.max_length = longest
	_field.secret = secret
	_field.keep_editing_on_text_submit = true  # for another try
	_field.size_flags_horizontal = SIZE_EXPAND_FILL
	_field.text_submitted.connect(func(_text): action.call_deferred())
	row.add_child(_field)
	return row


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		if _asked:
			_show()
		elif App.signed_in:
			App.open_screen("menu")
