class_name SheetPage
extends VBoxContainer
## The written music of a whole song in lines of a few bars, to choose some of
## them. One click takes a bar, the next one everything up to there, and a
## stretch can also be drawn with the button held.

signal chosen(from: int, to: int)

const EDGE := 14.0  # room at the right end of a line

var from := 0
var to := 0

var _anchor := 0
var _lines: Array = []


## notes and sheet as for the ScoreStrip.
func setup(notes: Array, sheet: Dictionary, hand: int, colorful: bool, wide: float, tall: float) -> void:
	for l in _lines:
		remove_child(l)
		l.queue_free()
	_lines.clear()
	var whole := ScoreStrip.new()
	whole.colorful = colorful
	whole.setup(notes, sheet, hand, tall)
	var count := _bars_in_line(notes, whole.written().bars, wide)
	for i in range(0, sheet.bars.size(), count):
		var line := _new_line()
		var last := mini(i + count, sheet.bars.size()) - 1
		var end := Arranger.seconds(sheet.tempo, sheet.bars[last][0] + sheet.bars[last][1])
		line.lay(whole, i, last, end, wide, count)
		add_child(line)
		_lines.append(line)
	whole.free()
	choose(from, to)


func _new_line() -> Line:
	return Line.new()


## Four, or fewer when the notes would stand too close.
func _bars_in_line(notes: Array, bars: Array, wide: float) -> int:
	var gaps := []
	for i in range(1, notes.size()):
		var gap: float = notes[i].t - notes[i - 1].t
		if gap > 0.03:
			gaps.append(gap)
	gaps.sort()
	if gaps.is_empty() or bars.size() < 2:
		return 4
	var each: float = bars[-1].t / (bars.size() - 1)
	return clampi(int((wide - 110) * gaps[gaps.size() / 8] / each / 15.0), 1, 4)


func choose(a: int, b: int) -> void:
	from = mini(a, b)
	to = maxi(a, b)
	for l in _lines:
		l.mark(from, to)


## The line that a bar is in.
func line_of(bar: int) -> Control:
	for l in _lines:
		if bar <= l.last:
			return l
	return null


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		var i := _bar_at(e.position)
		if i < 0:
			return
		if from == to and i != from or e.shift_pressed:
			choose(from if i > from else to, i)
		else:
			_anchor = i
			choose(i, i)
		chosen.emit(from, to)
		accept_event()
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var i := _bar_at(e.position)
		if i >= 0 and i != _anchor and (i != from or _anchor != to) and (i != to or _anchor != from):
			choose(_anchor, i)
			chosen.emit(from, to)


func _bar_at(p: Vector2) -> int:
	for l in _lines:
		if p.y >= l.position.y and p.y <= l.position.y + l.size.y:
			return l.bar_at(p.x)
	return -1


class Line:
	extends ScoreStrip
	## One line of the page. It draws like the strip over the lane, but stands still.

	var first := 0
	var last := 0
	var _end := 0.0
	var _marked := Vector2i(-1, -1)

	func lay(whole: ScoreStrip, a: int, b: int, end: float, wide: float, count: int) -> void:
		first = a
		last = b
		_end = end
		colorful = whole.colorful
		mouse_filter = MOUSE_FILTER_PASS
		take_from(whole)
		var bars: Array = _music.bars.slice(a, b + 1)
		now = bars[0].t
		var mine := func(e): return e.t > now - 0.01 and e.t < end - 0.01
		_music = {"bars": bars, "chords": _music.chords.filter(mine), "rests": _music.rests.filter(mine), "beams": _music.beams.filter(mine)}
		custom_minimum_size.x = wide
		_line = _front(bars[0]) + _space * 1.6 + 8
		# A short line at the end keeps the spacing of the others.
		_speed = (wide - _line - EDGE) / (end - now) * minf(1.0, float(b - a + 1) / count)

	func mark(a: int, b: int) -> void:
		var m := Vector2i(a, b)
		if m != _marked:
			_marked = m
			queue_redraw()

	func bar_at(x: float) -> int:
		for i in range(last, first, -1):
			if x >= _left(i):
				return i
		return first if x <= _right() else -1

	func _left(i: int) -> float:
		return _x(_music.bars[i - first].t) - roundf(_space * 1.6)

	func _right() -> float:
		return _x(_end) - roundf(_space * 1.6)

	func _process(_delta: float) -> void:
		pass

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), PAPER)
		var right := _right()
		var a := maxi(first, _marked.x)
		var b := mini(last, _marked.y)
		if a <= b:
			var x := _left(a)
			draw_rect(Rect2(x, 0, (right if b == last else _left(b + 1)) - x, size.y), Color(App.GOLD, 0.38))
		_draw_staves(0, right)
		for i in _music.bars.size():
			if i:
				_draw_bar(_music.bars[i])
		draw_string(App.body, Vector2(_left(first) + 3, 12), str(_music.bars[0].n), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, App.SOFT)
		draw_line(Vector2(right, _y(_hands[0], Engraver.MIDDLE[_hands[0]] + 4)), Vector2(right, _y(_hands[-1], Engraver.MIDDLE[_hands[-1]] - 4)), LINE, 1.5)
		for r in _music.rests:
			if r.h in _hands:
				_draw_rest(r)
		for c in _music.chords:
			_draw_chord(c)
		for g in _music.beams:
			_draw_beam(g)
		_draw_front(_music.bars[0], _front(_music.bars[0]))
