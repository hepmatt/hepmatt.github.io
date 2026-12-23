class_name RankBar
extends Control
## The rank, and how far it is to the next one.

signal reached  # a new rank, while the bar fills

const BAR := 9.0
const FILL := 1.8  # seconds

var _points := 0.0
var _gained := ""
var _new := false


func _init(points: int) -> void:
	_points = points
	custom_minimum_size.y = 38


## Fills the bar by what a run was worth.
func gain(points: int, full: bool) -> void:
	_gained = "+" + Scores.points(points) + ("" if full else " for a replay")
	var tween := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.4)
	tween.tween_method(_move, _points, _points + points, FILL)


func _move(points: float) -> void:
	if Scores.step(points) > Scores.step(_points):
		if not _new:
			reached.emit()
		_new = true
	_points = points
	queue_redraw()


func _draw() -> void:
	var at := Scores.step(_points)
	var last := at == Scores.STEPS.size() - 1
	var low: int = Scores.STEPS[at]
	var high: int = Scores.STEPS[-1 if last else at + 1]
	var done := 1.0 if last else (_points - low) / (high - low)
	var points := Scores.points(floori(_points))
	draw_string(App.body_bold, Vector2(0, 18), ("New rank: " if _new else "") + Scores.rank(at), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, App.GOLD)
	var text := points + " points" if last else "%s of %s" % [points, Scores.points(high)]
	var wide := App.body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	draw_string(App.body, Vector2(size.x - wide, 18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, App.DIM)
	if _gained:
		draw_string(App.body_bold, Vector2(size.x - wide - 14 - App.body_bold.get_string_size(_gained, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, 18), _gained, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, App.IVORY)
	var y := size.y - BAR
	draw_style_box(App.box(Color(1, 1, 1, 0.13), Color.TRANSPARENT, 0, 0), Rect2(0, y, size.x, BAR))
	if done * size.x >= 1.0:
		draw_style_box(App.box(App.GOLD, Color.TRANSPARENT, 0, 0), Rect2(0, y, done * size.x, BAR))
