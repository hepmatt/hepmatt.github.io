class_name ScoreStrip
extends Control
## The written music across the top of the playing screen. It moves with the
## falling notes: what crosses the line is what lands on the keys.

const LINE := Color("7d867e")
const PAPER := Color("fbfbf8")
const HEADS := [0xE0A2, 0xE0A3, 0xE0A4]
const HEAD_W := [1.69, 1.18, 1.18]
const MARKS := {-2: 0xE264, -1: 0xE260, 0: 0xE261, 1: 0xE262, 2: 0xE263}
const RESTS := {4.0: 0xE4E3, 2.0: 0xE4E4, 1.0: 0xE4E5, 0.5: 0xE4E6, 0.25: 0xE4E7}
const KEY_ROWS := {1: [10, 7, 11, 8, 5, 9, 6], -1: [6, 9, 5, 8, 4, 7, 3]}

var now := 0.0
var colorful := false  # played notes take the color of their letter
var line_from := 0.0  # how far from the left the line is at least

var _music := {}
var _notes: Array = []
var _hands: Array = []
var _space := 8.0  # between two staff lines
var _middle_c := [0.0, 0.0]  # where C4 would be drawn, for each staff
var _speed := 100.0  # pixels a second
var _line := 200.0
var _font: Font = preload("res://fonts/Bravura.otf")
var _bar := 0


## notes are the judge's, so that a note takes its colour when it is played.
func setup(notes: Array, sheet: Dictionary, hand: int, room: float) -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_notes = notes
	_music = Engraver.write(notes, sheet)
	_hands = [0, 1] if hand == 2 else [hand]
	var gaps := []
	for i in range(1, notes.size()):
		var gap: float = notes[i].t - notes[i - 1].t
		if gap > 0.03:
			gaps.append(gap)
	gaps.sort()
	_speed = clampf(34.0 / (gaps[gaps.size() / 8] if gaps else 1.0), 70, 240)
	_fit(room)


## Where the notes cross into the past, and how many pixels a second is wide.
func line() -> float:
	return _line


func speed() -> float:
	return _speed


func written() -> Dictionary:
	return _music


## Shares what another strip has worked out.
func take_from(other: ScoreStrip) -> void:
	_music = other._music
	_notes = other._notes
	_hands = other._hands
	_space = other._space
	_middle_c = other._middle_c
	custom_minimum_size.y = other.custom_minimum_size.y
	clip_contents = true


## Sets the size so that the highest and lowest notes both have room.
func _fit(room: float) -> void:
	var top := [12, 0]
	var low := [0, -12]
	for c in _music.chords:
		var up: int = c.heads[-1].p + (7 if c.stem > 0 else 1)
		var down: int = c.heads[0].p - (7 if c.stem < 0 else 1)
		top[c.h] = maxi(top[c.h], up + (4 if c.shift < 0 else 0))
		low[c.h] = mini(low[c.h], down - (4 if c.shift > 0 else 0))
	top[_hands[0]] += 2  # bar numbers
	var rows: int = top[_hands[0]] - low[_hands[-1]]
	if _hands.size() == 2:
		# Middle C sits on its own line for each staff, so the gap is free to grow.
		rows = top[0] - low[0] + top[1] - low[1]
	_space = clampf(room / (rows / 2.0 + 1), 5.0, 8.5)
	var y := _space * 0.5
	for h in _hands:
		_middle_c[h] = y + top[h] * _space / 2
		y += (top[h] - low[h]) * _space / 2
	custom_minimum_size.y = roundf(minf(y + _space * 0.5, room))
	size.y = custom_minimum_size.y


func _process(_delta: float) -> void:
	queue_redraw()


func _x(t: float) -> float:
	return roundf(_line + (t - now) * _speed)


func _y(h: int, p: float) -> float:
	return _middle_c[h] - p * _space / 2


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	while _bar + 1 < _music.bars.size() and _music.bars[_bar + 1].t <= now + 0.01:
		_bar += 1
	if _music.bars.is_empty():
		return
	var lead: Dictionary = _music.bars[_bar]
	var edge := _front(lead)
	_line = maxf(edge + 56, line_from)
	_draw_staves(0, size.x)
	draw_rect(Rect2(_line - 9, 0, 18, size.y), Color(App.FELT, 0.10))
	var from := now - (_line - edge) / _speed - 1.0
	var to := now + (size.x - _line) / _speed + 1.0
	for b in _music.bars:
		if b.t > from and b.t < to:
			_draw_bar(b)
	for r in _music.rests:
		if r.t > from and r.t < to and r.h in _hands:
			_draw_rest(r)
	for c in _music.chords:
		if c.end > from and c.t < to:
			_draw_chord(c)
	for b in _music.beams:
		if b.end > from and b.t < to:
			_draw_beam(b)
	_draw_front(lead, edge)
	draw_line(Vector2(_line, 0), Vector2(_line, size.y), Color("c4441c"), 2.0)
	draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), Color(App.INK, 0.35), 1.0)


func _draw_staves(from: float, to: float) -> void:
	for h in _hands:
		for i in 5:
			var y := roundf(_y(h, Engraver.MIDDLE[h] - 4 + i * 2))
			draw_line(Vector2(from, y), Vector2(to, y), LINE, 1.0)


## How much room clef, key and time take.
func _front(bar: Dictionary) -> float:
	return _space * (4.2 + absi(bar.fifths) * 1.0 + 2.6)


## Clef, key and time stay put on the left, over the notes that have gone by.
func _draw_front(bar: Dictionary, edge: float) -> void:
	draw_rect(Rect2(0, 0, edge, size.y), PAPER)
	for h in _hands:
		for i in 5:
			var y := roundf(_y(h, Engraver.MIDDLE[h] - 4 + i * 2))
			draw_line(Vector2(0, y), Vector2(edge, y), LINE, 1.0)
		_glyph(0xE050 if h == 0 else 0xE062, _space * 0.7, _y(h, 4 if h == 0 else -4), App.INK)
		var x := _space * 4.0
		var kind := signi(bar.fifths)
		for i in absi(bar.fifths):
			_glyph(MARKS[kind], x, _y(h, KEY_ROWS[kind][i] - (14 if h == 1 else 0)), App.INK)
			x += _space
		for i in 2:
			var digits := str(bar.time[i])
			var left := x + _space * (0.4 if digits.length() == 1 else -0.2)
			for d in digits:
				_glyph(0xE080 + int(d), left, _y(h, Engraver.MIDDLE[h] + (2 if i == 0 else -2)), App.INK)
				left += _space * 1.5


func _draw_bar(b: Dictionary) -> void:
	var x := _x(b.t) - roundf(_space * 1.6)
	draw_line(Vector2(x, _y(_hands[0], Engraver.MIDDLE[_hands[0]] + 4)), Vector2(x, _y(_hands[-1], Engraver.MIDDLE[_hands[-1]] - 4)), LINE, 1.5)
	if b.n:
		draw_string(App.body, Vector2(x + 3, 12), str(b.n), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, App.SOFT)


func _draw_rest(r: Dictionary) -> void:
	var kind := 0.25
	for d in RESTS:
		if absf(r.d - d) < d * 0.3:
			kind = d
			break
	_glyph(RESTS[kind], _x(r.t), _y(r.h, r.p), App.INK)


func _draw_chord(c: Dictionary) -> void:
	if c.h not in _hands:
		return
	var x := _x(c.t)
	var wide: float = HEAD_W[c.head] * _space
	var last := -99
	var aside := false
	var marks := 0
	var order: Array = c.heads.duplicate()
	if c.stem < 0:
		order.reverse()
	for n in order:
		# Neighbours a step apart sit on either side of the stem.
		aside = absi(n.p - last) == 1 and not aside
		last = n.p
		var left: float = x + (wide * c.stem if aside else 0.0)
		var color := _color(n.i, c.h)
		_ledgers(c.h, n.p, left, wide)
		_glyph(HEADS[c.head], left, _y(c.h, n.p), color)
		if n.mark != 9:
			_glyph(MARKS[clampi(n.mark, -2, 2)], x - _space * (1.15 + 1.05 * (marks % 3)), _y(c.h, n.p), color)
			marks += 1
		if c.dot:
			_glyph(0xE1E7, x + wide + _space * 0.45, _y(c.h, n.p + (1 if n.p % 2 == 0 else 0)), color)
		if n.tie:
			_draw_tie(x + wide * 0.8, _x(c.end) + wide * 0.2, _y(c.h, n.p), 1 if c.stem > 0 else -1)
	var first := _color(c.heads[0].i, c.h)
	if c.head > 0 and not c.beam:
		var tip := _tip(c)
		_draw_stem(c, x, tip, first)
		if c.flags:
			_glyph(0xE240 + (c.flags - 1) * 2 + (0 if c.stem > 0 else 1), _stem_x(c, x), tip, first)
	if c.three and not c.beam:
		_three(x + wide / 2, _tip(c) - _space * 0.6 * c.stem)
	if c.shift:
		var y := _y(c.h, Engraver.MIDDLE[c.h] + (4 if c.shift < 0 else -4)) + (-1 if c.shift < 0 else 1) * _space * 2.3
		y = minf(y, _y(c.h, c.heads[-1].p) - _space * 1.4 - (_space * 3.5 if c.stem > 0 else 0.0)) if c.shift < 0 else maxf(y, _y(c.h, c.heads[0].p) + _space * 2 + (_space * 3.5 if c.stem < 0 else 0.0))
		draw_string(App.body, Vector2(x, y), ("8" if absi(c.shift) == 7 else "15") + ("va" if c.shift < 0 else "vb"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, App.SOFT)


## Waiting notes are ink. Played ones take the colour of the hand.
func _color(i: int, h: int) -> Color:
	match _notes[i].state:
		Judge.HIT:
			return Stage.lane.color_of(_notes[i]).darkened(0.35) if colorful else App.HAND_COLORS[h]
		Judge.MISSED:
			return Color("c9a0a0")
	return App.INK


func _ledgers(h: int, p: int, x: float, wide: float) -> void:
	var top: int = Engraver.MIDDLE[h] + 6
	var low: int = Engraver.MIDDLE[h] - 6
	for row in range(top, p + 1, 2) + range(low, p - 1, -2):
		var y := roundf(_y(h, row))
		draw_line(Vector2(x - _space * 0.4, y), Vector2(x + wide + _space * 0.4, y), LINE, 1.0)


func _stem_x(c: Dictionary, x: float) -> float:
	return x + (HEAD_W[c.head] * _space - 0.75 if c.stem > 0 else 0.75)


## End of a stem that has no beam: an octave long, and never short of the middle.
func _tip(c: Dictionary) -> float:
	var middle: int = Engraver.MIDDLE[c.h]
	if c.stem > 0:
		return _y(c.h, maxi(c.heads[-1].p + 7, middle) if c.free else c.heads[-1].p + 6)
	return _y(c.h, mini(c.heads[0].p - 7, middle) if c.free else c.heads[0].p - 6)


func _draw_stem(c: Dictionary, x: float, tip: float, color: Color) -> void:
	var foot: float = _y(c.h, c.heads[0].p if c.stem > 0 else c.heads[-1].p) - _space * 0.17 * c.stem
	var at := _stem_x(c, x)
	draw_line(Vector2(at, foot), Vector2(at, tip), color, 1.5)


func _draw_beam(b: Dictionary) -> void:
	var groups: Array = b.groups
	if groups[0].h not in _hands:
		return
	var up: int = groups[0].stem
	var a := _stem_x(groups[0], _x(groups[0].t))
	var z := _stem_x(groups[-1], _x(groups[-1].t))
	var ya := _tip(groups[0])
	var lean := clampf((_tip(groups[-1]) - ya), -_space, _space) / maxf(z - a, 1.0)
	# Move the beam out until every stem keeps a fair length.
	var push := 0.0
	for g in groups:
		var most: float = (2.6 + 0.8 * (g.flags - 1)) * _space
		var head := _y(g.h, g.heads[-1].p if up > 0 else g.heads[0].p)
		var at := ya + lean * (_stem_x(g, _x(g.t)) - a)
		push = maxf(push, most - (head - at) * up)
	ya -= push * up
	var thick := _space * 0.5
	for i in groups.size():
		var g: Dictionary = groups[i]
		var x := _stem_x(g, _x(g.t))
		var color := _color(g.heads[0].i, g.h)
		_draw_stem(g, _x(g.t), ya + lean * (x - a), color)
		for f in int(g.flags):
			var drop := f * _space * 0.75 * up
			var to := x
			if i + 1 < groups.size() and groups[i + 1].flags > f:
				to = _stem_x(groups[i + 1], _x(groups[i + 1].t))
			elif i > 0 and groups[i - 1].flags > f:
				continue
			else:
				to = x + _space * (1.1 if i == 0 else -1.1)
			var p := Vector2(x, ya + lean * (x - a) + drop)
			var q := Vector2(to, ya + lean * (to - a) + drop)
			if absf(p.x - q.x) > 0.5:
				draw_colored_polygon(PackedVector2Array([p, q, q + Vector2(0, thick * up), p + Vector2(0, thick * up)]), color)
	if groups.all(func(g): return g.three):
		_three((a + z) / 2, ya + lean * (z - a) / 2 - _space * 0.6 * up)


func _three(x: float, y: float) -> void:
	draw_string(App.body_bold, Vector2(x - 10, y + 4), "3", HORIZONTAL_ALIGNMENT_CENTER, 20, 11, App.INK)


func _draw_tie(a: float, z: float, y: float, side: int) -> void:
	var points := PackedVector2Array()
	for i in 9:
		var u := i / 8.0
		points.append(Vector2(lerpf(a, z, u), y + side * _space * (0.55 + 2.2 * u * (1 - u))))
	draw_polyline(points, App.INK, 1.5, true)


func _glyph(code: int, x: float, y: float, color: Color) -> void:
	draw_char(_font, Vector2(x, y), String.chr(code), roundi(_space * 4), color)
