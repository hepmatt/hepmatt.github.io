class_name Audience
extends RefCounted
## The people listening to one performance, counted while it goes on. A webcam
## starts with three viewers. In a bar everybody is there from the start, but
## not everybody listens. Where tickets are sold, the seats are taken either
## way, and how well it goes only shows in how still they are.

## What they think of it in the end.
enum {GREAT, FAIR, POOR}

const FEW := 3
const NOTED := 0.6  # the share of the piece after which everyone has noticed
const GREAT_FROM := 80  # percent, as the report shows it
const POOR_BELOW := 50
const COME := 0.12  # how far one note moves the count to where it is going, up
const GO := 0.07  # and down
const SETTLE := 1.6  # how quickly the shown count follows

var venue := {}
var draw := 0  # how many could be listening
var most := 0
var hush := 0.0  # 0 everybody talks, 1 nobody breathes
var verdict := -1  # once it is over
var claps := 0.0  # how many of them applaud, 1 all

var _here := 0.0
var _mind := 0.0  # how many the last note left watching
var _clock := 0.0


func _init(place: Dictionary, come: int) -> void:
	venue = place
	draw = come
	_here = draw if venue.has("seats") else minf(FEW, draw)
	_mind = _here
	most = here()


## 0 for as few as come to a first night, 1 for as many as there is room for.
func house() -> float:
	return clampf(inverse_lerp(venue.crowd[0], venue.crowd[1], most), 0.0, 1.0)


func here() -> int:
	return roundi(_here)


## form is how the last several notes went, see Mood. done is the share of the
## piece that is over, and played how many notes were hit or missed since the
## last time. Only those change anybody's mind: while there is nothing to play,
## the count stays where it is, but for the two or three who come and go.
func update(form: float, heat: float, done: float, delta: float, played: float) -> void:
	hush = lerpf(hush, smoothstep(0.35, 0.85, form) * lerpf(0.45, 1.0, smoothstep(0.1, 0.7, heat)), 1.0 - exp(-delta * 0.9))
	if not venue.has("seats"):
		var few := minf(FEW, draw)
		var goal := few + (draw - few) * smoothstep(-0.12, NOTED, done) * smoothstep(0.3, 0.9, form)
		_mind = lerpf(_mind, goal, 1.0 - pow(1.0 - (COME if goal > _mind else GO), played))
		_clock += delta
		var away := minf(3.0, (_mind - few) * 0.03) * absf(sin(_clock * 0.31) * sin(_clock * 0.83))
		_here = lerpf(_here, _mind - away, 1.0 - exp(-delta * SETTLE))
	most = maxi(most, here())


func finish(accuracy: float) -> void:
	var percent := roundi(accuracy * 100)
	verdict = GREAT if percent >= GREAT_FROM else POOR if percent < POOR_BELOW else FAIR
	claps = [remap(percent, GREAT_FROM, 100, 0.75, 1.0), 0.5, 0.0][verdict]
