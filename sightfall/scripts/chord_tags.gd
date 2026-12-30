class_name ChordTags
extends Control
## The names of the chords beside the lane. Each one comes down with the notes
## it begins with, and is gone when they are played.

const FADE := 0.25  # seconds

var _chords: Array
var _first := 0
var _now := 0.0
var _view := 4.0  # how many seconds of music the lane shows


func _init(chords: Array) -> void:
	_chords = chords
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)


func show_from(first: int, now: float, view: float) -> void:
	_first = first
	_now = now
	_view = view
	queue_redraw()


func _draw() -> void:
	var last := -INF  # the top of the tag before
	for i in range(_first, _chords.size()):
		var c: Dictionary = _chords[i]
		var ahead: float = c.t - _now
		if ahead > _view * 0.92:
			break
		if ahead < -FADE:
			continue
		var at := Stage.beside_lane(maxf(ahead, 0.0) / _view)
		var px := clampi(roundi(at.z * 0.62 / 2.0) * 2, 12, 28)
		var tall := px * 1.3
		if last > -INF and at.y > last:
			continue  # They would lie on each other far away.
		last = at.y - tall
		var wide := App.body_bold.get_string_size(c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + px * 0.8
		var shown := clampf(1.0 + ahead / FADE, 0.0, 1.0) * clampf((_view * 0.92 - ahead) / (_view * 0.12), 0.0, 1.0)
		var box := Rect2(at.x + px * 0.5, at.y - tall, wide, tall)
		draw_line(Vector2(at.x, at.y), Vector2(box.end.x, at.y), Color(App.GOLD, shown), 2.0)
		draw_rect(box, Color(0.055, 0.05, 0.05, 0.85 * shown))
		draw_string(App.body_bold, box.position + Vector2(px * 0.4, px), c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(App.GOLD, shown * (0.8 if c.bare else 1.0)))
