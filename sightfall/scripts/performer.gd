extends Control
## The dressing room, which is the shop as well: who plays, what they wear and
## what they play on. Anything can be tried on. What isn't owned goes back on
## the rack at the end. The camera goes around the performer while the choices
## are made, and dragging turns it by hand.

const SWATCH := Vector2(54, 34)
const PERSON := "Person"
const RACKS := {"Hat": "Hats", "Top": "Tops", "Bottom": "Bottoms", "Shoes": "Shoes", "Instrument": "Instruments", "Finish": "Finishes"}
const NOTHING := "No hat"

var _look: Dictionary = App.settings.look  # what is kept
var _tried: Dictionary = _look.duplicate(true)  # what is seen
var _open := PERSON
var _tabs := HFlowContainer.new()
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _tag := VBoxContainer.new()  # about the thing that is being looked at
var _money := App.label("", 26, App.GOLD, App.body_bold)
var _say := App.label("", 17, App.GOLD)
var _swing := 0.0
var _held := 0.0  # seconds until the camera moves by itself again


func _ready() -> void:
	App.demo = false
	Stage.show_look(_notes())
	Stage.turn = 0.4
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_LEFT_WIDE)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 520
	margin.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var head := HBoxContainer.new()
	var title := App.label("Performer and shop", 28, App.IVORY, App.display)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	head.add_child(_money)
	col.add_child(head)
	_tabs.add_theme_constant_override("h_separation", 6)
	_tabs.add_theme_constant_override("v_separation", 6)
	col.add_child(_tabs)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	_scroll.add_child(_rows)
	col.add_child(_scroll)
	_tag.add_theme_constant_override("separation", 8)
	col.add_child(_tag)
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_say)
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 12)
	last.add_child(App.button("Back to songs", App.open_screen.bind("menu")))
	var full := Button.new()
	full.text = "Full fire"
	full.toggle_mode = true
	full.tooltip_text = "How it looks when you play your best"
	full.toggled.connect(func(on): Stage.blaze = 1.0 if on else 0.35)
	last.add_child(full)
	last.add_child(App.label("Drag the picture to turn it.", 16, App.DIM))
	col.add_child(last)
	App.view_changed.connect(_stay)
	_enter(PERSON)


func _exit_tree() -> void:
	App.save_settings()
	Stage.blaze = 0.35
	Stage.back = false
	Stage.dress()
	Stage.set_practice(App.settings.view == "Practice")


## V still switches the view for later, but here the performer stays in sight.
func _stay() -> void:
	if Stage.practice:
		Stage.set_practice(false)


## The performer plays the selected song while being looked at.
func _notes() -> Array:
	var song := App.song
	if song.is_empty():
		song = App.list_songs().back()
	return App.arrange(song, "Hard", 2).notes


# --- Racks --------------------------------------------------------------------

func _enter(rack: String) -> void:
	_open = rack
	Stage.back = rack in ["Instrument", "Finish"]
	_say.text = ""
	_clear(_tabs)
	for r in [PERSON] + RACKS.keys():
		var b := App.button(RACKS.get(r, r), func(): _enter.call_deferred(r))
		b.toggle_mode = true
		b.set_pressed_no_signal(r == rack)
		_tabs.add_child(b)
		if r == rack:
			b.grab_focus()
	_show()


func _clear(box: Container) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


## at is the button that keeps the focus, counted along the rack.
func _show(at := -1) -> void:
	_clear(_rows)
	_money.text = Purse.dollars(Purse.money(App.scores))
	if _open == PERSON:
		_words("Performer", Wardrobe.PEOPLE, _tried, "who")
		_swatches("Skin", Wardrobe.SKINS, _tried, "skin", _seen_skin)
		_words("Hair", Wardrobe.HAIR[_tried.who], _tried.hair, _tried.who)
		_swatches("Hair color", Wardrobe.HAIR_COLORS, _tried, "hair_color", _seen)
	else:
		if _open == "Hat":
			_rack_row("", at)
		for name_ in Goods.by_price(_open):
			_rack_row(name_, at)
	_show_tag()


## The name on the left and the price on the right.
func _rack_row(name_: String, at: int) -> void:
	var here := _rows.get_child_count()
	var chosen: bool = _tried[_open] == name_
	var b := App.button(name_ if name_ else NOTHING, _try.bind(name_, here))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.set_pressed_no_signal(chosen)
	_rows.add_child(b)
	if name_:
		var mine := Goods.owns(Purse.owned(App.scores), name_)
		var ink := App.INK if chosen else App.DIM if mine else App.GOLD if Purse.hurdle(App.scores, name_) == "" else App.IVORY
		var price := App.label("yours" if mine else Purse.dollars(Goods.find(name_).price), 17, ink)
		price.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		price.offset_right = -14
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		price.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(price)
	if here == at:
		b.grab_focus()


## Puts a thing on. It is kept when it is owned.
func _try(name_: String, at: int) -> void:
	_tried[_open] = name_
	if name_ == "" or Goods.owns(Purse.owned(App.scores), name_):
		_look[_open] = name_
	_say.text = ""
	Stage.dress(_tried)
	_show.call_deferred(at)


## Colors for the thing being looked at, and the way to buy it.
func _show_tag() -> void:
	_clear(_tag)
	if _open == PERSON or _tried[_open] == "":
		return
	var name_: String = _tried[_open]
	var it := Goods.find(name_)
	if it.has("what"):
		_tag.add_child(App.label(it.what, 17, App.DIM))
	if it.has("color"):
		_swatches("Color", Goods.COLORS, _tried.color, name_, _seen, _tag, it.color)
	if _open == "Finish" and not Goods.find(_tried.Instrument).lacquer:
		_tag.add_child(App.label("Only the grand pianos come in other finishes.", 17, App.DIM))
	if Goods.owns(Purse.owned(App.scores), name_):
		return
	var hurdle := Purse.hurdle(App.scores, name_)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var b := App.paint(App.button("Buy for %s" % Purse.dollars(it.price), _buy.bind(name_)), App.GOLD, App.INK)
	b.disabled = hurdle != ""
	row.add_child(b)
	if hurdle:
		row.add_child(App.label(hurdle, 17, App.IVORY))
	_tag.add_child(row)
	if it.has("gems") and not Goods.VIRTUOSO.keys().all(func(slot): return Goods.find(_tried[slot]).has("gems")):
		_tag.add_child(App.button("Try on the whole outfit", _try_virtuoso))


func _try_virtuoso() -> void:
	for slot in Goods.VIRTUOSO:
		_tried[slot] = Goods.VIRTUOSO[slot]
	Stage.dress(_tried)
	_show.call_deferred()


func _buy(name_: String) -> void:
	if not Purse.buy(App.scores, name_):
		return
	App.save_scores()
	_look[_open] = name_
	if _tried.color.has(name_):
		_look.color[name_] = _tried.color[name_]
	App.save_settings()
	_say.text = "%s. It's yours." % name_
	var at := Goods.by_price(_open).find(name_) + (1 if _open == "Hat" else 0)
	var chord := create_tween()
	for m in [72, 76, 79, 84]:
		chord.tween_callback(Synth.note_on.bind(m, 0.45, "shop", App.settings.rest_volume))
		chord.tween_interval(0.08)
	chord.tween_interval(0.9)
	chord.tween_callback(Synth.silence.bind("shop"))
	_show.call_deferred(at)


# --- The person ---------------------------------------------------------------

func _row(title: String, into: Container) -> HFlowContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(App.label(title, 17, App.DIM))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	box.add_child(row)
	into.add_child(box)
	return row


func _words(title: String, names: Dictionary, into: Dictionary, key: String) -> void:
	var row := _row(title, _rows)
	for n in names:
		var b := App.button(n, _pick.bind(into, key, n, false, [_rows, row.get_parent().get_index(), row.get_child_count()]))
		b.toggle_mode = true
		b.set_pressed_no_signal(into[key] == n)
		row.add_child(b)


## Colors as they are, with the name of the chosen one in the title.
func _swatches(title: String, colors: Dictionary, into: Dictionary, key: String, seen: Callable, box: Container = _rows, usual := "") -> void:
	var now: String = into.get(key, usual)
	var row := _row("%s: %s" % [title, now.to_lower()], box)
	for n in colors:
		var b := App.button("", _pick.bind(into, key, n, true, [box, row.get_parent().get_index(), row.get_child_count()]))
		b.custom_minimum_size = SWATCH
		b.tooltip_text = n
		App.swatch(b, seen.call(colors[n]), now == n)
		row.add_child(b)


## What the light of the hall makes of a color, close to how it looks there.
func _seen(c: Vector3) -> Color:
	return Color(c.x, c.y, c.z).linear_to_srgb()


func _seen_skin(c: Vector3) -> Color:
	return _seen(c * Vector3(0.62, 0.40, 0.29))


## place says where the button was: its box, its row and its place there.
func _pick(into: Dictionary, key: String, name_: String, only_color: bool, place: Array) -> void:
	into[key] = name_
	for k in ["who", "skin", "hair_color"]:
		_look[k] = _tried[k]
	_look.hair = _tried.hair.duplicate()
	if _open != PERSON and Goods.owns(Purse.owned(App.scores), key):
		_look.color[key] = name_
	Stage.dress(_tried, only_color)
	_show_again.call_deferred(place)


func _show_again(place: Array) -> void:
	_show()
	place[0].get_child(place[1]).get_child(1).get_child(place[2]).grab_focus()


# --- The camera ---------------------------------------------------------------

## An upright stands between the performer and whoever looks from behind it.
func _furthest() -> float:
	return 0.75 if Goods.find(_tried.Instrument).has("tall") else 1.4


func _process(delta: float) -> void:
	_held = maxf(0.0, _held - delta)
	if _held == 0.0:
		_swing += delta * 0.22
		var wide := minf(0.62, _furthest() / 2)
		Stage.turn = lerpf(Stage.turn, wide + wide * sin(_swing), 1.0 - exp(-delta * 1.5))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		Stage.turn = clampf(Stage.turn - e.relative.x * 0.008, -0.35, _furthest())
		_held = 8.0


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		App.open_screen("menu")
