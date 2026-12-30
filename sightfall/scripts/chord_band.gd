class_name ChordBand
extends Control
## The chords under the written music: each one from where it begins to where it
## ends, by name and with its notes. They cross the line together with the notes
## above. On the left are the keys of the one that is on now. Where the letters
## are hidden, only the names are left, to test yourself.

const TALL := 50.0
const WHITE := 13.0  # width of a white key
const LINE := 2.0 * 8 + WHITE * 7 + 24  # leaves room for the keys

var now := 0.0

var _chords: Array
var _names: Array  # what each of the twelve keys is called in this song
var _strip: ScoreStrip
var _colorful := false
var _at := 0


func _init(chords: Array, names: Array, strip: ScoreStrip, colorful: bool) -> void:
	_chords = chords
	_names = names
	_strip = strip
	_colorful = colorful
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size.y = TALL


## The chord that is on, or the first one still to come.
func at() -> int:
	while _at + 1 < _chords.size() and _chords[_at + 1].t <= now + 0.02:
		_at += 1
	return _at


## The notes from the root upwards, as the keys are called.
func letters(chord: Dictionary) -> Array:
	return chord.tones.map(func(pc): return _names[pc])


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.05, 0.05, 0.92))
	var line := maxf(_strip.line() if _strip else 0.0, LINE)
	var speed: float = _strip.speed() if _strip else 100.0
	var on := at()
	for i in range(on, _chords.size()):
		var c: Dictionary = _chords[i]
		var from: float = line + (c.t - now) * speed
		var to: float = line + (minf(c.end, _chords[i + 1].t if i + 1 < _chords.size() else INF) - now) * speed
		if from > size.x:
			break
		_draw_chord(c, from, to, c.t <= now + 0.02 and c.end > now, line)
	draw_rect(Rect2(0, 0, line - 1, TALL), Color(0.055, 0.05, 0.05))
	var c: Dictionary = _chords[on]
	_draw_keys(c if c.t <= now + 0.02 and c.end > now and not App.settings.hide_letters else {})
	draw_line(Vector2(line, 0), Vector2(line, TALL), Color("c4441c"), 2.0)


func _draw_chord(c: Dictionary, from: float, to: float, on: bool, line: float) -> void:
	var box := Rect2(from + 1, 4, maxf(to - from - 4, 6), TALL - 8)
	draw_rect(box, Color(App.GOLD, 0.20) if on else Color(1, 1, 1, 0.055))
	draw_rect(Rect2(box.position, Vector2(3, box.size.y)), App.GOLD if on else Color(App.GOLD, 0.45))
	var tone := App.GOLD if on else App.IVORY
	var wide := App.body_bold.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	# A name stays in sight for as long as its chord is on, until the next one pushes it out.
	var left := maxf(from + 11, minf(line + 11, to - wide - 6))
	draw_string(App.body_bold, Vector2(left, 24), c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(tone, 0.75 if c.bare else 1.0))
	if App.settings.hide_letters:
		return
	var x := left
	for pc in c.tones:
		var w := App.body.get_string_size(_names[pc], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		if x + w > to - 4 and x + w > left + wide:
			break
		draw_string(App.body, Vector2(x, 41), _names[pc], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _tone(pc) if _colorful else App.DIM)
		x += w + 8


## One octave of keys from C, with those of the chord lit.
func _draw_keys(c: Dictionary) -> void:
	var tones: Array = c.get("tones", [])
	var from := Vector2(8, 5)
	var tall := TALL - 10
	var i := 0
	for pc in [0, 2, 4, 5, 7, 9, 11]:
		draw_rect(Rect2(from + Vector2(i * WHITE, 0), Vector2(WHITE - 1, tall)), _tone(pc) if pc in tones else Color("d8d3c8"))
		i += 1
	for black in [[1, 1], [3, 2], [6, 4], [8, 5], [10, 6]]:
		var box := Rect2(from + Vector2(black[1] * WHITE - 4.5, 0), Vector2(8, tall * 0.6))
		draw_rect(box.grow(1), Color("15120f"))
		draw_rect(box, _tone(black[0]) if black[0] in tones else Color("15120f"))


func _tone(pc: int) -> Color:
	return Stage.lane.letter_color(pc) if _colorful else App.GOLD
