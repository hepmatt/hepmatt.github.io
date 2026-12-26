class_name DevMode
extends CanvasLayer
## For trying things out. Every place is open, with as many people as you like,
## and short clips show how they react. Ctrl+Shift+D switches it on and off, and
## it is always off at the start. It works on a copy of the scores, the look and
## the learned scales, so nothing that happens here is kept.

const CROWDS := {"First night": 0.0, "Half full": 0.5, "Sold out": 1.0}  # the share of the places that is taken, or as few as come at first
## A clip is a piece of a song that plays itself. before and now: the share of
## the notes that is hit until it begins, and in it. ends: it goes on to the last
## note and to what the audience makes of it.
const CLIPS := {
	"While you play": {
		"They listen in": {"before": 0.6, "now": 1.0, "ends": false},
		"They lose interest": {"before": 1.0, "now": 0.0, "ends": false},
	},
	"The ending": {
		"Perfect, 100%": {"before": 1.0, "now": 1.0, "ends": true},
		"Good, 82%": {"before": 0.82, "now": 0.82, "ends": true},
		"Average, 65%": {"before": 0.65, "now": 0.65, "ends": true},
		"Poor, 30%": {"before": 0.3, "now": 0.3, "ends": true},
	},
}
const SONG := "Ode to Joy"  # long enough for all of them

var kept := {}  # what comes back afterwards: scores, look and learned
var _many := "Sold out"
var _song := {}  # the one chosen before the clip
var _panel: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50
	kept = {"scores": App.scores, "look": App.settings.look, "learned": App.settings.learned}
	App.scores = App.scores.duplicate(true)
	App.settings.look = App.settings.look.duplicate(true)
	App.settings.learned = App.settings.learned.duplicate(true)
	App.scores.career.open = Career.VENUES.size() - 1
	_gather()
	var sign_ := App.button("Developer mode (F1)", toggle)
	sign_.theme = get_tree().root.theme  # it does not come through a layer by itself
	sign_.focus_mode = Control.FOCUS_NONE
	sign_.add_theme_font_size_override("font_size", 15)
	sign_.add_theme_color_override("font_color", App.GOLD)
	add_child(sign_)
	sign_.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)


func turn_off() -> void:
	App.set_dev(false)
	App.open_screen("menu")


## Everything as it was before.
func leave() -> void:
	_forget_clip()
	App.scores = kept.scores
	App.settings.look = kept.look
	App.settings.learned = kept.learned
	get_tree().paused = false
	Stage.dress()
	Stage.move_to(Career.at(App.scores))


func is_open() -> bool:
	return _panel != null


func toggle() -> void:
	if _panel:
		_close()
	elif App.clip:
		clip_over()
	else:
		var screen := get_tree().current_scene
		if screen and screen.has_method("hold"):
			screen.hold()
		_open()


## Back to the choices, and to the song that was selected.
func clip_over() -> void:
	_go_to(Career.at(App.scores))
	_open()


func _watch(clip: Dictionary) -> void:
	_close()
	if not App.clip:
		_song = App.song
	App.clip = clip
	App.demo = false
	App.training = {}
	App.section = {}
	for s in App.list_songs():
		if s.title == SONG:
			App.song = s
	get_tree().paused = false
	App.open_screen("game")


func _gather() -> void:
	for i in Career.VENUES.size():
		App.scores.career.fame[i] = Career.fame_for(i, CROWDS[_many])


func _forget_clip() -> void:
	if App.clip:
		App.clip = {}
		App.song = _song


func _go_to(i: int) -> void:
	_forget_clip()
	Career.choose(App.scores, i)
	Stage.move_to(i)
	get_tree().paused = false
	App.open_screen("menu")


func _close() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null


func _open() -> void:
	_close()
	_panel = ColorRect.new()
	_panel.color = Color(0, 0, 0, 0.5)
	_panel.theme = get_tree().root.theme
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(middle)
	var box := PanelContainer.new()
	box.custom_minimum_size.x = 760
	var back := App.glass(28)
	back.bg_color.a = 0.97  # there is another screen full of words behind it
	box.add_theme_stylebox_override("panel", back)
	middle.add_child(box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	box.add_child(col)
	col.add_child(App.label("Developer mode", 28, App.IVORY, App.display))
	var what := App.label("Every place is open, and nothing you do here is kept. Your money, scores, rank and places come back when you turn it off.", 17, App.DIM)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(what)
	col.add_child(App.label("Where", 17, App.GOLD))
	var places := GridContainer.new()
	places.columns = 3
	places.add_theme_constant_override("h_separation", 8)
	places.add_theme_constant_override("v_separation", 8)
	for i in Career.VENUES.size():
		places.add_child(_choice(Career.VENUES[i].name, i == Career.at(App.scores), func():
			_go_to(i)
			_open()))
	col.add_child(places)
	col.add_child(App.label("How many people", 17, App.GOLD))
	col.add_child(_row(CROWDS.keys().map(func(many): return _choice(many, many == _many, func():
		_many = many
		_gather()
		_open()))))
	for kind in CLIPS:
		col.add_child(App.label("Watch a clip: " + kind.to_lower(), 17, App.GOLD))
		col.add_child(_row(CLIPS[kind].keys().map(func(name_): return _choice(name_, false, _watch.bind(CLIPS[kind][name_])))))
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	col.add_child(gap)
	col.add_child(_row([_choice("Close and play here (F1)", false, _close), _choice("Turn off (Ctrl+Shift+D)", false, turn_off)]))
	add_child(_panel)


func _row(buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	for b in buttons:
		row.add_child(b)
	return row


func _choice(text: String, chosen: bool, action: Callable) -> Button:
	var b := App.button(text, action)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return App.paint(b, App.GOLD, App.INK) if chosen else b
