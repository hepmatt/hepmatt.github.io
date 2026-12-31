class_name KeyStrip
extends Control
## The player's keyboard along the bottom of the page: the keys that are down,
## right or wrong, and the ones to press when help is wanted, with their fingers.

const WHITE_KEY := Color("dcd8cd")
const BLACK_KEY := Color("17140f")

var down := {}  # midi -> color
var due := {}  # midi -> note, to be shown

var _low := 21
var _high := 108
var _names: Array = []


func setup(low: int, high: int, names: Array) -> void:
	_low = low
	_high = high
	_names = names
	mouse_filter = MOUSE_FILTER_IGNORE
	queue_redraw()


func show_keys(pressed: Dictionary, asked: Dictionary) -> void:
	if pressed != down or asked.keys() != due.keys():
		down = pressed.duplicate()
		due = asked
		queue_redraw()


## Where a key lies: left edge and width.
func place(midi: int) -> Vector2:
	var whites := 0
	for m in range(_low, midi):
		whites += int(not Theory.is_black(m))
	var all := whites
	for m in range(midi, _high + 1):
		all += int(not Theory.is_black(m))
	var wide := size.x / all
	return Vector2(whites * wide - wide * 0.3, wide * 0.6) if Theory.is_black(midi) else Vector2(whites * wide, wide)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BLACK_KEY)
	for black in [false, true]:
		for m in range(_low, _high + 1):
			if Theory.is_black(m) != black:
				continue
			var at := place(m)
			var tall := size.y * (0.6 if black else 1.0)
			var tone: Color = BLACK_KEY if black else Lane.MIDDLE_C_KEY if m == Arranger.MIDDLE_C else WHITE_KEY
			if due.has(m):
				tone = App.PILL_COLORS[due[m].h]
			if down.has(m):
				tone = down[m]
			var box := Rect2(at.x + 0.5, 0, at.y - 1, tall)
			if black:
				draw_rect(box.grow(1), BLACK_KEY)
			draw_rect(box, tone)
			if due.has(m) or down.has(m):
				draw_string(App.body_bold, Vector2(at.x - 6, tall - 7), _names[m % 12], HORIZONTAL_ALIGNMENT_CENTER, at.y + 12, 13, App.INK if due.has(m) and not down.has(m) else Color.WHITE)
			if due.has(m) and due[m].has("f"):
				draw_string(App.body_bold, Vector2(at.x - 6, tall - 23), str(due[m].f), HORIZONTAL_ALIGNMENT_CENTER, at.y + 12, 13, App.INK)
