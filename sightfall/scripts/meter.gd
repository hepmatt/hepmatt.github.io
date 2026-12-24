class_name Meter
extends Control
## The running score at the side: notes hit in percent, the streak, how far it
## is to the next multiplier, and under that who is listening.

const WIDE := 168.0
const RING := 52.0
const CROWD := 78  # height of the part about the audience

var judge: Judge
var audience: Audience  # nobody listens to a scale or a run without a score

var _rate := 1.0
var _pulse := 0.0
var _streak := 0
var _clock := 0.0


func _init(rules: Judge, listeners: Audience = null) -> void:
	judge = rules
	audience = listeners
	custom_minimum_size = Vector2(WIDE, (268 if not rules.wait else 206) + (CROWD if listeners else 0))
	size = custom_minimum_size
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_clock += delta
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
	if audience:
		_draw_audience(size.y - CROWD)
	if judge.wait:
		return
	# Fifteen notes in a row raise the multiplier, one bead for each three.
	var into := 5 if judge.multiplier() == 4 else judge.streak % 15 / 3
	for i in 5:
		draw_circle(Vector2(22 + i * 15, y + 45), 4.5, App.GOLD if i < into else Color(1, 1, 1, 0.14), true, -1.0, true)
	draw_string(App.body_bold, Vector2(WIDE - 62, y + 52), "x%d" % judge.multiplier(), HORIZONTAL_ALIGNMENT_RIGHT, 44, 22, App.GOLD)


func _draw_audience(y: float) -> void:
	draw_line(Vector2(20, y), Vector2(WIDE - 20, y), Color(1, 1, 1, 0.12))
	var many := Scores.points(audience.here())
	var full: bool = audience.venue.has("seats") and audience.here() >= audience.venue.goal
	_line(many, y + 36, 28, App.GOLD if full else App.IVORY, App.body_bold)
	if audience.venue.has("live"):
		var wide := App.body_bold.get_string_size(many, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		draw_circle(Vector2(WIDE / 2 - wide / 2 - 16, y + 26), 5.0, Color("ff3b30", 0.65 + 0.35 * sin(_clock * 3.0)), true, -1.0, true)
	_line("sold out" if full else audience.venue.word, y + 57, 15, App.GOLD if full else App.DIM, App.body)


func _line(text: String, y: float, px: int, color: Color, font: Font) -> void:
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, WIDE, px, color)
