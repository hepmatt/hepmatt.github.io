class_name Meter
extends Control
## The running score at the side: notes hit in percent, the streak, and how
## far it is to the next multiplier.

const WIDE := 168.0
const RING := 52.0

var judge: Judge

var _rate := 1.0
var _pulse := 0.0
var _streak := 0


func _init(rules: Judge) -> void:
	judge = rules
	custom_minimum_size = Vector2(WIDE, 268 if not rules.wait else 206)
	size = custom_minimum_size
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_rate = lerpf(_rate, judge.hit_rate(), 1.0 - exp(-delta * 6.0))
	if judge.streak != _streak:
		_pulse = 1.0 if judge.streak > _streak else 0.0
		_streak = judge.streak
	_pulse = maxf(0.0, _pulse - delta * 4.0)
	queue_redraw()


func _draw() -> void:
	draw_style_box(App.glass(), Rect2(Vector2.ZERO, size))
	var middle := Vector2(WIDE / 2, 18 + RING)
	var tone := Color("e8553c").lerp(App.GOLD, clampf((_rate - 0.4) / 0.35, 0, 1)).lerp(Color("5fd39a"), clampf((_rate - 0.8) / 0.18, 0, 1))
	draw_arc(middle, RING - 5, 0, TAU, 48, Color(1, 1, 1, 0.10), 8.0, true)
	if _rate > 0.005:
		draw_arc(middle, RING - 5, -PI / 2, -PI / 2 + TAU * _rate, 48, tone, 8.0, true)
	_line("%d%%" % roundi(_rate * 100), middle.y + 9, 28, App.IVORY, App.body_bold)
	_line("notes hit", middle.y + RING + 20, 15, App.DIM, App.body)
	var y := middle.y + RING + 66
	_line(str(judge.streak), y, 38 + roundi(5 * _pulse), App.IVORY.lerp(App.GOLD, _pulse), App.display)
	_line("in a row", y + 20, 15, App.DIM, App.body)
	if judge.wait:
		return
	# Fifteen notes in a row raise the multiplier, one bead for each three.
	var into := 5 if judge.multiplier() == 4 else judge.streak % 15 / 3
	for i in 5:
		draw_circle(Vector2(22 + i * 15, y + 45), 4.5, App.GOLD if i < into else Color(1, 1, 1, 0.14), true, -1.0, true)
	draw_string(App.body_bold, Vector2(WIDE - 62, y + 52), "x%d" % judge.multiplier(), HORIZONTAL_ALIGNMENT_RIGHT, 44, 22, App.GOLD)


func _line(text: String, y: float, px: int, color: Color, font: Font) -> void:
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, WIDE, px, color)
