class_name ReportView
extends Control
## Draws a Report: the ring, the song from start to end, timing and notes.

const RED := Color("e8553c")
const GREEN := Color("5fd39a")

var r := {}
var _grown := 0.0


func _init(report: Dictionary) -> void:
	r = report
	custom_minimum_size = Vector2(820, 372)
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if _grown < 1.0:
		_grown = minf(1.0, _grown + delta * 1.3)
		queue_redraw()


func _tone(good: float) -> Color:
	return RED.lerp(App.GOLD, clampf((good - 0.35) / 0.35, 0, 1)).lerp(GREEN, clampf((good - 0.75) / 0.2, 0, 1))


func _draw() -> void:
	var ease_ := 1.0 - pow(1.0 - _grown, 3.0)
	_ring(ease_)
	_facts()
	_song(Rect2(0, 176, 820, 84), ease_)
	_times(Rect2(0, 306, 380, 44), ease_)
	_notes(440, 286)


func _ring(ease_: float) -> void:
	var at := Vector2(74, 74)
	draw_arc(at, 62, 0, TAU, 64, Color(1, 1, 1, 0.10), 12.0, true)
	if r.accuracy > 0.005:
		draw_arc(at, 62, -PI / 2, -PI / 2 + TAU * r.accuracy * ease_, 64, _tone(r.accuracy), 12.0, true)
	_text("%d%%" % roundi(r.accuracy * 100 * ease_), Vector2(12, 84), 34, App.IVORY, App.body_bold, 124, HORIZONTAL_ALIGNMENT_CENTER)
	_text("accuracy", Vector2(12, 104), 14, App.DIM, App.body, 124, HORIZONTAL_ALIGNMENT_CENTER)


func _facts() -> void:
	var cells := [["%d of %d" % [r.hits, r.notes], "notes hit"], [str(r.streak), "best streak"], [str(r.wrong), "extra key" if r.wrong == 1 else "extra keys"]]
	if not r.waited:
		cells.append([Scores.points(r.score), "points"])
	for i in cells.size():
		var x := 180 + i * 162
		_text(cells[i][0], Vector2(x, 42), 28, App.IVORY, App.body_bold)
		_text(cells[i][1], Vector2(x, 64), 15, App.DIM)
	var line := ""
	if not r.waited:
		line = "Perfect %d, good %d, OK %d, missed %d" % [r.counts[0], r.counts[1], r.counts[2], r.misses]
	if r.hands[0] >= 0 and r.hands[1] >= 0 and not r.waited:
		line += ".  Right hand %d%%, left hand %d%%" % [roundi(r.hands[0] * 100), roundi(r.hands[1] * 100)]
	_text(line, Vector2(180, 106), 17, App.IVORY)
	if r.lost:
		var open := 100 - roundi(r.accuracy * 100)
		var why := "The other %d%% went to %s" % [open, r.lost[0][0]] if r.lost.size() == 1 else "The other %d%%: %s" % [open, ", ".join(r.lost.map(func(p): return "%s %d%%" % p))]
		_text(why, Vector2(180, 132), 17, App.DIM)


func _song(area: Rect2, ease_: float) -> void:
	_text("From start to end, by bar", area.position - Vector2(0, 12), 15, App.DIM)
	var count: int = r.parts.size()
	if count == 0:
		return
	var step := area.size.x / count
	for i in count:
		var p: Dictionary = r.parts[i]
		var tall := maxf(3.0, (area.size.y - 20) * p.good * ease_)
		var x := area.position.x + i * step
		draw_rect(Rect2(x, area.position.y, step - 5, area.size.y - 20), Color(1, 1, 1, 0.05))
		draw_rect(Rect2(x, area.position.y + area.size.y - 20 - tall, step - 5, tall), _tone(p.good))
		_text(str(p.from), Vector2(x, area.end.y - 3), 13, App.DIM, App.body, step - 5, HORIZONTAL_ALIGNMENT_CENTER)


func _times(area: Rect2, ease_: float) -> void:
	_text("Timing", area.position - Vector2(0, 14), 15, App.DIM)
	if r.waited or r.timing.count == 0:
		_text("Not measured while the game waits for you." if r.waited else "No notes hit, so nothing to measure.", area.position + Vector2(0, 18), 16, App.IVORY)
		return
	var most: int = r.timing.bins.max()
	var step := area.size.x / 17
	for i in 17:
		var tall := maxf(1.5, area.size.y * r.timing.bins[i] / most * ease_)
		var tone := GREEN if absi(i - 8) <= 2 else (App.GOLD if absi(i - 8) <= 5 else RED)
		draw_rect(Rect2(area.position.x + i * step, area.end.y - tall, step - 4, tall), tone)
	_text("early", Vector2(0, area.end.y + 18), 13, App.DIM)
	_text("on time", Vector2(0, area.end.y + 18), 13, App.DIM, App.body, area.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_text("late", Vector2(0, area.end.y + 18), 13, App.DIM, App.body, area.size.x, HORIZONTAL_ALIGNMENT_RIGHT)
	var ms := roundi(r.timing.mean)
	_text("on the beat" if absi(ms) < 8 else "%d ms %s on average" % [absi(ms), "late" if ms > 0 else "early"], area.position - Vector2(0, 14), 15, App.IVORY, App.body, area.size.x, HORIZONTAL_ALIGNMENT_RIGHT)


func _notes(x: float, y: float) -> void:
	_text("Notes to work on", Vector2(x, y + 6), 15, App.DIM)
	if r.letters.is_empty():
		_text("None missed.", Vector2(x, y + 38), 17, App.IVORY)
	for i in r.letters.size():
		var e: Dictionary = r.letters[i]
		var row: float = y + 34 + i * 27
		_text(e.name, Vector2(x, row), 20, App.GOLD, App.body_bold)
		_text("missed %d of %d%s" % [e.missed, e.of, ", you pressed %s" % e.instead if e.instead else ""], Vector2(x + maxf(44, App.body_bold.get_string_size(e.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 10), row), 17, App.IVORY)


func _text(text: String, at: Vector2, px: int, color: Color, font: Font = App.body, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font, at, text, align, width, px, color)
