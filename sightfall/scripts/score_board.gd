extends Control
## Every song with the best result in each mode and level. A cell leads to the
## song, set up that way.

const CELL := Vector2(122, 54)
const GAP := 6


func _ready() -> void:
	Stage.show_menu()
	App.demo = false
	var songs := App.list_songs()
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	col.add_child(App.label("My scores", 38, App.IVORY, App.display))
	col.add_child(RankBar.new(Scores.total(App.scores)))
	var played := songs.filter(func(s): return App.scores.get("songs", {}).has(Scores.song_key(s))).size()
	var runs := Scores.runs(App.scores)
	col.add_child(App.label("%d of %d songs played, %d %s finished. A first try or a new best adds all its points to your rank, any other run a quarter.\nVirtuoso counts double and a lower speed for less. Watching, waiting and scales don't count." % [played, songs.size(), runs, "run" if runs == 1 else "runs"], 16, App.DIM))
	col.add_child(_heads())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1130, 372)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	col.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	for s in songs:
		rows.add_child(_row(s))
	var back := App.button("Back to songs", App.open_screen.bind("menu"))
	back.size_flags_horizontal = SIZE_SHRINK_BEGIN
	col.add_child(back)
	back.grab_focus()


func _line() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	return row


func _name(text: String, px: int, color: Color) -> Label:
	var l := App.label(text, px, color)
	l.custom_minimum_size = Vector2(236, 0)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	return l


## The modes, each over its levels.
func _heads() -> VBoxContainer:
	var both := VBoxContainer.new()
	both.add_theme_constant_override("separation", 0)
	for heads in [App.MODES, App.DIFFS.Arcade + App.DIFFS.Virtuoso]:
		var row := _line()
		row.add_child(_name("", 15, App.DIM))
		for text in heads:
			var l := App.label(text, 15, App.IVORY if text in App.MODES else App.DIM)
			l.custom_minimum_size.x = (CELL.x + GAP) * App.DIFFS[text].size() - GAP if text in App.MODES else CELL.x
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(l)
		both.add_child(row)
	return both


func _row(s: Dictionary) -> HBoxContainer:
	var row := _line()
	row.add_child(_name(s.title, 17, App.IVORY))
	for mode in App.MODES:
		for d in App.DIFFS[mode]:
			row.add_child(_cell(s, mode, d))
	return row


## Both hands count before one hand, and a high speed before a low one.
func _cell(s: Dictionary, mode: String, diff: String) -> Button:
	var b := {}
	var hand := 2
	for h in [2, 0, 1] if mode == "Virtuoso" else [2]:
		b = Scores.fastest(App.scores, Scores.song_key(s), Scores.way(mode, diff, h))
		if b:
			hand = h
			break
	var notes := []
	if b:
		notes.append("%d%%" % Scores.percent(b))
		if hand != 2:
			notes.append(["right", "left"][hand])
		if b.speed != 100:
			notes.append("%sx" % (b.speed / 100.0))
	var cell := App.button("%s\n%s" % [Scores.points(int(b.score)), " ".join(notes)] if b else "", func():
		App.song = s
		App.settings.merge({"mode": mode, "diff": diff, "hand": hand, "tempo": clampf(b.speed / 100.0, 0.3, 1.2) if b else App.settings.tempo}, true)
		App.open_screen("menu"))
	cell.custom_minimum_size = CELL
	cell.add_theme_font_size_override("font_size", 14)
	cell.tooltip_text = "%s, %s %s" % [s.title, mode, diff]
	if b:
		cell.tooltip_text += "%s, %d%% speed" % [", " + App.HANDS[hand].to_lower() if mode == "Virtuoso" else "", b.speed]
	return cell
