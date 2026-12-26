class_name Reactions
extends Control
## What the viewers of the stream send while they watch. Hearts and thumbs up
## rise at the side when it goes well, tears and thumbs down when several notes
## in a row are missed, and at the end everybody has one last word. Three
## viewers send something now and then, thousands never stop.

enum {HEART, UP, SMILE, CLAP, DOWN, CRY, MAD}
## What is sent, and how often each. One more of a kind makes it more likely.
const GOOD := [HEART, HEART, HEART, UP, UP]
const SAD := [CRY, CRY, DOWN]
const LAST := [[CLAP, CLAP, SMILE, SMILE, HEART, HEART, UP], [CLAP], [MAD, MAD, DOWN]]  # by Audience's verdict
## What the last words sound like. The friendly ones that have a note take one
## of five that go together, in the key of the song.
const SOUNDS := {HEART: ["heart"], UP: ["up"], SMILE: ["smile"], CLAP: ["clap_1", "clap_2", "clap_3"], DOWN: ["down"], MAD: ["mad_1", "mad_2", "mad_3"]}
const TUNED := [HEART, UP, SMILE]
const STEPS := [3.0 / 4.0, 5.0 / 6.0, 1.0, 9.0 / 8.0, 3.0 / 2.0]
const LOUD := -5.0  # decibels
const MANY_LESS := 4.0  # and so much softer each when they are hundreds
const SOUNDS_APART := 0.05  # seconds between two of them at least
const PICTURE := preload("res://art/reactions.png")
const CELL := 192.0
const COLUMNS := 4
const LIFE := 2.9  # seconds on the way up
const SIZE := 40.0
## Two misses in a row, or three of the last eight notes, and they worry.
const IN_A_ROW := 2
const RECENT := 8
const MANY := 3
const MARKS := [10, 25, 50, 75, 100, 150, 200, 300]  # in a row, and everybody notices
const EACH := 150  # up to this many viewers everyone's last word is shown

var top := 180.0  # where the free part of the screen begins
var covered := 0.0  # how much of the middle the report covers
var judge: Judge
var audience: Audience
var tonic := 1.0  # how far the key of the song is from C, as a pitch

var _up: Array = []  # on the way: {"kind", "at", "age", "life", "rise", "size", "turn", "sway", "aside"}
var _last := []  # when the last words come, in seconds
var _notes := []  # the last few: 1 missed, 0 hit
var _row := 0
var _missed_at := -9.0
var _worried := false
var _owed := []  # what comes at once, for something they have just heard
var _next := 1.0  # until the next one, in shares of the usual wait
var _wait := 0.0
var _clock := 0.0
var _heard_at := -1.0
var _loud := LOUD
var _trend := 0.0
var _shown := 0.0


func _init(rules: Judge, viewers: Audience) -> void:
	judge = rules
	audience = viewers
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_preset(PRESET_FULL_RECT)
	judge.note_hit.connect(func(_n, _quality): _heard(0))
	judge.note_missed.connect(_on_miss)
	_shown = audience.here()


## How many of them send something in a second.
static func often(viewers: int) -> float:
	return 0.065 * pow(viewers, 0.58)


## How many last words are shown. One from everybody, until the screen is full.
static func farewells(viewers: int) -> int:
	return viewers if viewers <= EACH else EACH + roundi(pow(viewers - EACH, 0.64))


func _on_miss(n: Dictionary) -> void:
	if absf(n.t - _missed_at) > 0.03:  # a chord is missed once
		_missed_at = n.t
		_heard(1)


func _heard(missed: int) -> void:
	_row = _row + 1 if missed else 0
	_notes.push_front(missed)
	_notes.resize(mini(_notes.size(), RECENT))
	var count: int = _notes.count(1)
	var before := _worried
	_worried = _row >= IN_A_ROW or count >= MANY or (_worried and count >= MANY - 1)
	if _worried and not before:
		_owed = []
		_at_once(SAD)
	elif not _worried and judge.streak in MARKS:
		_at_once(GOOD)


func _at_once(kinds: Array) -> void:
	for i in mini(audience.here(), 1 + roundi(often(audience.here()) * 1.6)):
		_owed.append(kinds.pick_random())


## The key of the song, as its number of sharps, or of flats below zero.
func in_key(fifths: int) -> void:
	tonic = pow(2.0, (posmod(fifths * 7 + 6, 12) - 6) / 12.0)


## The performance is over, and the audience has made up its mind.
func finish() -> void:
	_owed = []
	var many := farewells(audience.here())
	var over := lerpf(2.2, 7.0, minf(1.0, many / 260.0))
	for i in many:
		_last.append(0.1 + over * pow((i + randf()) / many, 1.5))
	_clock = 0.0
	_heard_at = -1.0
	_loud = LOUD - MANY_LESS * minf(1.0, many / 260.0)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_clock += delta
	if audience.verdict >= 0:
		while _last and _last[0] <= _clock:
			_last.pop_front()
			var kind: int = LAST[audience.verdict].pick_random()
			_send(kind, true)
			if _clock - _heard_at >= SOUNDS_APART:
				_heard_at = _clock
				var pitch: float = STEPS.pick_random() * tonic if kind in TUNED else randf_range(0.92, 1.09)
				Stage.crowd.say("chat_" + SOUNDS[kind].pick_random(), pitch, _loud)
	else:
		_react(delta)
	for r in _up:
		r.age += delta
		r.at.y -= r.rise * delta
	_up = _up.filter(func(r): return r.age < r.life)
	var here := float(audience.here())
	_trend = lerpf(_trend, clampf((here - _shown) / maxf(3.0, _shown * 0.02), -1.0, 1.0), 1.0 - exp(-delta * 3.0))
	_shown = lerpf(_shown, here, 1.0 - exp(-delta * 5.0))
	queue_redraw()


func _react(delta: float) -> void:
	_wait -= delta
	if _owed and _wait <= 0.0:
		_wait = randf_range(0.06, 0.22)
		_send(_owed.pop_front(), false)
	if judge.streak == 0 and not _worried:
		return  # nothing to say yet
	_next -= delta * often(audience.here()) * (1.0 if _worried or audience.hush > 0.5 else 0.5)
	if _next <= 0.0:
		_next = -log(maxf(randf(), 0.001))
		_send((SAD if _worried else GOOD).pick_random(), false)


func _send(kind: int, last: bool) -> void:
	var from := Stage.webcam()
	var at := Vector2(clampf(from.x if from != Vector2.INF else size.x - 78, size.x - 104, size.x - 58), clampf(from.y if from != Vector2.INF else size.y * 0.76, size.y * 0.6, size.y * 0.8))
	var r := {"kind": kind, "at": at, "age": 0.0, "life": LIFE * randf_range(0.85, 1.1), "size": SIZE * randf_range(0.85, 1.15) * (1.2 if kind in [UP, DOWN, CLAP] else 1.0), "turn": randf_range(-0.2, 0.2), "sway": randf() * TAU, "aside": randf_range(-46, 30)}
	r.rise = (at.y - top - 60) / LIFE
	if last:
		# From all over, but most of them where the report will not be.
		var side := (size.x - covered) / 2 - 20
		if farewells(audience.here()) < 15 or randf() < 0.65:
			r.at.x = randf_range(30, maxf(60, side))
			if randf() < 0.5:
				r.at.x = size.x - r.at.x
		else:
			r.at.x = randf_range(0.1, 0.9) * size.x
		r.at.y = size.y + 30
		r.aside = 0.0
		r.size *= randf_range(1.0, 1.5)
		r.rise = size.y / LIFE * randf_range(0.65, 1.15)
	_up.append(r)


func _draw() -> void:
	for r in _up:
		var part: float = r.age / r.life
		var grown := minf(1.0, r.age / 0.16)
		var wide: float = r.size * (grown + 0.35 * sin(grown * PI)) * (1.0 - 0.25 * part)
		var cell := Vector2(r.kind % COLUMNS, r.kind / COLUMNS) * CELL
		draw_set_transform(r.at + Vector2(r.aside * sqrt(part) + 9.0 * sin(r.sway + r.age * 2.6), 0), r.turn + 0.12 * sin(r.sway + r.age * 3.1))
		draw_texture_rect_region(PICTURE, Rect2(Vector2.ONE * -wide / 2, Vector2.ONE * wide), Rect2(cell, Vector2.ONE * CELL), Color(1, 1, 1, clampf((1.0 - part) * 3.5, 0, 1)))
	draw_set_transform(Vector2.ZERO)
	if audience.verdict < 0:
		_draw_count()


## As on any stream: a red sign, and how many are there right now.
func _draw_count() -> void:
	var many := Scores.points(audience.here())
	var wide := App.body_bold.get_string_size(many, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var word: String = audience.venue.word
	var tail := App.body.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var box := Rect2(size.x - 20 - (88 + wide + 8 + tail), top + 18, 88 + wide + 8 + tail, 46)
	draw_style_box(App.glass(), box)
	var sign_ := StyleBoxFlat.new()
	sign_.bg_color = Color("e02d2d").lerp(Color("ff5a4f"), 0.5 + 0.5 * sin(_clock * 3.0))
	sign_.set_corner_radius_all(6)
	draw_style_box(sign_, Rect2(box.position + Vector2(12, 11), Vector2(50, 24)))
	draw_string(App.body_bold, box.position + Vector2(12, 29), "LIVE", HORIZONTAL_ALIGNMENT_CENTER, 50, 15, Color.WHITE)
	var tone := App.IVORY.lerp(Color("5fd39a") if _trend > 0 else Color("ff8a70"), minf(1.0, absf(_trend)))
	draw_string(App.body_bold, box.position + Vector2(74, 32), many, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, tone)
	draw_string(App.body, box.position + Vector2(74 + wide + 7, 31), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, App.DIM)
