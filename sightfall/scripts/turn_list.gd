class_name TurnList
extends Control
## How the last times around went, under the meter, while bars are practiced.

const LINES := 4
const WIDE := 168.0

var _shown: Array = []  # [number, result]


func _init() -> void:
	custom_minimum_size = Vector2(WIDE, 20 + LINES * 24)
	size = custom_minimum_size
	mouse_filter = MOUSE_FILTER_IGNORE


func show_turns(turns: Array) -> void:
	_shown.clear()
	for i in range(maxi(0, turns.size() - LINES), turns.size()):
		_shown.append([i + 1, turns[i]])
	queue_redraw()


static func words(r: Dictionary) -> String:
	if Section.is_clean(r):
		return "Clean"
	return "%d of %d" % [r.hit, r.of] + (", %d wrong" % r.wrong if r.wrong else "")


func _draw() -> void:
	if _shown.is_empty():
		return
	draw_style_box(App.glass(), Rect2(Vector2.ZERO, Vector2(WIDE, 20 + _shown.size() * 24)))
	for i in _shown.size():
		var y := 29 + i * 24
		var clean: bool = Section.is_clean(_shown[i][1])
		draw_string(App.body, Vector2(16, y), str(_shown[i][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, App.DIM)
		draw_string(App.body_bold, Vector2(38, y), words(_shown[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, App.GOLD if clean else App.IVORY)
