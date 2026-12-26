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
const COME := 0.9  # how quickly people tune in, and out again
const GO := 0.4

var venue := {}
var draw := 0  # how many could be listening
var most := 0
var hush := 0.0  # 0 everybody talks, 1 nobody breathes
var verdict := -1  # once it is over
var claps := 0.0  # how many of them applaud, 1 all

var _here := 0.0
var _clock := 0.0


func _init(place: Dictionary, come: int) -> void:
	venue = place
	draw = come
	_here = draw if venue.has("seats") else minf(FEW, draw)
	most = here()


## 0 for as few as come to a first night, 1 for as many as there is room for.
func house() -> float:
	return clampf(inverse_lerp(venue.crowd[0], venue.crowd[1], most), 0.0, 1.0)


func here() -> int:
	return roundi(_here)


## form is how the last several notes went, see Mood. done is the share of the
## piece that is over.
func update(form: float, heat: float, done: float, delta: float) -> void:
	hush = lerpf(hush, smoothstep(0.35, 0.85, form) * lerpf(0.45, 1.0, smoothstep(0.1, 0.7, heat)), 1.0 - exp(-delta * 0.9))
	if not venue.has("seats"):
		var few := minf(FEW, draw)
		var goal := few + (draw - few) * smoothstep(-0.12, NOTED, done) * smoothstep(0.3, 0.9, form)
		# Somebody always comes or goes, even when all is well.
		_clock += delta
		goal = few + (goal - few) * (0.985 + 0.010 * sin(_clock * 0.9) + 0.005 * sin(_clock * 2.3))
		_here = lerpf(_here, goal, 1.0 - exp(-delta * (COME if goal > _here else GO)))
	most = maxi(most, here())


func finish(accuracy: float) -> void:
	var percent := roundi(accuracy * 100)
	verdict = GREAT if percent >= GREAT_FROM else POOR if percent < POOR_BELOW else FAIR
	claps = [remap(percent, GREAT_FROM, 100, 0.75, 1.0), 0.5, 0.0][verdict]
