class_name ReadPage
extends SheetPage
## The sheet to play from. It shows where the player is, marks every note as it
## is played, and puts a wrong key where it would stand in the music.

const RIGHT := Color("1f7a3d")
const SLIP := Color("b06a00")  # right after a wrong key
const BAD := Color("c8281a")
const ROOM := 17.0  # for the names of the chords
const NEARBY := 0.6  # seconds

var reading: Reading
var chords: Array = []
var hide_known := false
var now := 0.0  # where the player is, in seconds of the song

var _at: Line  # the line with the place in it


## Begins a new time through.
func follow(r: Reading) -> void:
	reading = r
	for l in _lines:
		l.ghosts.clear()
		l.queue_redraw()


## Shows the place, and returns its line when that is another one than before.
func go_to(t: float, bar: int) -> Control:
	var l := line_of(bar)
	var moved := l != _at
	if not moved and t == now and l.here == bar:
		return null
	now = t
	if moved and is_instance_valid(_at):
		_at.here = -1
		_at.queue_redraw()
	_at = l
	_at.here = bar
	_at.queue_redraw()
	return l if moved else null


func redraw(bar: int) -> void:
	line_of(bar).queue_redraw()


## A wrong key at the place where the player is. spelled is its name.
func show_wrong(midi: int, spelled: String) -> void:
	_at.add_ghost(now, midi, spelled)


## Those at a place are gone when the right notes have been played.
func clear_wrong() -> void:
	for l in _lines:
		if l.ghosts:
			l.ghosts.clear()
			l.queue_redraw()


## The end: the place is no longer marked.
func follow_end() -> void:
	for l in _lines:
		l.queue_redraw()


func _new_line() -> SheetPage.Line:
	var l := Line.new()
	l.page = self
	return l


## A click takes the song from there to its end, a stretch drawn with the button
## held only those bars.
func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		var i := _bar_at(e.position)
		if i >= 0:
			_anchor = i
			choose(i, _lines[-1].last)
			chosen.emit(from, to)
			accept_event()
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var i := _bar_at(e.position)
		if i >= 0 and i != _anchor and [mini(i, _anchor), maxi(i, _anchor)] != [from, to]:
			choose(_anchor, i)
			chosen.emit(from, to)


class Line:
	extends SheetPage.Line

	var page: ReadPage
	var here := -1  # the bar the player is in, if it is on this line
	var ghosts: Array = []  # {"t", "h", "p", "mark", "name"}

	func lay(whole: ScoreStrip, a: int, b: int, end: float, wide: float, count: int) -> void:
		super(whole, a, b, end, wide, count)
		custom_minimum_size.y += ROOM
		_middle_c = _middle_c.map(func(y): return y + ROOM)

	## What is not chosen is gray, so the rest needs no color behind it.
	func mark(_a: int, _b: int) -> void:
		queue_redraw()

	func add_ghost(t: float, midi: int, spelled: String) -> void:
		var spot := Engraver.place(midi, spelled)
		var h: int = _hands[0]
		if _hands.size() == 2:
			h = 0 if midi >= Arranger.MIDDLE_C else 1
			var near := 99
			for n in _notes:  # it was meant for the hand that is closest
				if absf(n.t - t) < NEARBY and absi(n.m - midi) < near:
					near = absi(n.m - midi)
					h = n.h
		var shift := 0
		for c in _music.chords:
			if c.h == h and absf(c.t - t) < 0.05:
				shift = c.shift
		if ghosts.any(func(g): return g.t == t and g.p == spot[0] + shift and g.name == spelled):
			return
		ghosts.append({"t": t, "h": h, "p": spot[0] + shift, "mark": spot[1], "name": spelled})
		queue_redraw()

	func _color(i: int, h: int) -> Color:
		match _notes[i].state:
			Judge.HIT:
				return SLIP if _notes[i].has("slip") else RIGHT
			Judge.MISSED:
				return BAD
			Reading.OUT:
				return Color(App.INK, 0.45)
		return super(i, h)

	func _draw() -> void:
		super()
		var r := page.reading
		if r == null:
			return
		for i in range(first, last + 1):
			var hidden: bool = page.hide_known and r.is_by_heart(i)
			if hidden:
				_cover(i)
			_say_result(i, r)
			if i == here:
				if hidden:
					draw_rect(Rect2(_left(i), ROOM, _until(i) - _left(i), size.y - ROOM), Color(App.GOLD, 0.16))
				elif not r.is_over():
					_draw_place()
					_draw_fingers(r)
		var after := 0.0  # a name leaves room for the one before it and for the bar's number
		for c in page.chords:
			if c.t >= now - 0.01 and c.t < _end - 0.01:
				for i in _music.bars.size():
					if absf(_music.bars[i].t - c.t) < 0.05:
						after = maxf(after, _left(first + i) + 7 + App.body.get_string_size(str(_music.bars[i].n), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x)
				var x := maxf(_x(c.t), after)
				after = x + App.body_bold.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 6
				draw_string(App.body_bold, Vector2(x, 14), c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, App.FELT)
		var aside := {}
		for g in ghosts:
			var n: int = aside.get(g.t, 0)
			aside[g.t] = n + 1
			_draw_ghost(g, n)

	func _until(i: int) -> float:
		return _right() if i == last else _left(i + 1)

	func _draw_place() -> void:
		var x := _x(page.now)
		draw_rect(Rect2(x - _space * 0.6, ROOM, _space * 2.4, size.y - ROOM), Color(App.GOLD, 0.32))

	## Which finger takes each note that comes next, left of the note.
	func _draw_fingers(r: Reading) -> void:
		var coming := {}
		for n in r.due():
			if n.has("f"):
				coming[n] = n.f
		if coming.is_empty():
			return
		for c in _music.chords:
			if absf(c.t - r.judge.next_time()) > Judge.TOGETHER or c.h not in _hands:
				continue
			var marks: int = c.heads.filter(func(g): return g.mark != 9).size()
			for g in c.heads:
				if coming.has(_notes[g.i]) and not g.has("from"):
					draw_string(App.body_bold, Vector2(_x(c.t) - _space * (1.5 + 1.1 * mini(marks, 3)), _y(c.h, g.p) + 4), str(_notes[g.i].f), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, App.HAND_COLORS[c.h])

	## An empty bar, to play without seeing it.
	func _cover(i: int) -> void:
		var box := Rect2(_left(i) + 1, ROOM, _until(i) - _left(i) - 2, size.y - ROOM)
		draw_rect(box, Color("f1efe6"))
		for h in _hands:
			for k in 5:
				var y := roundf(_y(h, Engraver.MIDDLE[h] - 4 + k * 2))
				draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(LINE, 0.4), 1.0)
		draw_string(App.body, Vector2(box.position.x, box.get_center().y + 5), "by heart", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 15, App.SOFT)

	## At the end of a bar stands how it went.
	func _say_result(i: int, r: Reading) -> void:
		var bar: Dictionary = r.bars[i]
		if i < r.from or i > r.to or bar.of == 0 or (bar.left > 0 and bar.wrong == 0):
			return
		var at := Vector2(_until(i) - 13, size.y - 10)
		if bar.wrong:
			draw_circle(at, 8, BAD, true, -1.0, true)
			draw_string(App.body_bold, at + Vector2(-8, 4), str(bar.wrong) if bar.wrong < 10 else "9+", HORIZONTAL_ALIGNMENT_CENTER, 16, 11, Color.WHITE)
		else:
			draw_circle(at, 8, RIGHT, true, -1.0, true)
			draw_polyline(PackedVector2Array([at + Vector2(-4, 0), at + Vector2(-1, 3), at + Vector2(4, -3)]), Color.WHITE, 2.0, true)

	func _draw_ghost(g: Dictionary, n: int) -> void:
		var x := _x(g.t) + _space * (2.6 + 2.8 * n)
		var y := clampf(_y(g.h, g.p), ROOM + _space, size.y - _space)
		if y == _y(g.h, g.p):
			_ledgers(g.h, g.p, x, _space * 1.18)
		_glyph(HEADS[2], x, y, BAD)
		draw_string(App.body_bold, Vector2(x + _space * 1.35, y + 5), g.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, BAD)
